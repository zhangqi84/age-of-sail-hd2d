# 需求：REQ-M13-PRESENT   验收：无（城内跑动性能优化与冷启管线预热）
# 加载遮罩期间短暂拉远整城预热管线并完整还原镜头与夜灯；指引层无变化时不重复触发重绘。
extends GutTest

const HD2D_PORT: PackedScene = preload("res://game/scenes/hd2d/port.tscn")


func after_each() -> void:
	Hd2dCityPipelinePrewarm.allow_headless = false


func _make_city_view() -> Dictionary:
	var synthetic: GameData = GameData.load_from(SyntheticData.write_package())
	var title: GameSession = GameSession.new(
		synthetic, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	assert_true(title.reset_title())
	title.ctx.state.calendar.tick = 24  # 白天：主角夜灯默认关闭
	var walk: CityWalkState = CityWalkState.new()
	walk.map = CityMapDef.new()
	walk.map.width = 48
	walk.map.height = 48
	walk.map.tiles.resize(48 * 48)
	walk.map.tiles.fill(0)
	walk.map.collision_meta = [0, 4, 8, 12]
	walk.port_id = 0
	walk.camera = Vector2i(4, 3)
	walk.relative = Vector2i(10, 10)
	title.ctx.services.city._walk = walk
	var port: Node3D = HD2D_PORT.instantiate()
	add_child_autofree(port)
	var view: Hd2dCityView = port.get_node("View")
	view.background_build = false
	view.configure(title, ArtResolver.new("user://missing-hd2d"), 1.0)
	view.idle_frames = false
	view.enter(0, walk)
	return {"view": view, "walk": walk}


func test_city_pipeline_prewarm_sweeps_and_restores_camera_and_light() -> void:
	Hd2dCityPipelinePrewarm.allow_headless = true
	var ctx: Dictionary = _make_city_view()
	var view: Hd2dCityView = ctx["view"]
	var base_bounds: Rect2 = view.stage.rig.bounds
	var base_distance: float = view.stage.rig.distance
	var base_far: float = view.stage.rig.camera.far
	assert_false(view.hero_light.visible, "白天主角夜灯默认关闭")
	assert_true(Hd2dCityPipelinePrewarm.step(view), "第 1 步拉远镜头覆盖整城")
	assert_gt(view.stage.rig.distance, base_distance, "预热期间镜头拉远")
	assert_eq(view.stage.rig.bounds, Rect2(), "预热期间放开取景限位")
	assert_true(view.hero_light.visible, "预热期间点亮夜灯以编位置光变体")
	assert_true(Hd2dCityPipelinePrewarm.step(view), "第 2 步继续保持概览视点")
	assert_true(Hd2dCityPipelinePrewarm.step(view), "第 3 步切回主角正常视点")
	assert_eq(view.stage.rig.bounds, base_bounds, "还原取景限位")
	assert_almost_eq(view.stage.rig.distance, base_distance, 0.001, "还原镜头距离")
	assert_almost_eq(view.stage.rig.camera.far, base_far, 0.001, "还原远裁剪面")
	assert_false(view.hero_light.visible, "还原白天夜灯关闭态")
	assert_false(Hd2dCityPipelinePrewarm.step(view), "同一几何完成后不再重复预热")
	view.leave()


func test_city_pipeline_prewarm_finish_restores_when_interrupted() -> void:
	Hd2dCityPipelinePrewarm.allow_headless = true
	var ctx: Dictionary = _make_city_view()
	var view: Hd2dCityView = ctx["view"]
	var base_distance: float = view.stage.rig.distance
	assert_true(Hd2dCityPipelinePrewarm.step(view))
	assert_gt(view.stage.rig.distance, base_distance)
	Hd2dCityPipelinePrewarm.finish(view)
	assert_almost_eq(view.stage.rig.distance, base_distance, 0.001, "中断收尾立即还原镜头")
	assert_false(view.hero_light.visible, "中断收尾立即还原夜灯")
	view.leave()


func test_city_wayfinding_caches_doors_and_skips_unchanged_redraw() -> void:
	var ctx: Dictionary = _make_city_view()
	var view: Hd2dCityView = ctx["view"]
	var way: Hd2dCityWayfinding = view.wayfinding
	assert_not_null(way)
	var redraws: Array[int] = [0]
	way.overlay.draw.connect(func() -> void: redraws[0] += 1)
	way.update(Vector2.ZERO)
	await get_tree().process_frame
	var after_first: int = redraws[0]
	for _i: int in 5:
		way.update(Vector2.ZERO)
	await get_tree().process_frame
	assert_eq(redraws[0], after_first, "指引层内容为空且未变化时不重复重绘")
	view.leave()
