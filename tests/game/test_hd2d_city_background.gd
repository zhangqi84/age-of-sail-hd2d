# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：docs/architecture/hd2d.md §7、§11.4；docs/release/perf.md 进港长帧。城市几何在后台线程搭
# （background_build），搭好后挂上；离开港口时不等任务，弃置的任务结束后释放节点。
extends GutTest

const HD2D_PORT: PackedScene = preload("res://game/scenes/hd2d/port.tscn")


func _lisbon() -> CityMapDef:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	var path: String = directory.path_join("maps/city/000.json")
	if directory.is_empty() or not PackFiles.exists(path):
		pending("真实城市地图须设置 NEWKOUKAI2_DATA；缺数据不计为通过")
		return null
	var parsed: Variant = JSON.parse_string(PackFiles.read_text(path))
	var row: Dictionary = parsed if parsed is Dictionary else {}
	return CityMapDef.from_dict(row)


func _view(map: CityMapDef, background: bool) -> Hd2dCityView:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	assert_true(session.reset_title())
	var walk: CityWalkState = CityWalkRules.enter(map, 0)
	session.ctx.services.city._walk = walk
	var stage: Node3D = HD2D_PORT.instantiate()
	add_child_autofree(stage)
	var view: Hd2dCityView = stage.get_node("View")
	view.configure(session, ArtResolver.new("user://missing-data"), 0.0)
	view.background_build = background
	view.enter(0, walk)
	return view


## 进港长帧（docs/release/perf.md）：组合根打开 background_build 后，城市几何在后台线程搭，
## 搭好后挂上，结果与同步搭建相同；搭的过程中离开港口不等任务，弃置的任务结束后释放节点。
func test_background_build_attaches_same_geometry_and_abandons_cleanly() -> void:
	var map: CityMapDef = _lisbon()
	if map == null:
		return
	var direct: Hd2dCityView = _view(map, false)
	var expected: int = direct.geometry.fade_materials.size()
	var view: Hd2dCityView = _view(map, true)
	assert_true(view.is_building(), "后台搭建中")
	assert_null(view.geometry)
	assert_false(view.stage.world.visible, "搭好前世界节点先隐藏")
	await _until(func() -> bool: return not view.is_building())
	assert_false(view.is_building(), "搭建在 10 秒内结束")
	assert_not_null(view.geometry)
	assert_true(view.stage.world.visible)
	assert_eq(view.geometry.fade_materials.size(), expected, "与同步搭建的结果一致")
	assert_gt(view.signs.get_child_count(), 0, "挂牌随几何挂上")
	var leaving: Hd2dCityView = _view(map, true)
	assert_true(leaving.is_building())
	leaving.leave()
	assert_false(leaving.is_building(), "离开时不等任务")
	assert_lte(Hd2dCityBuildJob.abandoned_count(), 1, "还没搭完的在后台搭完后自行释放")
	await _until(func() -> bool: return Hd2dCityBuildJob.abandoned_count() == 0)
	assert_eq(Hd2dCityBuildJob.abandoned_count(), 0, "弃置的任务结束后已释放")
	# 退出时（soak 进港后立刻退出卡死或崩溃）：drain 阻塞收尾，主线程替线程处理渲染命令，不会互相卡住。
	var quitting: Hd2dCityView = _view(map, true)
	quitting.leave()
	var started: int = Time.get_ticks_msec()
	Hd2dCityBuildJob.drain()
	assert_eq(Hd2dCityBuildJob.abandoned_count(), 0, "退出收尾后没有剩下的任务")
	assert_lt(Time.get_ticks_msec() - started, 10000, "退出收尾在 10 秒内结束")


## RC-024：海上靠港切舞台时漫步状态已清空，几何要等自动存档之后的 city.entered 才开始搭。这段也要算搭建中，
## 组合根才会挂读取遮罩，否则 HUD 下面露空舞台（RCW-0119）。
func test_docking_counts_as_building_before_the_walk_exists() -> void:
	var map: CityMapDef = _lisbon()
	if map == null:
		return
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	assert_true(session.reset_title())
	session.ctx.services.city.reset()
	var stage: Node3D = HD2D_PORT.instantiate()
	add_child_autofree(stage)
	var view: Hd2dCityView = stage.get_node("View")
	view.configure(session, ArtResolver.new("user://missing-data"), 0.0)
	view.background_build = true
	view.enter(0, session.ctx.services.city.get_walk_state())
	assert_null(view.geometry, "切舞台时还没开始搭")
	assert_true(view.is_building(), "没开始搭也算搭建中")
	session.ctx.services.city._walk = CityWalkRules.enter(map, 0)
	var entered: GameEvent = GameEvent.new()
	entered.type = &"city.entered"
	view.on_event(entered)
	await _until(func() -> bool: return not view.is_building())
	assert_not_null(view.geometry, "挂上几何才算好")
	assert_true(view.stage.world.visible)
	var left: Hd2dCityView = _view(map, true)
	left.leave()
	assert_false(left.is_building(), "离开后不算")


## 等到条件成立，最多 10 秒（无头运行一帧只要十几微秒，按帧数等不够后台线程搭完）。
## 弃置的搭建对象要在 wait_for_task_completion 返回后才释放（10-26 带窗口长跑回标题必卡）。替身几何在释放时
## 往线程池派一个空任务（要拿线程池的锁）：若在 wait 里被连带释放，主线程会卡死在这里，测试超时。
func test_abandoned_job_is_released_after_wait_returns() -> void:
	Hd2dCityBuildJob.force_thread = true
	var geometry: SlowGeometry = SlowGeometry.new()
	var job: Hd2dCityBuildJob = Hd2dCityBuildJob.new(geometry)
	var watch: WeakRef = weakref(job)
	job.start()
	assert_false(job.is_done(), "替身几何搭建要 200 毫秒，派出后还没搭完")
	job.abandon()
	job = null
	geometry = null
	assert_eq(Hd2dCityBuildJob.abandoned_count(), 1)
	assert_true(watch.get_ref() != null, "弃置清单持有搭建对象")
	await _until(func() -> bool: return Hd2dCityBuildJob.abandoned_count() == 0)
	Hd2dCityBuildJob.force_thread = false
	assert_eq(Hd2dCityBuildJob.abandoned_count(), 0, "搭完后回收")
	assert_true(watch.get_ref() == null, "回收后搭建对象已释放")
	assert_eq(SlowGeometry.released, 1, "替身几何释放时向线程池派任务没有卡住")


func _until(done: Callable) -> void:
	var deadline: int = Time.get_ticks_msec() + 10000
	while not done.call() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame


## 不建网格的替身几何：搭建在线程里睡 200 毫秒；释放时往线程池派一个空任务再等它（拿线程池的锁）。
class SlowGeometry:
	extends Hd2dCityGeometry
	static var released: int = 0

	func _init() -> void:
		super(CityMapDef.new())
		released = 0

	func build() -> Node3D:
		OS.delay_msec(200)
		return Node3D.new()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_PREDELETE:
			var task: int = WorkerThreadPool.add_task(SlowGeometry._noop)
			WorkerThreadPool.wait_for_task_completion(task)
			released += 1

	static func _noop() -> void:
		pass
