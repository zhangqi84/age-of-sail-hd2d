# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：RC-485 后台线程全仓库线程安全系统审计（2026-12-10）。
# 覆盖 5 处软件并发/任务回收加固：
# 1. PackFiles 读路径（read_bytes/exists/is_packed/sha256/packed_under）持锁查表，与并发 mount/mount_catalog 不竞态；
# 2. WorkerSyncGuard.attach_pixels / kept_pixels 统一持锁，防止主线程补挂 PIXELS 元数据与工作线程读并发；
# 3. ArtResolver._trace_name 仅在日志开启时持锁懒初始化、parsed_documents 持锁自增，LoadTrace.stop 持锁清 _file；
# 4. BattleSinkFx.debris_textures 回收后清零 _task，避免重复 join 或超时竞态读 _images；
# 5. BattleTerrain._finish 在未走绘制岸图分支（含 shared 缺失或无陆地）时及时回收 _coast_task。
extends GutTest

const SAMPLE_NKP: String = "res://tests/fixtures/nkp/sample.nkp"
const PACK_ROOT: String = "user://test_rc485_pack"
const TRACE_LOG: String = "user://test_rc485_load_trace.log"


func after_each() -> void:
	LoadTrace.stop()
	LoadTrace.path = LoadTrace.PATH
	LoadTrace.stall_ms = LoadTrace.STALL_MS
	WorkerSyncGuard.assert_in_debug = true
	WorkerSyncGuard.reset()
	if FileAccess.file_exists(TRACE_LOG):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TRACE_LOG))


func test_pack_files_concurrent_read_and_mount() -> void:
	var base: String = PACK_ROOT.path_join("shared")
	assert_true(PackFiles.mount(SAMPLE_NKP, base), "先挂一份基础测试包")
	var packed_path: String = base.path_join("data/notes/short.txt")
	var workers: Array[Thread] = []
	var errors: Array[int] = [0]
	var err_lock: Mutex = Mutex.new()
	for i: int in 6:
		var worker: Thread = Thread.new()
		worker.start(
			func() -> void:
				for _r: int in 400:
					if not PackFiles.is_packed(packed_path):
						err_lock.lock()
						errors[0] += 1
						err_lock.unlock()
					if not PackFiles.exists(packed_path):
						err_lock.lock()
						errors[0] += 1
						err_lock.unlock()
					if PackFiles.read_text(packed_path) != "ab":
						err_lock.lock()
						errors[0] += 1
						err_lock.unlock()
					if PackFiles.sha256(packed_path).length() != 64:
						err_lock.lock()
						errors[0] += 1
						err_lock.unlock()
					if PackFiles.packed_under(base.path_join("data/notes")).is_empty():
						err_lock.lock()
						errors[0] += 1
						err_lock.unlock()
		)
		workers.append(worker)
	# 主线程同时反复向新路径挂载，触发静态 _entries 字典频繁写入与扩容。
	for slot: int in 40:
		PackFiles.mount(SAMPLE_NKP, PACK_ROOT.path_join("slot_%d" % slot))
		PackFiles.mount_catalog(PACK_ROOT.path_join("missing_%d" % slot))
	for worker: Thread in workers:
		worker.wait_to_finish()
	assert_eq(errors[0], 0, "并发挂载与读表全部命中、无竞态异常")


func test_worker_sync_guard_pixels_concurrent_attach_and_read() -> void:
	var textures: Array[ImageTexture] = []
	var images: Array[Image] = []
	for i: int in 12:
		var image: Image = Image.create_empty(8 + i, 8, false, Image.FORMAT_RGBA8)
		image.fill(Color(0.2, 0.4, 0.6, 1.0))
		images.append(image)
		textures.append(ImageTexture.create_from_image(image))
	var workers: Array[Thread] = []
	var mismatches: Array[int] = [0]
	var lock: Mutex = Mutex.new()
	for _w: int in 6:
		var worker: Thread = Thread.new()
		worker.start(
			func() -> void:
				for _r: int in 500:
					for i: int in textures.size():
						var got: Image = WorkerSyncGuard.kept_pixels(textures[i])
						if got != null and got.get_width() != 8 + i:
							lock.lock()
							mismatches[0] += 1
							lock.unlock()
		)
		workers.append(worker)
	for _r: int in 200:
		for i: int in textures.size():
			WorkerSyncGuard.attach_pixels(textures[i], images[i])
	for worker: Thread in workers:
		worker.wait_to_finish()
	assert_eq(mismatches[0], 0, "并发补挂与读取贴图像素元数据无错乱")
	for i: int in textures.size():
		var final_image: Image = WorkerSyncGuard.kept_pixels(textures[i])
		assert_not_null(final_image, "每张贴图均已挂上解码 Image")
		if final_image != null:
			assert_eq(final_image.get_width(), 8 + i, "挂上的图像宽正确")


func test_art_resolver_trace_and_load_trace_stop_concurrent() -> void:
	var resolver: ArtResolver = ArtResolver.new("user://missing-rc485-data")
	assert_eq(resolver._trace_name, "", "日志没开时不起名")
	LoadTrace.path = TRACE_LOG
	LoadTrace.stall_ms = 60000
	LoadTrace.start()
	var workers: Array[Thread] = []
	for _w: int in 4:
		var worker: Thread = Thread.new()
		worker.start(
			func() -> void:
				for i: int in 200:
					LoadTrace.step("rc485.step.%d" % i)
					resolver.asset_path(&"ui:rc485_missing", &"hd2d")
		)
		workers.append(worker)
	# 在工作线程持续调 LoadTrace.step 与 resolver._hold/_release 时主线程停用 LoadTrace。
	OS.delay_msec(10)
	LoadTrace.stop()
	for worker: Thread in workers:
		worker.wait_to_finish()
	assert_eq(
		resolver._trace_name, "art%d" % resolver.get_instance_id(), "开启日志并并发取锁后安全懒初始化 _trace_name"
	)
	assert_false(LoadTrace.running(), "LoadTrace 已安全停用")
	assert_null(LoadTrace._file, "停用后文件句柄已清空")


func test_battle_sink_fx_debris_textures_clears_task() -> void:
	BattleSinkFx.warm()
	var first: Array[Texture2D] = BattleSinkFx.debris_textures()
	assert_eq(BattleSinkFx._task, -1, "首次取回残骸贴图后立即清零后台任务号")
	assert_eq(first.size(), 5, "生成 5 种残骸贴图")
	var second: Array[Texture2D] = BattleSinkFx.debris_textures()
	assert_eq(second.size(), 5, "再次调用直接复用缓存，不重复 join")


func test_battle_terrain_drops_unused_coast_task_on_finish() -> void:
	var terrain: BattleTerrain = BattleTerrain.new()
	add_child(terrain)
	terrain._coast_out = {}
	terrain._coast_task = WorkerThreadPool.add_task(
		BattleTerrainJob.decode_coast.bind(terrain._coast_out, "res://no/such/coast.png", "east")
	)
	# shared 为 null 走占位早退分支时，也必须把已派出的海岸解码任务回收。
	terrain._result = {}
	terrain._finish()
	assert_eq(terrain._coast_task, -1, "占位早退分支也已回收 _coast_task")
	assert_eq(terrain._coast_out, {}, "占位早退分支已清空 _coast_out")
	terrain.free()
