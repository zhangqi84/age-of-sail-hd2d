# 验收：无（RC-409 取证手段，核对载入分阶段日志逐条落盘与看门狗的停滞、恢复记录）
extends GutTest

var _path: String
var _saved_path: String
var _saved_stall: int


func before_each() -> void:
	LoadTrace.stop()
	_saved_path = LoadTrace.path
	_saved_stall = LoadTrace.stall_ms
	_path = "user://logs/test_load_trace_%d.log" % Time.get_ticks_usec()
	LoadTrace.path = _path


func after_each() -> void:
	LoadTrace.stop()
	LoadTrace.path = _saved_path
	LoadTrace.stall_ms = _saved_stall
	DirAccess.remove_absolute(_path)
	DirAccess.remove_absolute(_path + ".1")


func _lines() -> PackedStringArray:
	return FileAccess.get_file_as_string(_path).strip_edges().split("\n")


func test_stage_and_step_are_written_immediately() -> void:
	LoadTrace.start()
	LoadTrace.stage("city.warm map=7")
	LoadTrace.step("geo.houses")
	# 不停日志就能读到：每条写完立即落盘。
	var lines: PackedStringArray = _lines()
	assert_eq(lines.size(), 3, "START、阶段、步骤各一条")
	assert_string_contains(lines[0], " START ")
	assert_string_contains(lines[1], " main city.warm map=7")
	assert_string_contains(lines[2], " work geo.houses")


## 发布包没开引擎文件日志，user://logs 目录不存在（线 6 11-28 查 RC19 会话目录）：启动时要自己建目录。
func test_start_creates_missing_log_directory() -> void:
	var folder: String = "user://trace_dir_%d" % Time.get_ticks_usec()
	LoadTrace.path = folder.path_join("deep/load_trace.log")
	LoadTrace.start()
	LoadTrace.stage("made")
	LoadTrace.stop()
	assert_string_contains(FileAccess.get_file_as_string(LoadTrace.path), " main made")
	DirAccess.remove_absolute(LoadTrace.path)
	DirAccess.remove_absolute(folder.path_join("deep"))
	DirAccess.remove_absolute(folder)


func test_calls_before_start_write_nothing() -> void:
	LoadTrace.stage("early")
	LoadTrace.step("early")
	assert_false(FileAccess.file_exists(_path), "没启动时不建文件")


func test_watchdog_reports_stall_with_both_last_steps_then_resume() -> void:
	LoadTrace.stall_ms = 150
	LoadTrace.start()
	LoadTrace.stage("switch_stage 2 entered")
	LoadTrace.step("geo.boxes")
	LoadTrace.art(&"hd2d:npc:india:walker_a:walk:right")
	LoadTrace.beat()
	# 主线程原地停 700 毫秒（不出新帧），看门狗线程应在这期间写出 STALL。
	OS.delay_msec(700)
	var stalled: String = "\n".join(_lines())
	assert_string_contains(stalled, "STALL main_stopped=")
	assert_string_contains(stalled, "main_stage=switch_stage 2 entered(")
	assert_string_contains(stalled, "worker_step=geo.boxes(")
	assert_string_contains(stalled, "job=none")
	assert_string_contains(stalled, "main_art=hd2d:npc:india:walker_a:walk:right")
	assert_eq(stalled.count("STALL "), 1, "同一次停滞在重复间隔内只写一条")
	LoadTrace.beat()
	OS.delay_msec(450)
	assert_string_contains("\n".join(_lines()), "RESUMED after ")


func test_stall_line_tells_whether_build_task_finished() -> void:
	LoadTrace.start()
	var task: int = WorkerThreadPool.add_task(func() -> void: OS.delay_msec(300))
	LoadTrace.task(task)
	assert_string_contains(LoadTrace.stall_line(Time.get_ticks_msec()), "job=running")
	OS.delay_msec(500)
	assert_string_contains(LoadTrace.stall_line(Time.get_ticks_msec()), "job=done")
	WorkerThreadPool.wait_for_task_completion(task)
	LoadTrace.task(-1)
	assert_string_contains(LoadTrace.stall_line(Time.get_ticks_msec()), "job=none")


func test_no_stall_line_while_frames_keep_coming() -> void:
	LoadTrace.stall_ms = 300
	LoadTrace.start()
	for index: int in 12:
		LoadTrace.beat()
		OS.delay_msec(50)
	assert_false("\n".join(_lines()).contains("STALL"), "心跳不断就不报停滞")


func test_restart_appends_and_rotates_when_large() -> void:
	LoadTrace.start()
	LoadTrace.stage("first")
	LoadTrace.stop()
	LoadTrace.start()
	LoadTrace.stage("second")
	LoadTrace.stop()
	var text: String = FileAccess.get_file_as_string(_path)
	assert_string_contains(text, " main first")
	assert_string_contains(text, " main second")
	var big: FileAccess = FileAccess.open(_path, FileAccess.WRITE)
	big.store_string("x".repeat(LoadTrace.MAX_BYTES + 1))
	big = null
	LoadTrace.start()
	LoadTrace.stop()
	assert_true(FileAccess.file_exists(_path + ".1"), "超限的旧日志挪成 .1")
	assert_lt(FileAccess.get_file_as_string(_path).length(), 200, "新日志从头开始")


## RC-409（RC26 果阿再现）：STALL 行要直接看出主线程在等哪把锁、锁在谁手里、主线程是否停在补画一帧里。
func test_stall_line_names_lock_owner_and_main_wait() -> void:
	LoadTrace.start()
	var holding: Semaphore = Semaphore.new()
	var release: Semaphore = Semaphore.new()
	var worker: Thread = Thread.new()
	worker.start(
		func() -> void:
			LoadTrace.step("geo.houses")
			LoadTrace.lock_wait("art7")
			LoadTrace.lock_got("art7")
			LoadTrace.lock_got("art7")
			LoadTrace.lock_free("art7")
			holding.post()
			release.wait()
			LoadTrace.lock_free("art7")
	)
	holding.wait()
	LoadTrace.art(&"hd2d:npc:india:walker_a:idle:right")
	LoadTrace.lock_wait("art7")
	LoadTrace.main_in("pulse.draw")
	var line: String = LoadTrace.stall_line(Time.get_ticks_msec())
	assert_string_contains(line, "main_art=hd2d:npc:india:walker_a:idle:right(")
	assert_string_contains(line, "main_in=pulse.draw(")
	assert_string_contains(line, "main_waits=art7(")
	assert_string_contains(line, "held=art7:worker(", "重入后放一层仍算搭建线程持有")
	assert_string_contains(line, "other_waits=-")
	release.post()
	worker.wait_to_finish()
	LoadTrace.lock_got("art7")
	LoadTrace.main_in("")
	line = LoadTrace.stall_line(Time.get_ticks_msec())
	assert_string_contains(line, "main_waits=-")
	assert_string_contains(line, "held=art7:main(")
	assert_string_contains(line, "main_in=-")
	LoadTrace.lock_free("art7")
	assert_string_contains(LoadTrace.stall_line(Time.get_ticks_msec()), "held=-")


## 美术解析器的锁接进载入日志：别的线程持锁期间 STALL 行写出持有者；日志没开时不记。
func test_art_resolver_lock_is_traced() -> void:
	var art: ArtResolver = ArtResolver.new("user://missing-data")
	art._hold()
	art._release()
	assert_eq(art._trace_name, "", "日志没开时不起名、不记")
	LoadTrace.start()
	var holding: Semaphore = Semaphore.new()
	var release: Semaphore = Semaphore.new()
	var other: Thread = Thread.new()
	other.start(
		func() -> void:
			art._hold()
			holding.post()
			release.wait()
			art._release()
	)
	holding.wait()
	var name: String = "art%d" % art.get_instance_id()
	assert_string_contains(LoadTrace.stall_line(Time.get_ticks_msec()), "held=%s:t" % name)
	release.post()
	other.wait_to_finish()
	assert_string_contains(LoadTrace.stall_line(Time.get_ticks_msec()), "held=-")
