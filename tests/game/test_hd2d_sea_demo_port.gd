# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 迁自航行 demo 的海上视图功能（主导 2026-10-22）：地貌光照插值（HD2D-28）、港口徽标与夜灯、目的地标记（NAV-17）、
# 载入遮罩、闪电提曝光。参数见 content/hd2d/scenes/sea.json 的 biome_light、ports、markers、loading、weather 段。
extends GutTest

const HD2D_SEA: PackedScene = preload("res://game/scenes/hd2d/sea.tscn")
const RELOAD_ROUNDS: int = 20
## 每轮最多等 15 秒（短于视图的遮罩超时兜底 20 秒，揭开只可能是因为载好了）
const RELOAD_WAIT_MS: int = 15000


func sea_desc() -> Dictionary:
	return Hd2dSceneDesc.new().scene(&"sea")


func biome() -> Hd2dSeaBiomeLight:
	var light: Hd2dSeaBiomeLight = Hd2dSeaBiomeLight.new()
	light.configure(Hd2dSceneDesc.section(sea_desc(), "biome_light"), ArtResolver.new())
	return light


func only(light: Hd2dSeaBiomeLight, key: String) -> PackedFloat32Array:
	var weights: PackedFloat32Array = PackedFloat32Array()
	weights.resize(light.keys.size())
	weights[light.keys.find(key)] = 1.0
	return weights


func _num(values: Dictionary, key: String) -> float:
	var value: float = values[key]
	return value


func col(values: Dictionary, key: String) -> Color:
	var value: Color = values[key]
	return value


func _day() -> Hd2dLightPreset:
	return Hd2dLightPreset.from_desc(Hd2dSceneDesc.new().lights(), &"day")


func test_biome_weights_load_sum_to_one_and_wrap_east_west() -> void:
	var light: Hd2dSeaBiomeLight = biome()
	assert_true(light.is_ready(), "地貌权重场三张图都能解析")
	for point: Vector2 in [Vector2(10, 300), Vector2(1100, 540), Vector2(2150, 1079)]:
		var weights: PackedFloat32Array = light.weights_at(point)
		var total: float = 0.0
		for value: float in weights:
			total += value
		assert_almost_eq(total, 1.0, 0.0001, "权重和为 1 %s" % point)
		var wrapped: PackedFloat32Array = light.weights_at(point + Vector2(2160, 0))
		for index: int in weights.size():
			assert_almost_eq(wrapped[index], weights[index], 0.0001, "东西向首尾相接")


func _cycle(tick: int, forced: StringName = &"") -> Hd2dSeaDaylight:
	var clock: Hd2dSeaDaylight = Hd2dSeaDaylight.new()
	clock.presets = Hd2dSeaDaylight.merged_presets(Hd2dSceneDesc.new().lights(), sea_desc())
	clock.advance(0.0, tick, 0.0, forced)
	return clock


func test_target_applies_profile_by_weather_and_daypart() -> void:
	var light: Hd2dSeaBiomeLight = biome()
	var boreal: Dictionary = Hd2dSceneDesc.section(light.profiles, "boreal")
	var weights: PackedFloat32Array = only(light, "boreal")
	var clear: Dictionary = light.target(_day(), weights, &"clear", _cycle(36))
	assert_almost_eq(
		_num(clear, "saturation"), Hd2dSceneDesc.number(boreal, "env_saturation", 1.0), 1e-4
	)
	assert_eq(
		col(clear, "sun_color"), Hd2dSceneDesc.color(boreal, "sun_color", Color.BLACK), "白天换阳光色"
	)
	assert_almost_eq(_num(clear, "glare"), Hd2dSceneDesc.number(boreal, "glare", 0.0), 1e-4)
	assert_almost_eq(_num(clear, "fog"), 0.0, 1e-4, "档案关掉距离雾")
	var night: Hd2dLightPreset = Hd2dLightPreset.from_desc(Hd2dSceneDesc.new().lights(), &"night")
	var dark: Dictionary = light.target(night, weights, &"clear", _cycle(0))
	assert_eq(col(dark, "sun_color"), night.sun_color, "夜间月光不能被地区暖光覆盖")
	assert_lt(_num(dark, "spark_gain"), _num(clear, "spark_gain"))
	assert_almost_eq(_num(dark, "glare"), 0.0, 1e-4, "夜里不加逆光")
	var storm: Dictionary = light.target(_day(), weights, &"storm", _cycle(36, &"storm"))
	assert_almost_eq(_num(storm, "glare"), 0.0, 1e-4)
	assert_almost_eq(_num(storm, "fog"), 1.0, 1e-4, "暴风雾不受地貌影响")
	var plain: Dictionary = light.target(_day(), only(light, "s1"), &"clear", _cycle(36))
	assert_eq(col(plain, "sun_color"), _day().sun_color, "s1 档案无修正")
	assert_almost_eq(_num(plain, "saturation"), 1.0, 1e-4)
	var half: Dictionary = Hd2dSeaBiomeLight.blend(plain, clear, 0.5)
	var expected: float = (1.0 + Hd2dSceneDesc.number(boreal, "env_saturation", 1.0)) / 2.0
	assert_almost_eq(_num(half, "saturation"), expected, 1e-4, "平滑插值")


func test_missing_weights_disable_correction() -> void:
	var light: Hd2dSeaBiomeLight = Hd2dSeaBiomeLight.new()
	light.configure(Hd2dSceneDesc.section(sea_desc(), "biome_light"), null)
	assert_false(light.is_ready())
	assert_eq(light.weights_at(Vector2(100, 100)).size(), 0)
	var result: Dictionary = light.target(_day(), PackedFloat32Array(), &"clear", _cycle(36))
	assert_eq(col(result, "sun_color"), _day().sun_color)
	assert_almost_eq(_num(result, "exposure"), 1.0, 1e-4)


func test_markers_use_textures_and_blink() -> void:
	var markers: Hd2dSeaMarkers = Hd2dSeaMarkers.new()
	add_child_autofree(markers)
	markers.configure(Hd2dSceneDesc.section(sea_desc(), "markers"), ArtResolver.new(), 1.0)
	assert_true(markers.destination.mesh is PlaneMesh, "目的地用贴图平面，不是占位块")
	assert_true(markers.cursor.mesh is PlaneMesh)
	var material: StandardMaterial3D = (markers.destination.mesh as PlaneMesh).material
	assert_almost_eq(material.uv1_scale.x, 0.5, 1e-4, "横排 2 帧取一帧")
	markers.show_destination(Vector3(3, 0, 4), true)
	assert_true(markers.destination.visible)
	assert_almost_eq(markers.destination.position, Vector3(3, markers.lift, 4), Vector3.ONE * 1e-4)
	markers._process(markers.frame_seconds + 0.01)
	assert_almost_eq(material.uv1_offset.x, 0.5, 1e-4, "到时换下一帧")
	markers.show_destination(Vector3.ZERO, false)
	assert_false(markers.destination.visible)


func test_missing_marker_textures_fall_back_to_placeholder() -> void:
	var markers: Hd2dSeaMarkers = Hd2dSeaMarkers.new()
	add_child_autofree(markers)
	markers.configure({"destination": "hd2d:sea:marker:none", "cursor": ""}, ArtResolver.new(), 1.0)
	assert_true(markers.destination.mesh is BoxMesh, "缺贴图用占位色块")
	markers.show_cursor(Vector3(1, 0, 1))
	assert_true(markers.cursor.visible)


func test_port_plaques_and_night_lights_attach_to_chunk() -> void:
	var layer: Hd2dPortMarkerLayer = Hd2dPortMarkerLayer.new()
	add_child_autofree(layer)
	layer.configure(sea_desc(), 1.0, null)
	layer.resolver = ArtResolver.new()
	var chunk: Hd2dSeaChunk = Hd2dSeaChunk.new()
	chunk.chunk = Vector2i(1, 2)
	chunk.rect = Rect2(200, 230, 320, 215)
	chunk.core = Rect2(240, 270, 240, 135)
	chunk.ports = [{"id": 7, "x": 250, "y": 280, "h": 0.3}, {"id": 9, "x": 300, "y": 300, "h": 0.2}]
	add_child_autofree(chunk)
	layer.attach_chunk(chunk)
	var plaque: Node3D = chunk.get_node_or_null("Plaque_7")
	assert_not_null(plaque, "港口挂牌徽标挂在区块节点下")
	var first: Dictionary = chunk.ports[0]
	assert_almost_eq(plaque.position.x, chunk.port_local(first).x, 1e-4)
	assert_eq(layer.night_lights().size(), 2, "每港一盏夜灯")
	for lamp: Node3D in layer.night_lights():
		assert_false(lamp.visible, "白天不亮")
		assert_not_null(lamp.get_node_or_null("Lantern"), "每盏夜灯带一盏自发光小灯笼")
		assert_eq(lamp.find_children("*", "Light3D", true, false).size(), 0, "夜灯不用点光（NAV-23）")
	assert_eq(layer.glow_points().size(), 0, "白天没有暖光晕")
	assert_eq(layer.lamp_points().size(), 0, "白天不给区块着色器点灯")
	layer.set_night(true)
	for lamp: Node3D in layer.night_lights():
		assert_true(lamp.visible, "夜里点亮")
	assert_eq(layer.lamp_points().size(), 2, "夜里两盏灯交给区块着色器")
	var meshes: Array[Node] = plaque.find_children("*", "MeshInstance3D", true, false)
	assert_gt(meshes.size(), 0)
	var plaque_mesh: MeshInstance3D = meshes[0]
	assert_not_null(plaque_mesh.material_overlay, "夜里徽标挂受光叠层（点光照不到徽标了）")
	layer.set_night(false)
	assert_null(plaque_mesh.material_overlay, "白天去掉")
	layer.set_night(true)
	var glows: Array[Vector3] = layer.glow_points()
	assert_eq(glows.size(), 2, "夜里每港一处屏幕暖光晕")
	assert_almost_eq(glows[0], chunk.to_global(chunk.port_local(first)), Vector3.ONE * 1e-4)
	remove_child(chunk)
	chunk.free()
	assert_eq(layer.night_lights().size(), 0, "区块卸载后夜灯随之释放")


func test_sea_view_destination_cover_and_biome_light() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	assert_true(session.reset_title())
	var stage: Node3D = HD2D_SEA.instantiate()
	add_child_autofree(stage)
	var view: Hd2dSeaView = stage.get_node("View")
	view.configure(session, ArtResolver.new(), 1000.0)
	view.enter(session.ctx.state)
	assert_not_null(view.selector, "选格光标即标记层的光标")
	assert_eq(
		view.cover.visible,
		view.ground.is_streaming() and not view.ground.is_ready_at(view._position),
		"区块没载好时盖载入遮罩"
	)
	view.controls.path = [view._position + Vector2i(3, 0), view._position + Vector2i(5, 1)]
	view._process(0.016)
	assert_true(view.markers.destination.visible, "有路径时显示目的地")
	var goal: Vector3 = view.ship_point(view._position + Vector2i(5, 1))
	assert_almost_eq(view.markers.destination.position.x, goal.x, 1e-4)
	view.stop_path()
	view._process(0.016)
	assert_false(view.markers.destination.visible, "停航后隐藏")
	assert_false(view._light_goal.is_empty(), "进入海上就有地貌光照目标")
	var saturation: float = _num(view._light_goal, "saturation")
	assert_almost_eq(view.stage.environment.adjustment_saturation, saturation, 1e-3)
	view.leave()


func test_sea_view_reports_presentation_ready_once_after_cover() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	assert_true(session.reset_title())
	var stage: Node3D = HD2D_SEA.instantiate()
	add_child_autofree(stage)
	var view: Hd2dSeaView = stage.get_node("View")
	view.configure(session, ArtResolver.new(), 1000.0)
	watch_signals(view)
	view.enter(session.ctx.state)
	assert_false(view.presented, "进入海上时尚未就绪")
	view._process(0.016)
	if view.cover.visible:
		assert_false(view.presented, "遮罩还盖着时不算就绪")
	await wait_for_signal(view.presentation_ready, 20.0, "等区块载好、遮罩揭开")
	assert_false(view.cover.visible, "就绪时遮罩已揭")
	assert_true(view.presented)
	for frame: int in 3:
		await wait_process_frames(1)
	assert_signal_emit_count(view, "presentation_ready", 1, "每次进入只发一次")
	view.leave()
	view.enter(session.ctx.state)
	assert_false(view.presented, "再次进入重新等就绪")
	view.leave()


func test_overlay_cover_releases_chunks_and_reloads_behind_loading_cover() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	assert_true(session.reset_title())
	var stage: Node3D = HD2D_SEA.instantiate()
	add_child_autofree(stage)
	var view: Hd2dSeaView = stage.get_node("View")
	view.configure(session, ArtResolver.new(), 1000.0)
	view.enter(session.ctx.state)
	if not view.ground.is_streaming():
		pending("没有正式区块数据，跳过释放与重载")
		view.leave()
		return
	await wait_for_signal(view.presentation_ready, 20.0, "先等区块载好")
	assert_gt(view.ground.loaded_chunks(), 0)
	var root: Viewport = get_viewport()
	var before: bool = root.disable_3d
	# 主导 10-24：连跑 20 轮都要过（曾偶发重载后遮罩不揭）。按真实时间等，不按帧数（无头下一帧不到 1 毫秒）
	for attempt: int in RELOAD_ROUNDS:
		root.disable_3d = true
		await wait_process_frames(2)
		assert_true(view.ground.terrain.suspended, "第 %d 轮：叠层盖住时释放区块" % attempt)
		assert_eq(view.ground.loaded_chunks(), 0)
		assert_true(view.cover.visible, "释放后先盖上载入遮罩")
		root.disable_3d = false
		await wait_process_frames(1)
		assert_false(view.ground.terrain.suspended, "叠层离开后恢复载入")
		assert_true(view.cover.visible, "载好之前不露出空白海面")
		var started: int = Time.get_ticks_msec()
		var frames: int = 0
		while view.cover.visible and Time.get_ticks_msec() - started < RELOAD_WAIT_MS:
			await wait_process_frames(1)
			frames += 1
		assert_false(view.cover.visible, "第 %d 轮：区块重新载好后揭开遮罩" % attempt)
		assert_gt(view.ground.loaded_chunks(), 0, "揭开是因为载好了")
		assert_gte(view.reload_ms, 0.0, "记下重新载入耗时")
		gut.p(
			(
				"NK2_SEA_RELOAD_TEST attempt=%d ms=%.0f frames=%d chunks=%d"
				% [attempt, view.reload_ms, frames, view.ground.loaded_chunks()]
			)
		)
		if view.cover.visible:
			break
	root.disable_3d = before
	view.leave()


func test_sea_high_tier_uses_fxaa_and_drops_dof_above_height_limit() -> void:
	var desc: Dictionary = sea_desc().duplicate(true)
	var post: Dictionary = desc["post"]
	assert_eq(Hd2dSceneDesc.text(post, "antialias", ""), "fxaa", "用户 10-24：海上高档用 FXAA")
	var msaa: Viewport.MSAA = get_viewport().msaa_3d
	var stage: Hd2dStage = Hd2dStage.new()
	add_child(stage)
	stage.configure(desc)
	stage.set_tier(Hd2dStage.TIER_HIGH)
	assert_eq(get_viewport().msaa_3d, Viewport.MSAA_DISABLED, "不再开多重采样")
	assert_eq(get_viewport().screen_space_aa, Viewport.SCREEN_SPACE_AA_FXAA)
	var height: float = get_viewport().get_visible_rect().size.y
	post["native_dof_max_height"] = height + 1.0
	stage.configure(desc)
	assert_true(stage.attributes.dof_blur_far_enabled, "画面高度不超过上限时保留景深（1080p）")
	post["native_dof_max_height"] = height - 1.0
	stage.configure(desc)
	assert_false(stage.attributes.dof_blur_far_enabled, "超过上限时关景深（1440p 及以上）")
	remove_child(stage)
	stage.free()
	assert_eq(get_viewport().screen_space_aa, Viewport.SCREEN_SPACE_AA_DISABLED, "离开舞台还原")
	get_viewport().msaa_3d = msaa


func test_docked_ship_berths_beside_plaque_on_water() -> void:
	var layer: Hd2dPortMarkerLayer = Hd2dPortMarkerLayer.new()
	add_child_autofree(layer)
	layer.configure(sea_desc(), 1.0, null)
	# 20×20：x ≤ 10 为陆地（0x40），其余为海；港口在海岸边的陆地格 (9, 9)。
	var tiles: PackedByteArray = PackedByteArray()
	for y: int in 20:
		for x: int in 20:
			tiles.append(0x40 if x <= 10 else 0x00)
	var map: WorldMapDef = WorldMapDef.new(20, 20, tiles)
	layer._port_cells = [Vector2i(9, 9)]
	var spot: Vector2i = layer.berth(Vector2i(9, 9), map, 1.0)
	assert_true(MoveRules.passable(map, spot), "让到可航行的海格")
	assert_eq(spot, Vector2i(11, 9), "离港口最近、船与徽标不重叠的海格")
	var clear: float = layer.plaque_half() + 0.5
	assert_true(absf(spot.x + 1.0 - 9.5) >= clear or absf(spot.y + 1.0 - 9.5) >= clear)
	assert_eq(layer.berth(Vector2i(15, 15), map, 1.6), Vector2i(15, 15), "离港远的船原地不动")
	assert_eq(layer.berth(Vector2i(9, 9), null, 1.0), Vector2i(9, 9), "没有地图时不让位")


func test_port_glow_projects_points_and_clears_by_day() -> void:
	var camera: Camera3D = Camera3D.new()
	add_child_autofree(camera)
	camera.position = Vector3(0, 20, 10)
	camera.look_at(Vector3.ZERO)
	camera.make_current()
	var glow: Hd2dSeaPortGlow = Hd2dSeaPortGlow.new()
	add_child_autofree(glow)
	glow.configure({"color": "#ffa040", "strength": 0.9, "radius": 1.6})
	var points: Array[Vector3] = [Vector3.ZERO, Vector3(0, 0, 200)]
	glow.update_glow(camera, points)
	assert_eq(glow.glow_count(), 1, "镜头背后或离屏的港口不画")
	glow.update_glow(camera, [])
	assert_eq(glow.glow_count(), 0, "白天清空")
	var gradient: Gradient = glow._texture.gradient
	assert_almost_eq(gradient.sample(0.0).a, 1.0, 1e-4, "中心实心：整块徽标被照亮，不是空心光环")
	assert_almost_eq(gradient.sample(1.0).a, 0.0, 1e-4, "外缘渐隐到零")


func test_all_regions_keep_dawn_dusk_moonlight_and_weather() -> void:
	var light: Hd2dSeaBiomeLight = biome()
	for clock: Hd2dSeaDaylight in [
		_cycle(0), _cycle(18), _cycle(54), _cycle(36, &"storm"), _cycle(36, &"fog")
	]:
		var preset: Hd2dLightPreset = clock.preset()
		for key: String in light.keys:
			var goal: Dictionary = light.target(preset, only(light, key), clock.weather, clock)
			assert_eq(col(goal, "sun_color"), preset.sun_color, key)
			assert_eq(col(goal, "ambient_color"), preset.ambient_color, key)
			assert_almost_eq(_num(goal, "sun_energy"), preset.sun_energy, 0.0001, key)
			if clock.weather != &"":
				assert_almost_eq(_num(goal, "glare"), 0.0, 0.0001, key)


func test_mid_dawn_reflections_do_not_switch_with_palette_key() -> void:
	var light: Hd2dSeaBiomeLight = biome()
	var clock: Hd2dSeaDaylight = _cycle(9)
	var weights: PackedFloat32Array = only(light, "east_asia")
	var last: Dictionary = {}
	for tick: float in [8.99, 9.01]:
		clock.clock = tick
		var goal: Dictionary = light.target(clock.preset(), weights, &"clear", clock)
		assert_gt(_num(goal, "glare"), 0.0)
		if not last.is_empty():
			for field: String in ["glare", "saturation", "spark_gain"]:
				assert_almost_eq(_num(last, field), _num(goal, field), 0.001, field)
		last = goal
