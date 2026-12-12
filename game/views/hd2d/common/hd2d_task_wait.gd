# 主线程等 WorkerThreadPool 后台任务结束的共用写法（RC-409）。
# 不能直接 WorkerThreadPool.wait_for_task_completion 死等一个还没结束的任务：任务里只要有一处向渲染服务器
# 取数的同步调用（PrimitiveMesh.get_mesh_arrays、Texture2D.get_image 等），它就停下来等主线程处理渲染命令，
# 而主线程正停在等它——两边互等，窗口未响应（RC-089、RC-409；带窗口探针 2026-11-26 证实：死等 40 秒不结束，
# 边等边泵 0.3 秒完成）。这里没结束就替它处理渲染命令（RenderingServer.force_sync）再短睡，结束后才收任务。
# 另设上限：超过 limit_ms 毫秒仍没结束就记一条 ERROR 并放手——任务交给每帧回收的清单，结束后再收、再做善后，
# 宁可丢掉没搭完的东西，也不把进程挂死。
class_name Hd2dTaskWait
extends RefCounted

## 等待上限（毫秒）。正常的区块、树任务不到 1 秒；海上地形把 8 秒没搭完的区块就算卡住（LOAD_STALL_MS）；
## 这里再宽一点取 10 秒：玩家在“正在载入”上最多多等这么久，之后照常进下一个画面。
const LIMIT_MS: int = 10000

## 现行上限（测试可临时调小，用完还原成 LIMIT_MS）。
static var limit_ms: int = LIMIT_MS
## 超时放手、还没结束的任务：{"task": int, "what": String, "after": Callable, "keep": Array}。
static var _late: Array[Dictionary] = []
## 累计超时次数（测试与诊断用）。
static var timeouts: int = 0
## 累计泵了多少圈（测试用：非零说明确实等过没结束的任务）。
static var pumps: int = 0


## 等 task 结束并收掉它；task < 0 直接算完成。返回是否在上限内结束。
## 超时返回假：任务还在跑，调用方不能释放它正在用的东西；after（可空）留到它结束后在主线程调用。
## keep：任务用到的引用计数对象（共用资源、锁等）。对象方法的 Callable 只记对象号、不持有引用，超时放手后
## 调用方可能先释放；这里替任务留一份强引用，到回收时才放。
static func join(task: int, what: String, after: Callable = Callable(), keep: Array = []) -> bool:
	if task < 0:
		return true
	var started: int = Time.get_ticks_msec()
	while not WorkerThreadPool.is_task_completed(task):
		var waited: int = Time.get_ticks_msec() - started
		if waited > limit_ms:
			timeouts += 1
			push_error(
				(
					"HD2D_TASK_WAIT_TIMEOUT what=%s task=%d waited=%dms：放手，任务结束后再回收"
					% [what, task, waited]
				)
			)
			_late.append({"task": task, "what": what, "after": after, "keep": keep})
			var tree: SceneTree = Engine.get_main_loop() as SceneTree
			if tree != null and not tree.process_frame.is_connected(reap):
				tree.process_frame.connect(reap)
			return false
		RenderingServer.force_sync()
		OS.delay_usec(1000)
		pumps += 1
	WorkerThreadPool.wait_for_task_completion(task)
	if after.is_valid():
		after.call()
	return true


## 每帧回收超时放手的任务里已经结束的（已结束，收它不会卡）。
static func reap() -> void:
	for entry: Dictionary in _late.duplicate():
		var task: int = entry["task"]
		if not WorkerThreadPool.is_task_completed(task):
			continue
		WorkerThreadPool.wait_for_task_completion(task)
		_late.erase(entry)
		var after: Callable = entry["after"]
		if after.is_valid():
			after.call()
		print("HD2D_TASK_WAIT_LATE_DONE what=%s task=%d" % [entry["what"], task])
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if _late.is_empty() and tree != null and tree.process_frame.is_connected(reap):
		tree.process_frame.disconnect(reap)


## 给已经超时放手的任务补一个善后（只在它晚结束时才做的事，如释放先摘下来的节点）。
static func after_late(task: int, after: Callable) -> void:
	for entry: Dictionary in _late:
		if entry["task"] == task:
			entry["after"] = after


## 超时放手、还没回收的任务数。
static func late_count() -> int:
	return _late.size()
