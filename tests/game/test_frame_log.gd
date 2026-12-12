# 验收：无（交付门槛④逐帧日志的自检）
# 默认关闭；打开后每秒一行，行内是逐帧间隔，退出时写完剩下的。
# 慢帧明细（RC-411）：单帧超过 16.7 ms 另记一行，分脚本、渲染提交、其余与各步耗时；日志关着时各步计时不记。
extends GutTest

var _lines: PackedStringArray = []


func before_each() -> void:
	_lines = []


func test_off_by_default() -> void:
	assert_null(FrameLog.install_from(PackedStringArray(["--data=x"]), "", get_tree().root))


func test_one_row_per_second_with_every_frame() -> void:
	var node: FrameLog = FrameLog.new()
	var slow: PackedStringArray = []
	node.sink = func(line: String) -> void:
		if line.begins_with("SLOW "):
			slow.append(line)
		else:
			_lines.append(line)
	add_child_autofree(node)
	node.set_process(false)
	assert_eq(_lines[0], FrameLog.HEADER)
	assert_eq(slow[0], "SLOW " + FrameLog.SLOW_HEADER, "慢帧明细另成一份")
	var stamp: Callable = func() -> String: return "2026-11-24T10:00:00.000"
	for index: int in 13:
		node.tick(index * 100000, stamp)
	assert_eq(_lines.size(), 2, "满一秒写一行")
	var cells: PackedStringArray = _lines[1].split(",")
	assert_eq(cells.size(), 10)
	assert_eq(cells[0], "2026-11-24T10:00:00.000")
	assert_eq(cells[1], "10")
	assert_eq(cells[9].split(" ").size(), 10)
	assert_eq(cells[9].split(" ")[0], "100000")
	node.flush()
	assert_eq(_lines.size(), 3, "不满一秒的尾巴在退出时写出")
	assert_eq(_lines[2].split(",")[1], "2")


func test_stamp_is_readable() -> void:
	assert_eq(FrameLog.stamp_now().length(), 23, "YYYY-MM-DDTHH:MM:SS.mmm")


func test_slow_frame_row_splits_script_draw_and_other() -> void:
	var node: FrameLog = FrameLog.new()
	node.sink = func(line: String) -> void: _lines.append(line)
	add_child_autofree(node)
	node.set_process(false)
	var stamp: Callable = func() -> String: return "2026-11-27T00:33:06.000"
	node.tick(1000000, stamp)
	node.tick(1010000, stamp)
	assert_eq(node.slow_rows(), 0, "10 ms 的帧不记")
	# 下一帧：脚本 30 ms（其中地形 25 ms、开面板建了 13 个节点）、渲染提交 5 ms，墙钟 120 ms，其余 85 ms 是进程外的停顿。
	node.mark_tail(1040000)
	node._pre_at = 1041000
	node._post_at = 1046000
	FrameLog._steps[&"sea_terrain"] = 25.0
	node._added = {"Button": 8, "Label": 4, "HdShipCard": 1}
	node.tick(1130000, stamp)
	assert_eq(node.slow_rows(), 1)
	var row: String = _lines[_lines.size() - 1]
	var want: String = "SLOW 2026-11-27T00:33:06.000,120.00,30.00,5.00,85.00,sea_terrain=25.00,"
	assert_eq(row, want + "Button×8 Label×4 HdShipCard×1")
	assert_true(node._added.is_empty(), "每帧清空新节点计数")
	assert_true(FrameLog._steps.is_empty(), "每帧清空各步")


func test_steps_recorded_only_while_log_is_on() -> void:
	FrameLog.detail_on = false
	assert_eq(FrameLog.begin(), 0, "日志关着时不取时钟")
	FrameLog.lap(&"x", FrameLog.begin())
	assert_false(FrameLog._steps.has(&"x"), "关着时不记")
	var node: FrameLog = FrameLog.new()
	node.sink = func(line: String) -> void: _lines.append(line)
	add_child(node)
	assert_true(FrameLog.detail_on)
	FrameLog.lap(&"x", FrameLog.begin())
	assert_true(FrameLog._steps.has(&"x"))
	node.free()
	assert_false(FrameLog.detail_on, "日志节点退出后关掉")
	assert_true(FrameLog._steps.is_empty())


func test_tail_runs_after_scripts() -> void:
	var node: FrameLog = FrameLog.new()
	node.sink = func(line: String) -> void: _lines.append(line)
	add_child_autofree(node)
	await wait_process_frames(3)
	assert_eq(node.process_priority, FrameLog.FIRST)
	var tail: Node = node.get_node("FrameLogTail")
	assert_eq(tail.name, "FrameLogTail")
	assert_eq(tail.process_priority, FrameLog.LAST)
	assert_gt(node._tail_at, 0, "尾随节点每帧记下脚本阶段结束")


func test_added_nodes_counted_by_script_class() -> void:
	var node: FrameLog = FrameLog.new()
	node.sink = func(line: String) -> void: _lines.append(line)
	add_child_autofree(node)
	node._added.clear()
	var label: Label = Label.new()
	add_child_autofree(label)
	var labels: int = node._added.get("Label", 0)
	assert_eq(labels, 1, "按引擎类名计")
	var card: LoadingCard = LoadingCard.new()
	add_child_autofree(card)
	var cards: int = node._added.get("LoadingCard", 0)
	assert_eq(cards, 1, "有脚本类名的按脚本类名计")
