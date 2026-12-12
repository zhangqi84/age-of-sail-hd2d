# 验收：无（RC-409 回归：海上靠港切进城时主线程死等后台区块任务，窗口未响应）
# 原因：Hd2dSeaTerrain.wait_idle（离开海上、暂停、换档时调）直接 WorkerThreadPool.wait_for_task_completion 死等
# 还没结束的任务；任务里有向渲染服务器取数的同步调用时两边互等（带窗口探针 2026-11-26 证实）。
# 现在经 Hd2dTaskWait.join 边等边替任务处理渲染命令，并设上限：超时记 ERROR、放手，任务结束后再回收。
# 无头下渲染调用不会互等，这里核对的是：留着没结束的任务离开海上能在限时内返回、节点不漏、超时不挂死。
extends GutTest

var _marks: Array[int] = []


func after_each() -> void:
	Hd2dTaskWait.limit_ms = Hd2dTaskWait.LIMIT_MS
	for frame: int in 300:
		if Hd2dTaskWait.late_count() == 0:
			break
		await wait_process_frames(1)
	assert_eq(Hd2dTaskWait.late_count(), 0, "超时放手的任务都回收了")


static func _slow_node(info: Dictionary, lock: Mutex, sleep_ms: int) -> void:
	OS.delay_msec(sleep_ms)
	var node: Node3D = Node3D.new()
	lock.lock()
	info["node"] = node
	lock.unlock()


func _mark(value: int) -> void:
	_marks.append(value)


func test_join_pumps_until_unfinished_task_ends() -> void:
	var pumps: int = Hd2dTaskWait.pumps
	var task: int = WorkerThreadPool.add_task(func() -> void: OS.delay_msec(200))
	var started: int = Time.get_ticks_msec()
	_marks.clear()
	assert_true(Hd2dTaskWait.join(task, "测试", _mark.bind(1)), "上限内结束")
	assert_gt(Hd2dTaskWait.pumps, pumps, "等的时候在泵渲染命令，不是死等")
	assert_gte(Time.get_ticks_msec() - started, 150, "确实等到任务结束")
	assert_eq(_marks, [1] as Array[int], "结束后做善后")
	assert_true(Hd2dTaskWait.join(-1, "没有任务"), "没有任务直接算完成")


func test_join_gives_up_after_limit_and_reaps_later() -> void:
	Hd2dTaskWait.limit_ms = 100
	var timeouts: int = Hd2dTaskWait.timeouts
	var task: int = WorkerThreadPool.add_task(func() -> void: OS.delay_msec(700))
	var started: int = Time.get_ticks_msec()
	_marks.clear()
	assert_false(Hd2dTaskWait.join(task, "测试超时", _mark.bind(2)), "超时返回假")
	assert_lt(Time.get_ticks_msec() - started, 500, "到上限就放手，不等任务")
	assert_push_error("HD2D_TASK_WAIT_TIMEOUT", "超时记一条带任务信息的 ERROR")
	assert_eq(Hd2dTaskWait.timeouts, timeouts + 1)
	assert_eq(Hd2dTaskWait.late_count(), 1, "任务进待回收清单")
	assert_eq(_marks, [] as Array[int], "任务没结束前不做善后")
	for frame: int in 300:
		if Hd2dTaskWait.late_count() == 0:
			break
		await wait_process_frames(1)
	assert_eq(_marks, [2] as Array[int], "任务结束后在主线程补做善后")


## 离开海上（_exit_tree → wait_idle）时还留着没搭完的区块任务：限时内返回，任务拼出的节点释放掉。
func test_leaving_sea_with_unfinished_chunk_task_returns_in_time() -> void:
	var terrain: Hd2dSeaTerrain = Hd2dSeaTerrain.new()
	var info: Dictionary = {"state": "loading", "task": -1, "node": null}
	info["task"] = WorkerThreadPool.add_task(_slow_node.bind(info, terrain._mutex, 300))
	terrain._chunks[Vector2i(3, 4)] = info
	var pumps: int = Hd2dTaskWait.pumps
	var started: int = Time.get_ticks_msec()
	terrain.wait_idle()
	var took: int = Time.get_ticks_msec() - started
	assert_lt(took, 3000, "离开海上限时内完成（%d 毫秒）" % took)
	assert_gt(Hd2dTaskWait.pumps, pumps, "等区块任务时在泵")
	assert_true(terrain._chunks.is_empty(), "没搭完的区块从登记里去掉")
	assert_true(terrain._stale.is_empty())
	var left: Node = info["node"]
	assert_null(left, "任务拼出的节点已释放")
	terrain.free()
	assert_no_new_orphans()


## 区块任务真卡住：到上限放手，离开海上不挂死；地形节点先释放，任务晚结束后它拼出的节点照样回收。
func test_leaving_sea_with_stuck_chunk_task_does_not_hang() -> void:
	Hd2dTaskWait.limit_ms = 100
	var terrain: Hd2dSeaTerrain = Hd2dSeaTerrain.new()
	var info: Dictionary = {"state": "loading", "task": -1, "node": null}
	info["task"] = WorkerThreadPool.add_task(_slow_node.bind(info, terrain._mutex, 700))
	terrain._chunks[Vector2i(3, 4)] = info
	var started: int = Time.get_ticks_msec()
	terrain.wait_idle()
	assert_lt(Time.get_ticks_msec() - started, 500, "到上限就放手")
	assert_push_error("HD2D_TASK_WAIT_TIMEOUT")
	terrain.free()
	for frame: int in 300:
		if Hd2dTaskWait.late_count() == 0:
			break
		await wait_process_frames(1)
	assert_eq(Hd2dTaskWait.late_count(), 0, "任务结束后回收")
	var late: Node = info["node"]
	assert_null(late, "晚到的节点也释放了")
	assert_no_new_orphans()


## 树解码任务卡住时离开海上：任务还在读它的区块节点，区块先从地形上摘下来不随地形释放，任务结束后才释放。
func test_stuck_tree_task_keeps_its_chunk_until_done() -> void:
	Hd2dTaskWait.limit_ms = 100
	var terrain: Hd2dSeaTerrain = Hd2dSeaTerrain.new()
	var chunk: Hd2dSeaChunk = Hd2dSeaChunk.new()
	terrain.add_child(chunk)
	var k: Vector2i = Vector2i(5, 6)
	terrain._chunks[k] = {"state": "ready", "task": -1, "node": chunk}
	terrain._tree_job = {"chunk": k, "sector": Vector2i.ZERO, "bufs": []}
	terrain._tree_task = WorkerThreadPool.add_task(func() -> void: OS.delay_msec(700))
	var started: int = Time.get_ticks_msec()
	terrain.wait_idle()
	assert_lt(Time.get_ticks_msec() - started, 500, "到上限就放手")
	assert_push_error("HD2D_TASK_WAIT_TIMEOUT")
	assert_eq(terrain._tree_task, -1)
	assert_false(terrain._chunks.has(k), "那个区块从登记里去掉")
	assert_null(chunk.get_parent(), "区块从地形上摘下来")
	terrain.free()
	assert_true(is_instance_valid(chunk), "地形释放时任务还没结束，区块还在")
	for frame: int in 300:
		if Hd2dTaskWait.late_count() == 0:
			break
		await wait_process_frames(1)
	assert_false(is_instance_valid(chunk), "任务结束后区块释放")
	assert_no_new_orphans()
