# 城市几何的后台搭建任务（进港长帧，docs/release/perf.md）：在 WorkerThreadPool 上调 Hd2dCityGeometry.build，
# 节点树挂进场景之前可以在线程里建。视图每帧查 is_done，搭好后 take_root 在主线程挂上。
# 换图或离开港口时任务可能还在跑：主线程不能原地等（线程里建贴图、材质要等主线程处理渲染命令，
# 原地等会互相卡住），改为 abandon：任务搭完后在线程里直接释放节点树（还没挂进场景，可以在线程里释放）；
# 线程池要求每个任务都等一次才回收（否则绑定的 Callable 一直持有本对象与整套几何，退出时泄漏并崩溃），
# 弃置的任务号记在清单里，主线程每帧对已结束的调 wait_for_task_completion（已结束，不会卡）。
# 退出时（根节点离开场景树）任务可能还在跑：不收尾会卡死或在渲染服务器释放后崩溃，
# drain 在主线程循环 force_sync 处理线程排队的渲染命令，直到弃置的任务全部结束。
# 弃置时另持一份本对象的引用，等 wait_for_task_completion 返回后才放手：任务的 Callable 绑定着本对象，
# 常常是最后一份引用；引擎在 wait 里持着线程池的锁释放任务，连带释放本对象与整套几何，释放途中再碰线程池的锁
# 就卡死主线程（10-26 带窗口长跑第二圈回标题时必现：所有工作线程都空闲，只有主线程在等锁）。
class_name Hd2dCityBuildJob
extends RefCounted

## RC-409 乙：后台搭建的等待上限（毫秒；正常进港约 3 秒）。测试可临时调 timeout_ms，用完还原成它。
const TIMEOUT_MS: int = 15000

## 已弃置、还没回收的任务号。
static var _abandoned_tasks: Array[int] = []
## 任务号 → 弃置的搭建对象：回收时在 wait 之后才放手（见文件开头）。
static var _abandoned_jobs: Dictionary = {}
## 测试用：无头时也派到线程池（只给不建网格的替身几何用，空渲染器建网格不是线程安全的）。
static var force_thread: bool = false
## 后台搭建的等待上限（毫秒），见 timeout_ms。
static var timeout_ms: int = TIMEOUT_MS
## RC-409：本进程已按形状清单预读过程序几何体（Hd2dMeshBatch.warm_listed，首次派出任务前在主线程做一次）。
static var _shapes_warmed: bool = false
var geometry: Hd2dCityGeometry
## 港内水面（可为 null）：几何搭完后在同一线程里搭好挂上。
var harbor: Hd2dCityHarbor
## RC-409：新建一份同样配好、未搭的几何（视图给）。线程里撞上守卫（模型、形状、像素缺项）时，交回时用它
## 在主线程同步重搭，丢弃线程结果——清单没跟上时画面仍与同步搭建一致，只是这一次慢。
var rebuild_with: Callable
var _root: Node3D
var _task: int = -1
var _abandoned: bool = false
var _built: bool = false
var _lock: Mutex = Mutex.new()
## 线程里撞上过守卫（_run 末尾记下，_lock 保护）。
var _tainted: bool = false
var _rebuilt: bool = false
## RC-409 乙：派出时刻（毫秒）；超过 timeout_ms 仍没搭完、主线程还在出帧时弃置任务、主线程同步重搭。
var _started_at: int = 0


func _init(source: Hd2dCityGeometry) -> void:
	geometry = source


## 任务的 Callable 绑定自身作参数：绑定参数持有引用，视图放手后对象活到任务结束。
## 无头运行（GUT）用空渲染器，它的 RID 分配不是线程安全的，线程里建网格会与主线程处理渲染命令冲突；
## 这时就地同步搭，接口不变（is_done 立刻为真），视图的隐藏、挂上、弃置流程照常经过。
func start() -> void:
	if DisplayServer.get_name() == "headless" and not force_thread:
		_run(self)
		return
	warm_shapes()
	LoadTrace.stage("city.job_start")
	_started_at = Time.get_ticks_msec()
	_task = WorkerThreadPool.add_task(_run.bind(self))
	LoadTrace.task(_task)
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree != null and not tree.root.tree_exiting.is_connected(drain):
		tree.root.tree_exiting.connect(drain)


## 启动时（标题画面之前、读游戏数据的载入底板还盖着）预读形状清单，罗盘照转，读完收起底板：首次进港时
## 主线程少占约 0.4 秒（RC-409）。无头（测试）不预读，只收起底板；进港时 start 照旧兜底。
static func warm_at_boot(card: LoadingCard) -> void:
	if DisplayServer.get_name() != "headless":
		LoadingPulse.start(card)
		warm_shapes()
		LoadingPulse.stop()
	card.hide()


## 主线程上按形状清单（content/hd2d/city_prewarm.json）预读程序几何体，本进程只做一次（RC-409）。
static func warm_shapes() -> void:
	if _shapes_warmed:
		return
	_shapes_warmed = true
	LoadTrace.stage("city.warm_shapes")
	var started: int = Time.get_ticks_msec()
	var raw: Variant = Hd2dSceneDesc.new().read("city_prewarm.json").get("shapes", [])
	var keys: Array[String] = []
	for key: Variant in raw if raw is Array else []:
		keys.append(str(key))
	# RC-480：先收烤好的包（不碰渲染服务器）；包不符就整包不用，下面逐个读回兜底。
	var baked: Dictionary = Hd2dPrewarmBake.load_current()
	var adopted: int = 0
	if baked.has("shapes"):
		var shapes: Dictionary = baked["shapes"]
		adopted = Hd2dMeshBatch.adopt_shapes(shapes)
	else:
		var reason: String = str(baked.get("reason", ""))
		print("NK2_PREWARM baked_pack_rejected reason=%s fallback=read_back" % reason)
		LoadTrace.stage("city.warm_shapes baked_pack_rejected reason=" + reason)
		Diagnostics.warn(&"city.prewarm_bake_rejected", {"reason": reason})
	var read_back: int = Hd2dMeshBatch.warm_listed(keys)
	var line: String = (
		"baked=%d read_back=%d ms=%d" % [adopted, read_back, Time.get_ticks_msec() - started]
	)
	print("NK2_PREWARM " + line)
	LoadTrace.stage("city.warm_shapes done " + line)


## 搭完了吗（主线程每帧查）。线程结果撞上过守卫时，在这里（主线程）丢弃它、同步重搭，之后 geometry 是新的那份。
func is_done() -> bool:
	if _task >= 0 and not WorkerThreadPool.is_task_completed(_task):
		if not rebuild_with.is_valid() or Time.get_ticks_msec() - _started_at < timeout_ms:
			return false
		_give_up()
		return true
	_lock.lock()
	var redo: bool = _tainted and not _rebuilt and not _abandoned and rebuild_with.is_valid()
	_lock.unlock()
	if redo:
		_rebuild()
	return true


## RC-409 乙：任务超时仍没搭完（主线程还在出帧，只是线程慢或卡住）：弃置它（搭完后在线程里释放、每帧回收），
## 主线程同步重搭一份并记 ERROR。宁可这一次卡一下，也不让“正在载入”无限等。主线程本身被挡住时这里走不到，
## 那种互等由“线程里不调同步接口”（WorkerSyncGuard）根除。
func _give_up() -> void:
	var waited: int = Time.get_ticks_msec() - _started_at
	Diagnostics.error(&"view.city_build_timeout", {"waited_ms": waited})
	LoadTrace.stage("city.timeout_rebuild waited=%dms" % waited)
	abandon()
	var fresh: Hd2dCityGeometry = rebuild_with.call()
	var root: Node3D = fresh.build()
	if harbor != null:
		harbor.add_to(root, fresh)
	_lock.lock()
	geometry = fresh
	_root = root
	_rebuilt = true
	_lock.unlock()


func _rebuild() -> void:
	_finish()
	LoadTrace.stage("city.rebuild_on_main")
	Diagnostics.error(&"view.city_rebuilt_on_main", {"hits": WorkerSyncGuard.hits()})
	_lock.lock()
	var stale: Node3D = _root
	_root = null
	_rebuilt = true
	_lock.unlock()
	if stale != null:
		stale.free()
	geometry = rebuild_with.call()
	var root: Node3D = geometry.build()
	if harbor != null:
		harbor.add_to(root, geometry)
	_lock.lock()
	_root = root
	_lock.unlock()


## 搭好的节点树（调用前须 is_done 为真）；之后归调用方所有。
func take_root() -> Node3D:
	LoadTrace.stage("city.take_root")
	_finish()
	# RC-409：线程里缺形状没拼进去的块，在主线程补读、补拼（清单没跟上时才有）。
	Hd2dMeshBatch.finish_on_main()
	var root: Node3D = _root
	_root = null
	return root


## 不再要这次搭建的结果：不等任务；已搭完就立刻释放，否则任务搭完后在线程里释放。
func abandon() -> void:
	_lock.lock()
	_abandoned = true
	var root: Node3D = _root
	_root = null
	_lock.unlock()
	if root != null:
		root.free()
	if _task < 0:
		return
	LoadTrace.task(-1)
	_abandoned_tasks.append(_task)
	_abandoned_jobs[_task] = self
	_task = -1
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree != null and not tree.process_frame.is_connected(_reap):
		tree.process_frame.connect(_reap)


## 已弃置、还没回收的任务数（测试用）。
static func abandoned_count() -> int:
	return _abandoned_tasks.size()


## 阻塞收尾全部弃置任务（退出时用）：等待期间替线程处理渲染命令，不会互相卡住。
static func drain() -> void:
	for task: int in _abandoned_tasks:
		while not WorkerThreadPool.is_task_completed(task):
			RenderingServer.force_sync()
			OS.delay_usec(1000)
		WorkerThreadPool.wait_for_task_completion(task)
	_abandoned_tasks.clear()
	_abandoned_jobs.clear()


static func _reap() -> void:
	for task: int in _abandoned_tasks.duplicate():
		if WorkerThreadPool.is_task_completed(task):
			WorkerThreadPool.wait_for_task_completion(task)
			_abandoned_tasks.erase(task)
			_abandoned_jobs.erase(task)
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if _abandoned_tasks.is_empty() and tree != null and tree.process_frame.is_connected(_reap):
		tree.process_frame.disconnect(_reap)


func _run(_owner: Hd2dCityBuildJob) -> void:
	WorkerSyncGuard.begin_task()
	LoadTrace.step("job.begin")
	# 超时重搭时主线程会换掉 geometry：线程从头到尾只用派出时那一份。港内水面在超时后交给主线程，线程不再碰。
	_lock.lock()
	var built: Hd2dCityGeometry = geometry
	_lock.unlock()
	var root: Node3D = built.build()
	LoadTrace.step("job.harbor")
	_lock.lock()
	var water: Hd2dCityHarbor = harbor if not _abandoned else null
	_lock.unlock()
	if water != null:
		water.add_to(root, built)
	LoadTrace.step("job.done")
	var tainted: bool = WorkerSyncGuard.end_task()
	_lock.lock()
	_built = true
	_tainted = tainted
	var dropped: bool = _abandoned
	if not dropped:
		_root = root
	_lock.unlock()
	if dropped:
		root.free()


func _finish() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		LoadTrace.task(-1)
		_task = -1
