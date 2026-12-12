# 验收：无（线 8 夹具普查 11-22：UiScale 回调表随会话重建只涨不跌；逻辑修复）
extends GutTest


## 反复建、拆整套界面（GameUi 及其各屏都登记 UiScale 回调），回调表长度不随次数上涨。
func test_rebuilding_ui_many_times_keeps_listener_count_flat() -> void:
	var counts: Array[int] = []
	for round: int in 6:
		var host: GameUi = GameUi.new()
		add_child(host)
		await wait_process_frames(2)
		counts.append(UiScale.listener_count())
		host.queue_free()
		await wait_process_frames(2)
	assert_gt(counts[0], 0, "界面确实登记了回调")
	assert_eq(counts[-1], counts[1], "重建 6 次后回调表不涨（%s）" % [counts])


## 对象释放后的回调在下一次登记时就剔除，不必等 announce。
func test_freed_listener_pruned_on_next_listen() -> void:
	UiScale._prune()  # 前一条用例拆掉的界面留下的失效项先清掉，基数才准。
	var node: Node = Node.new()
	add_child(node)
	var before: int = UiScale.listener_count()
	UiScale.listen(node.get_name)
	assert_eq(UiScale.listener_count(), before + 1)
	node.free()
	var other: Node = Node.new()
	add_child_autofree(other)
	UiScale.listen(other.get_name)
	assert_eq(UiScale.listener_count(), before + 1, "失效的那条已剔除，只剩新登记的")
	UiScale.unlisten(other.get_name)
