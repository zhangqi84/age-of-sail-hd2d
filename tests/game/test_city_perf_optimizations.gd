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
	# 合成 48×48 空图不复用里斯本 map_id=0，避免继承 city_frontages.json 的里斯本区域镜头。
	walk.map.map_id = 999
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


func test_city_pipeline_prewarm_does_not_poison_palace_camera_zoom_base_distance() -> void:
	Hd2dCityPipelinePrewarm.allow_headless = true
	var ctx: Dictionary = _make_city_view()
	var view: Hd2dCityView = ctx["view"]
	var base_distance: float = view.stage.rig.distance
	view.geometry.houses.spec["camera_zones"] = [
		{"rect": [10, 10, 8, 20], "zoom": 1.45, "lead": 4.0, "seconds": 0.6, "margin": 1.5}
	]
	view.zoom._geometry = null
	# 模拟真实进城顺序：几何刚挂上后 loading 帧先拉远预热，下一帧 _process 跑 zoom.advance，再结束预热。
	assert_true(Hd2dCityPipelinePrewarm.step(view))
	var overview: float = view.stage.rig.distance
	assert_gt(overview, base_distance * 2.0)
	view._process(1.0 / 60.0)
	assert_true(Hd2dCityPipelinePrewarm.step(view))
	view._process(1.0 / 60.0)
	assert_true(Hd2dCityPipelinePrewarm.step(view))
	assert_almost_eq(view.stage.rig.distance, base_distance, 0.001, "预热结束后回到正常基准距离")
	# 主角走进王宫区域：只能按 27m × 1.45 拉远，不能按预热概览距离 220m 拉飞。
	view.hero.position = Vector3(14.0, 0.0, 18.0)
	for _frame: int in 45:
		view._process(1.0 / 60.0)
	assert_almost_eq(view.zoom.base_distance, base_distance, 0.001, "王宫区域基准距离不能被预热概览污染")
	assert_almost_eq(view.stage.rig.distance, base_distance * 1.45, 0.01)
	# 主角走出王宫区域与回差带：回到正常基准距离。
	view.hero.position = Vector3(35.0, 0.0, 35.0)
	for _frame: int in 45:
		view._process(1.0 / 60.0)
	assert_almost_eq(view.stage.rig.distance, base_distance, 0.01)
	view.leave()


func test_city_pipeline_prewarm_from_zoomed_palace_restores_canonical_base_distance() -> void:
	Hd2dCityPipelinePrewarm.allow_headless = true
	var ctx: Dictionary = _make_city_view()
	var view: Hd2dCityView = ctx["view"]
	var base_distance: float = view.stage.base_distance
	assert_gt(base_distance, 0.0)
	view.geometry.houses.spec["camera_zones"] = [
		{"rect": [10, 10, 8, 20], "zoom": 1.45, "lead": 4.0, "seconds": 0.6, "margin": 1.5}
	]
	view.zoom._geometry = null
	# 先处于王宫区域 1.45x 拉远态（模拟同阶段读档切换港口）。
	view.hero.position = Vector3(14.0, 0.0, 18.0)
	for _frame: int in 45:
		view._process(1.0 / 60.0)
	assert_almost_eq(view.stage.rig.distance, base_distance * 1.45, 0.01)
	# 切到新城市几何（无 camera_zones）并执行预热：结束后必须恢复到 27m 基准而非 39.15m 或概览距离。
	view.geometry = view._new_geometry()
	view.geometry.houses.spec["camera_zones"] = []
	assert_true(Hd2dCityPipelinePrewarm.step(view))
	view._process(1.0 / 60.0)
	assert_true(Hd2dCityPipelinePrewarm.step(view))
	view._process(1.0 / 60.0)
	assert_true(Hd2dCityPipelinePrewarm.step(view))
	assert_almost_eq(view.stage.rig.distance, base_distance, 0.001)
	assert_almost_eq(view.zoom.base_distance, base_distance, 0.001)
	assert_almost_eq(view.zoom.factor, 1.0, 0.001)
	assert_almost_eq(view.zoom.lead, 0.0, 0.001)
	var expected_focus: Vector3 = view.hero.position - Vector3(0.0, 0.0, Hd2dCityView.CAMERA_LEAD_M)
	assert_almost_eq(view.stage.rig.focus.x, expected_focus.x, 0.001)
	assert_almost_eq(view.stage.rig.focus.z, expected_focus.z, 0.001)
	view.leave()


func test_city_switch_from_zoomed_palace_without_prewarm_resets_focus_and_distance() -> void:
	Hd2dCityPipelinePrewarm.allow_headless = false
	var ctx: Dictionary = _make_city_view()
	var view: Hd2dCityView = ctx["view"]
	var walk: CityWalkState = ctx["walk"]
	var base_distance: float = view.stage.base_distance
	assert_gt(base_distance, 0.0)
	view.geometry.houses.spec["camera_zones"] = [
		{
			"rect": [10, 10, 16, 20],
			"zoom": 1.45,
			"lead": 4.0,
			"seconds": 0.6,
			"margin": 1.5,
			"tilt": 0.6,
		}
	]
	view.zoom._geometry = null
	# 先在王宫区稳定到 1.45x 与 4m 北偏。
	view.hero.position = Vector3(18.0, 0.0, 20.0)
	for _frame: int in 45:
		view._process(1.0 / 60.0)
	assert_almost_eq(view.stage.rig.distance, base_distance * 1.45, 0.01)
	assert_almost_eq(view.zoom.lead, 4.0, 0.01)
	assert_almost_eq(
		view.stage.rig.focus.z,
		view.hero.position.z - Hd2dCityView.CAMERA_LEAD_M - 4.0,
		0.01,
		"王宫区内焦点应北偏 4m"
	)
	# 复用同一视图、不启用预热切到另一张无区地图：首帧和静置 60 帧后距离与焦点均不得残留旧港 4m 北偏。
	var next_map: CityMapDef = CityMapDef.new()
	next_map.map_id = 3
	next_map.width = 48
	next_map.height = 48
	next_map.tiles.resize(48 * 48)
	next_map.tiles.fill(0)
	next_map.collision_meta = [0, 4, 8, 12]
	walk.map = next_map
	walk.camera = Vector2i(10, 10)
	walk.relative = Vector2i(14, 14)
	view.refresh()
	var expected_z: float = view.hero.position.z - Hd2dCityView.CAMERA_LEAD_M
	assert_almost_eq(view.stage.rig.distance, base_distance, 0.001, "换图首帧即恢复基准距离")
	assert_almost_eq(view.zoom.lead, 0.0, 0.001, "换图首帧即清零 lead")
	assert_almost_eq(view.stage.rig.focus.z, expected_z, 0.001, "换图首帧焦点不得残留旧港 4m 北偏")
	for _frame: int in 60:
		view._process(1.0 / 60.0)
	assert_almost_eq(view.stage.rig.distance, base_distance, 0.001)
	assert_almost_eq(view.zoom.lead, 0.0, 0.001)
	assert_almost_eq(view.stage.rig.focus.z, expected_z, 0.001, "静置 60 帧焦点仍与主角对齐")
	# 防御兜底：即使外部直接替换 geometry 未经 _build_geometry，advance() 也必须因 lead 归零触发重对焦。
	view.geometry.houses.spec["camera_zones"] = [
		{"rect": [10, 10, 24, 24], "zoom": 1.45, "lead": 4.0, "seconds": 0.6, "margin": 1.5}
	]
	view.zoom._geometry = null
	for _frame: int in 45:
		view._process(1.0 / 60.0)
	assert_almost_eq(view.zoom.lead, 4.0, 0.01)
	view.geometry = view._new_geometry()
	view.geometry.houses.spec["camera_zones"] = []
	view._process(1.0 / 60.0)
	assert_almost_eq(view.stage.rig.distance, base_distance, 0.001)
	assert_almost_eq(view.zoom.lead, 0.0, 0.001)
	assert_almost_eq(view.stage.rig.focus.z, expected_z, 0.001, "直接换几何首帧重对焦归零")
	view.leave()
	await get_tree().process_frame


func test_city_pipeline_prewarm_leave_and_refocus_guard() -> void:
	Hd2dCityPipelinePrewarm.allow_headless = true
	var ctx: Dictionary = _make_city_view()
	var view: Hd2dCityView = ctx["view"]
	var base_bounds: Rect2 = view.stage.rig.bounds
	var base_distance: float = view.stage.rig.distance
	assert_true(Hd2dCityPipelinePrewarm.step(view))
	assert_true(Hd2dCityPipelinePrewarm.is_active(view))
	var overview_focus: Vector3 = view.stage.rig.focus
	view._refocus()
	assert_eq(view.stage.rig.focus, overview_focus, "预热期间 _refocus 不应打断全城概览焦点")
	# 模拟预热期间窗口缩放重算景深：结束后景深距离必须随基准距离一起还原。
	view.stage._apply_dof()
	assert_gt(view.stage.attributes.dof_blur_far_distance, base_distance + 20.0)
	# 未外部调用 finish 直接 leave() 也必须兜底还原镜头、景深与限位。
	view.leave()
	assert_false(Hd2dCityPipelinePrewarm.is_active(view))
	assert_almost_eq(view.stage.rig.distance, base_distance, 0.001)
	assert_almost_eq(view.stage.attributes.dof_blur_far_distance, base_distance + 12.0, 0.001)
	assert_eq(view.stage.rig.bounds, base_bounds)
	assert_false(view.hero_light.visible)
	# 预热活跃期直接移出场景树（_exit_tree）：不报 !is_inside_tree()，且正确收尾还原。
	var ctx2: Dictionary = _make_city_view()
	var view2: Hd2dCityView = ctx2["view"]
	var base2: float = view2.stage.rig.distance
	assert_true(Hd2dCityPipelinePrewarm.step(view2))
	assert_true(Hd2dCityPipelinePrewarm.is_active(view2))
	var port2: Node = view2.get_parent()
	port2.get_parent().remove_child(port2)
	assert_false(Hd2dCityPipelinePrewarm.is_active(view2))
	assert_almost_eq(view2.stage.rig.distance, base2, 0.001)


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
