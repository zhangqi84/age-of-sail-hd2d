# 验收：无（RC-409 修复：城市后台搭建线程不调要主线程配合的渲染同步接口；守卫计数与缓存命中）
# 出处：RC-409／RCW-0239（RC26 果阿靠港卡在“正在载入”）。搭建线程在 geo.houses 里调 get_image、surface_get_arrays
# 时要等主线程处理渲染命令，主线程被挡住就两边互等。改为主线程预热备好（解析器留解码 Image、模型预拆面与调色），
# 线程里只读缓存，仍调到时 WorkerSyncGuard 记数。用例不能在线程里搭真实港（无头空渲染器建网格不是线程安全的，
# RC-454），改为主线程同步搭、把主线程当作搭建线程（as_worker），核对整条搭建路径上守卫计数为 0。
extends GutTest


func after_each() -> void:
	WorkerSyncGuard.as_worker = false
	WorkerSyncGuard.assert_in_debug = true
	WorkerSyncGuard.reset()


func _data() -> String:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty() or not PackFiles.dir_exists(directory.path_join("maps/city")):
		return ""
	return directory


func _port(directory: String, id: int, art: ArtResolver) -> Hd2dCityGeometry:
	return CityPortBuild.geometry(directory, id, art)


## 全部港口：形状缓存清空后只按清单预读，再“当作线程”同步搭，整条搭建路径上守卫计数为 0
## （清单 content/hd2d/city_prewarm.json 没跟上城市几何时这里失败，重跑 tools/hd2d/city_prewarm.gd）。
func test_all_ports_build_without_sync_calls_after_warm() -> void:
	var directory: String = _data()
	if directory.is_empty():
		pending("真实城市地图须设置 NEWKOUKAI2_DATA；缺数据不计为通过")
		return
	Hd2dMeshBatch.forget_shapes()
	Hd2dCityBuildJob._shapes_warmed = false
	WorkerSyncGuard.assert_in_debug = false
	var ports: int = 0
	var peak: int = 0
	var peak_port: int = -1
	# 地图号 → 本次搭建实际解析过的模型（防口径错：清单按 map_id 记，多港共用的地图取并集）。
	var used: Dictionary = {}
	Hd2dCityModelPrep.recording = true
	for file: String in PackFiles.files_at(directory.path_join("maps/city")):
		if not file.ends_with(".json") or not file.get_basename().is_valid_int():
			continue
		var id: int = file.get_basename().to_int()
		# 每港新解析器：同游戏里离港清掉城市贴图（evict_stage_leftovers），量单港挂着的解码 Image。
		var art: ArtResolver = ArtResolver.new("user://missing-data")
		var geometry: Hd2dCityGeometry = _port(directory, id, art)
		WorkerSyncGuard.reset()
		WorkerSyncGuard.as_worker = true
		Hd2dCityModelPrep.take_noted()
		var root: Node3D = geometry.build()
		WorkerSyncGuard.as_worker = false
		var seen: Dictionary = used.get(geometry.map.map_id, {})
		for model: String in Hd2dCityModelPrep.take_noted():
			seen[model] = true
		used[geometry.map.map_id] = seen
		var hits: Dictionary = WorkerSyncGuard.hits()
		if not hits.is_empty():
			assert_eq(hits, {}, "港 %d 搭建路径上不调同步接口" % id)
		assert_eq(Hd2dMeshBatch.finish_on_main(), 0, "港 %d 没有待主线程补拼的合批" % id)
		if art.kept_pixel_bytes() > peak:
			peak = art.kept_pixel_bytes()
			peak_port = id
		root.free()
		ports += 1
		await get_tree().process_frame
	Hd2dCityModelPrep.recording = false
	_check_listed_models(used)
	gut.p("单港挂着的解码 Image 峰值 %.1f MiB（港 %d）" % [peak / 1048576.0, peak_port])
	assert_gt(ports, 90, "全部港口都搭了")
	Hd2dCityHouseModels.forget_primed()


## 清单的 models 按地图号（map_id）记：每个键都是真实的地图号（不是文件号——补给港多个文件共用地图 100），
## 每张图搭建中用到的模型都在它的清单里（多港共用的地图取了并集）。
func _check_listed_models(used: Dictionary) -> void:
	var listed: Dictionary = Hd2dSceneDesc.section(
		Hd2dSceneDesc.new().read("city_prewarm.json"), "models"
	)
	for key: Variant in listed:
		assert_true(used.has(str(key).to_int()), "清单键 %s 是搭过的地图号" % key)
	for map_id: Variant in used:
		var seen: Dictionary = used[map_id]
		var raw: Variant = listed.get(str(map_id), [])
		var have: Array = raw if raw is Array else []
		for model: Variant in seen:
			assert_true(have.has(model), "地图 %s 用到的 %s 在清单里" % [map_id, model])


## 清单没跟上时：线程里缺的形状记进待补做，主线程补读、补拼进同一个网格，结果与直接拼的相同。
func test_missing_shape_is_finished_on_main() -> void:
	Hd2dMeshBatch.forget_shapes()
	WorkerSyncGuard.assert_in_debug = false
	var box: BoxMesh = BoxMesh.new()
	box.size = Vector3(0.37, 0.41, 0.43)
	var place: Transform3D = Transform3D(Basis(), Vector3(1, 2, 3))
	WorkerSyncGuard.as_worker = true
	var batch: Hd2dMeshBatch = Hd2dMeshBatch.new()
	batch.append(box, place)
	assert_false(batch.is_empty(), "缺形状的块记着，不算空")
	var mesh: ArrayMesh = batch.commit()
	WorkerSyncGuard.as_worker = false
	assert_eq(mesh.get_surface_count(), 0, "线程里先交出空网格")
	var counted: int = WorkerSyncGuard.hits().get("mesh_batch.arrays", 0)
	assert_eq(counted, 1, "守卫记了一次")
	assert_eq(Hd2dMeshBatch.finish_on_main(), 1, "主线程补拼一个合批")
	var direct: Hd2dMeshBatch = Hd2dMeshBatch.new()
	direct.append(box, place)
	var expected: ArrayMesh = direct.commit()
	assert_eq(mesh.get_surface_count(), 1, "补拼进同一个网格")
	var got: Array = mesh.surface_get_arrays(0)
	var want: Array = expected.surface_get_arrays(0)
	var got_points: PackedVector3Array = got[Mesh.ARRAY_VERTEX]
	var want_points: PackedVector3Array = want[Mesh.ARRAY_VERTEX]
	var got_indices: PackedInt32Array = got[Mesh.ARRAY_INDEX]
	var want_indices: PackedInt32Array = want[Mesh.ARRAY_INDEX]
	assert_eq(got_points, want_points, "顶点与直接拼的相同")
	assert_eq(got_indices, want_indices, "索引与直接拼的相同")
	assert_true(Hd2dMeshBatch.shape_from_key(Hd2dMeshBatch._shape_key(box)) is BoxMesh, "键能还原形状")


## 守卫：线程里（或当作线程）调到记数、首次记 ERROR、返回不许；主线程照常放行。
func test_guard_counts_calls_off_main_thread() -> void:
	WorkerSyncGuard.assert_in_debug = false
	assert_true(WorkerSyncGuard.allow("probe"), "主线程放行")
	assert_eq(WorkerSyncGuard.hits(), {}, "主线程不记")
	var worker: Thread = Thread.new()
	worker.start(
		func() -> bool: return WorkerSyncGuard.allow("probe") or WorkerSyncGuard.allow("probe")
	)
	var allowed: bool = worker.wait_to_finish()
	assert_false(allowed, "线程里不许")
	assert_eq(WorkerSyncGuard.hits(), {"probe": 2}, "线程里每次都记")
	var errors: int = 0
	for row: Dictionary in Diagnostics.history():
		if row.get("code") == &"view.sync_call_in_worker":
			errors += 1
	assert_gt(errors, 0, "记了 ERROR")


## 解析器留下的解码 Image 与贴图本身的像素一致（同一份数据建的贴图）；线程里取像素不调 get_image。
func test_kept_pixels_match_texture_and_skip_get_image_off_main() -> void:
	var directory: String = _data()
	if directory.is_empty():
		pending("真实城市地图须设置 NEWKOUKAI2_DATA；缺数据不计为通过")
		return
	var art: ArtResolver = ArtResolver.new("user://missing-data")
	var geometry: Hd2dCityGeometry = _port(directory, 0, art)
	WorkerSyncGuard.assert_in_debug = false
	WorkerSyncGuard.as_worker = true
	var wall: Texture2D = geometry.art_texture("mat", "plaster_a")
	if wall == null:
		for key: String in ["wall_a", "stone_a", "plaster", "brick"]:
			wall = geometry.art_texture("mat", key)
			if wall != null:
				break
	WorkerSyncGuard.as_worker = false
	if wall == null:
		pending("里斯本没有可试的墙面材质")
		return
	assert_true(wall.has_meta(WorkerSyncGuard.PIXELS), "城市材质解析时留了解码 Image")
	var image: Image = wall.get_meta(WorkerSyncGuard.PIXELS)
	WorkerSyncGuard.as_worker = true
	var taken: Image = WorkerSyncGuard.pixels(wall, "probe")
	assert_eq(taken, image, "线程里直接取留下的 Image")
	var mean: Variant = Hd2dCityGrazing.mean_color(wall)
	assert_true(mean is Color, "线程里也能算平均色")
	WorkerSyncGuard.as_worker = false
	assert_eq(WorkerSyncGuard.hits(), {}, "没调 get_image")
	var shown: Image = wall.get_image()
	if shown == null:
		gut.p("无头空渲染器取不回贴图像素，逐像素比对留给带窗口对拍")
		return
	assert_eq(shown.get_format(), image.get_format(), "格式相同")
	assert_eq(shown.get_data(), image.get_data(), "像素逐字节相同")


## 持锁期间不画帧：读图时只记欠一拍，最外层放锁后层数归零。
func test_resolver_depth_returns_to_zero() -> void:
	var art: ArtResolver = ArtResolver.new("user://missing-data")
	art.resolve(&"hd2d:missing:probe", &"hd2d")
	assert_eq(art._depth, 0, "放锁后层数归零")
	assert_false(art._pulse_owed, "没欠拍")


## 统一兜底：线程里撞上守卫（任何一类缺项）的任务，交回时主线程丢弃线程结果、用 rebuild_with 同步重搭，记 ERROR。
func test_tainted_job_is_rebuilt_on_main() -> void:
	WorkerSyncGuard.assert_in_debug = false
	Hd2dCityBuildJob.force_thread = true
	var job: Hd2dCityBuildJob = Hd2dCityBuildJob.new(ProbeGeometry.new(true))
	var fresh: ProbeGeometry = ProbeGeometry.new(false)
	job.rebuild_with = func() -> Hd2dCityGeometry: return fresh
	job.start()
	var started: int = Time.get_ticks_msec()
	while not job.is_done() and Time.get_ticks_msec() - started < 10000:
		await get_tree().process_frame
	Hd2dCityBuildJob.force_thread = false
	assert_eq(job.geometry, fresh, "换成主线程重搭的那份几何")
	var root: Node3D = job.take_root()
	assert_eq(root.name, "MainThreadBuild", "挂的是主线程搭的结果")
	root.free()
	var logged: bool = false
	for row: Dictionary in Diagnostics.history():
		logged = logged or row.get("code") == &"view.city_rebuilt_on_main"
	assert_true(logged, "记了 ERROR")
	var clean: Hd2dCityBuildJob = Hd2dCityBuildJob.new(ProbeGeometry.new(false))
	clean.rebuild_with = func() -> Hd2dCityGeometry: return fresh
	Hd2dCityBuildJob.force_thread = true
	clean.start()
	started = Time.get_ticks_msec()
	while not clean.is_done() and Time.get_ticks_msec() - started < 10000:
		await get_tree().process_frame
	Hd2dCityBuildJob.force_thread = false
	assert_ne(clean.geometry, fresh, "没撞上守卫的不重搭")
	clean.take_root().free()


## 乙兜底：任务超过 timeout_ms 仍没搭完（主线程照常出帧）时，弃置任务、主线程同步重搭、记 ERROR；
## 被弃置的慢任务搭完后在线程里释放，每帧回收。
func test_slow_job_times_out_and_rebuilds_on_main() -> void:
	Hd2dCityBuildJob.timeout_ms = 300
	Hd2dCityBuildJob.force_thread = true
	var job: Hd2dCityBuildJob = Hd2dCityBuildJob.new(ProbeGeometry.new(false, 1500))
	var fresh: ProbeGeometry = ProbeGeometry.new(false)
	job.rebuild_with = func() -> Hd2dCityGeometry: return fresh
	job.start()
	var started: int = Time.get_ticks_msec()
	while not job.is_done():
		await get_tree().process_frame
	var waited: int = Time.get_ticks_msec() - started
	Hd2dCityBuildJob.force_thread = false
	Hd2dCityBuildJob.timeout_ms = Hd2dCityBuildJob.TIMEOUT_MS
	assert_lt(waited, 1200, "没等慢任务搭完就放手")
	assert_eq(job.geometry, fresh, "换成主线程重搭的那份")
	var root: Node3D = job.take_root()
	assert_eq(root.name, "MainThreadBuild", "挂的是主线程搭的结果")
	root.free()
	var logged: bool = false
	for row: Dictionary in Diagnostics.history():
		logged = logged or row.get("code") == &"view.city_build_timeout"
	assert_true(logged, "记了 ERROR")
	started = Time.get_ticks_msec()
	while Hd2dCityBuildJob.abandoned_count() > 0 and Time.get_ticks_msec() - started < 5000:
		await get_tree().process_frame
	assert_eq(Hd2dCityBuildJob.abandoned_count(), 0, "慢任务搭完后回收")


## 替身几何：build 不建网格；touch 为真时在线程里撞一次守卫。主线程搭的根节点名为 MainThreadBuild。
class ProbeGeometry:
	extends Hd2dCityGeometry
	var _touch: bool
	var _delay_ms: int

	func _init(touch: bool, delay_ms: int = 0) -> void:
		super(CityMapDef.new())
		_touch = touch
		_delay_ms = delay_ms

	func build() -> Node3D:
		if _delay_ms > 0:
			OS.delay_msec(_delay_ms)
		if _touch:
			WorkerSyncGuard.allow("probe")
		var root: Node3D = Node3D.new()
		root.name = (
			"MainThreadBuild"
			if OS.get_thread_caller_id() == OS.get_main_thread_id()
			else "WorkerBuild"
		)
		return root
