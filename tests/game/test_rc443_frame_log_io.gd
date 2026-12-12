# 验收：无（RC-443：逐帧日志不再逐行刷盘，每 10 秒刷一次、退出前补刷；写盘耗时记 frame_log_io；海上各回调分段）
# RC21 实机首趟两帧 175、231 ms 长帧是日志自己每行 FileAccess.flush() 卡住（慢帧与逐秒行时间戳对齐）。
extends GutTest

const PATH: String = "user://rc443_frame_log_io.csv"
const SLOW_PATH: String = "user://rc443_frame_log_io-slow.csv"


func after_each() -> void:
	FrameLog.detail_on = false
	FrameLog._steps.clear()
	for path: String in [PATH, SLOW_PATH]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


func _log() -> FrameLog:
	var node: FrameLog = FrameLog.new()
	node.file_path = PATH
	add_child(node)
	node.set_process(false)
	return node


## 每帧 step 微秒走 n 帧，从 start 微秒起。
func _run(node: FrameLog, start: int, frames: int, step: int = 20000) -> void:
	var now: int = start
	var stamps: Array[int] = [0]
	var stamp: Callable = func() -> String:
		stamps[0] += 1
		return "2026-12-02T20:00:%02d.000" % stamps[0]
	for frame: int in frames:
		node.tick(now, stamp)
		now += step


func _lines(path: String) -> PackedStringArray:
	var text: String = FileAccess.get_file_as_string(path)
	return text.strip_edges().split("\n")


func test_rows_are_not_flushed_per_line_and_last_row_survives_exit() -> void:
	var node: FrameLog = _log()
	_run(node, 1000000, 141)  # 2.8 秒：两行整秒，再加没满一秒的尾巴
	assert_eq(node.sync_count(), 0, "10 秒内不刷盘（原来每行一次）")
	remove_child(node)
	assert_eq(node.sync_count(), 1, "退出时补刷一次")
	node.free()
	var lines: PackedStringArray = _lines(PATH)
	assert_eq(lines[0], FrameLog.HEADER)
	assert_eq(lines.size(), 4, "表头加三行：两整秒，退出时补写尾巴那一行，一行不丢")
	assert_eq(_lines(SLOW_PATH)[0], FrameLog.SLOW_HEADER)


func test_syncs_every_ten_seconds() -> void:
	var node: FrameLog = _log()
	_run(node, 1000000, 1100, 20000)  # 22 秒
	assert_eq(node.sync_count(), 2, "第 10、20 秒各刷一次")
	remove_child(node)
	node.free()


func test_close_request_and_crash_flush_now() -> void:
	var node: FrameLog = _log()
	_run(node, 1000000, 60)
	node.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	assert_eq(node.sync_count(), 1, "关窗前刷盘")
	node.notification(Node.NOTIFICATION_CRASH)
	assert_eq(node.sync_count(), 2, "崩溃前刷盘")
	remove_child(node)
	node.free()


func test_slow_write_io_is_noted_in_next_slow_row() -> void:
	var node: FrameLog = FrameLog.new()
	var slow: PackedStringArray = []
	node.sink = func(line: String) -> void:
		if line.begins_with("SLOW "):
			slow.append(line)
	add_child_autofree(node)
	node.set_process(false)
	var stamp: Callable = func() -> String: return "2026-12-02T20:00:00.000"
	node.tick(1000000, stamp)
	node._io_usec = 5000
	node.tick(1010000, stamp)
	var noted: float = FrameLog._steps.get(&"frame_log_io", 0.0)
	assert_almost_eq(noted, 5.0, 0.01, "写盘 5 ms 记一段")
	node.tick(1200000, stamp)
	assert_string_contains(slow[slow.size() - 1], "frame_log_io=5.00", "跟在下一条慢帧里")


## 海上每帧回调的分段：日志开着才记。
func test_sea_callbacks_are_timed() -> void:
	var light: Hd2dSeaBiomeLight = Hd2dSeaBiomeLight.new()
	light.weights_at(Vector2.ZERO)
	assert_true(FrameLog._steps.is_empty(), "日志关着不记")
	FrameLog.detail_on = true
	light.weights_at(Vector2.ZERO)
	assert_true(FrameLog._steps.has(&"sea_biome"))
	var follow: Hd2dSeaCameraFollow = Hd2dSeaCameraFollow.new()
	follow.step(0.016, 0.2, 8.0)
	assert_true(FrameLog._steps.has(&"sea_camera"))
