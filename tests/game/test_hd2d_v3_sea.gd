# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：docs/architecture/hd2d.md §11.4 V3（骨架：五层占位与接口）
extends GutTest

const HD2D_SEA: PackedScene = preload("res://game/scenes/hd2d/sea.tscn")


func session_fixture() -> GameSession:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	assert_true(session.reset_title())
	return session


func sea_view(session: GameSession) -> Hd2dSeaView:
	var player: Fleet = session.ctx.state.player_fleet()
	player.world_x = 14
	player.world_y = 12
	var world: WorldService = session.ctx.services.world
	world.sea_origin = Vector2i(3, 2)
	var stage: Node3D = HD2D_SEA.instantiate()
	add_child_autofree(stage)
	var view: Hd2dSeaView = stage.get_node("View")
	view.configure(session, null, 1000.0)
	view.enter(session.ctx.state)
	return view


## 一支其他舰队放在旗舰旁的视窗内（list_visible_fleets 只返回航行中、瞭望半径与视窗内的，同 test_m4b_queries）。
func near_fleet(session: GameSession, heading: int) -> Fleet:
	var state: GameState = session.ctx.state
	var player: Fleet = state.player_fleet()
	var npc: Fleet = Fleet.new()
	npc.uid = 999
	npc.slot = 1
	npc.status_condition_0 = true
	npc.world_x = player.world_x + 1
	npc.world_y = player.world_y + 1
	# 格内分数 30 时船落在整格船位（RC-098：海上按“整格 + 分数”连续摆放）
	npc.fraction_x = 30
	npc.fraction_y = 30
	npc.heading = heading
	state.fleets.append(npc)
	var world: WorldService = session.ctx.services.world
	world.lookout_radius = 2
	return npc


func test_bearing_follows_heading_formula() -> void:
	var expected: Array[int] = [6, 3, 0, 21, 18, 15, 12, 9]
	for heading: int in 8:
		assert_eq(Hd2dSeaFleetLayer.bearing(heading), expected[heading], "航向 %d" % heading)


func test_fleet_layer_draws_exactly_visible_fleets_and_hides_in_storm_and_fog() -> void:
	var session: GameSession = session_fixture()
	var world: WorldService = session.ctx.services.world
	session.ctx.state.player_fleet().world_x = 14
	session.ctx.state.player_fleet().world_y = 12
	var other: Fleet = near_fleet(session, 3)
	var view: Hd2dSeaView = sea_view(session)
	var uids: Array[int] = []
	for fleet: Fleet in world.list_visible_fleets():
		uids.append(fleet.uid)
	assert_eq(view.fleets.drawn, uids, "舰队层与 list_visible_fleets() 一致")
	assert_true(uids.has(other.uid), "旗舰旁的舰队可见")
	if uids.has(other.uid):
		var sprite: Node3D = view.fleets.get_node("Fleet_%d" % other.uid)
		var drawn_bearing: int = sprite.get_meta(&"bearing")
		assert_eq(drawn_bearing, 21, "航向 3 → 方位 21")
		assert_eq(sprite.position, view.ship_point(Vector2i(other.world_x, other.world_y)))
	var player_bearing: int = view.player.get_meta(&"bearing")
	assert_eq(player_bearing, Hd2dSeaFleetLayer.bearing(view._heading))
	var voyage: VoyageControl = session.ctx.state.voyage
	for anomaly: int in [1, 3]:
		voyage.anomaly = anomaly
		view.refresh()
		assert_eq(world.list_visible_fleets().size(), 0)
		assert_eq(view.visible_fleet_count(), 0, "暴风、雾时舰队层为空（anomaly %d）" % anomaly)
	voyage.anomaly = 2
	view.refresh()
	assert_eq(view.visible_fleet_count(), world.list_visible_fleets().size(), "无风时照常画")
	view.leave()


func test_weather_maps_anomaly_to_surface_fog_and_optional_shake() -> void:
	var session: GameSession = session_fixture()
	var view: Hd2dSeaView = sea_view(session)
	var world: WorldService = session.ctx.services.world
	var voyage: VoyageControl = session.ctx.state.voyage
	var kinds: Array[StringName] = [&"clear", &"storm", &"calm", &"fog"]
	for anomaly: int in 4:
		voyage.anomaly = anomaly
		view.refresh()
		assert_eq(world.sea_weather(), kinds[anomaly])
		assert_eq(view.weather_fx.kind, kinds[anomaly], "天气层 %s" % kinds[anomaly])
	assert_true(view.stage.environment.fog_enabled, "雾天打开距离雾")
	# RC-161：雾天改为深度雾，从旗舰所在深度起雾、浓度封顶（sea.json weather.fog_depth），不再整屏发白
	var distance: float = view.stage.rig.distance
	assert_eq(view.stage.environment.fog_mode, Environment.FOG_MODE_DEPTH)
	assert_almost_eq(view.stage.environment.fog_depth_begin, distance, 0.001, "旗舰以内不起雾")
	assert_almost_eq(view.stage.environment.fog_density, 0.45, 0.00001, "雾的浓度上限")
	voyage.anomaly = 1
	view.refresh()
	assert_eq(view.stage.environment.fog_mode, Environment.FOG_MODE_EXPONENTIAL, "暴风仍是指数雾")
	# 2026-11-07：天气预设按 WEATHER_SECONDS 渐入，渐入完才是暴风光照
	view._update_daylight(Hd2dSeaDaylight.WEATHER_SECONDS)
	assert_eq(view.stage.light.key, Hd2dLightPreset.STORM)
	view.weather_fx._process(0.4)
	assert_eq(view.weather_fx.camera_shake(), Vector3.ZERO, "暴风镜头摇晃默认关闭")
	view.weather_fx.set_shake_enabled(true)
	view._process(0.0)
	assert_ne(view.stage.rig.shake_offset, Vector3.ZERO, "偏好打开后暴风时摇晃")
	view.weather_fx.set_shake_enabled(false)
	assert_eq(view.weather_fx.camera_shake(), Vector3.ZERO)
	view._process(0.0)
	assert_eq(view.stage.rig.shake_offset, Vector3.ZERO)
	voyage.anomaly = 0
	view.refresh()
	var clear: float = 0.04 / distance * view._fog_factor
	assert_almost_eq(view.stage.environment.fog_density, clear, 0.00001, "晴天按地貌的薄雾")
	view.leave()


## 测试环境没有区块数据：地面退回占位地形（灰盒与平面海），接口与正式地形相同。
func test_placeholder_ground_streams_chunks_around_flagship_by_tier() -> void:
	var session: GameSession = session_fixture()
	var view: Hd2dSeaView = sea_view(session)
	assert_false(view.ground.is_streaming(), "没有区块数据时用占位")
	var terrain: Hd2dSeaPlaceholderTerrain = view.ground.placeholder
	var center: Vector2i = terrain.chunk_of(Vector2i(14, 12))
	assert_true(terrain.is_loaded(center), "旗舰所在区块已加载")
	assert_true(view.ground.is_ready_at(Vector2i(14, 12)), "可以揭幕")
	assert_eq(view.ground.ship_pose(Vector2(15, 13), Vector2.UP), Vector3.ZERO, "占位海面无浪")
	assert_eq(view.ground.loaded_chunks(), 25, "高档半径 2：5×5 区块")
	view.set_tier(Hd2dStage.TIER_LOW)
	assert_eq(view.stage.tier, Hd2dStage.TIER_LOW)
	assert_eq(terrain.loaded_chunks(), 9, "低档半径 1：3×3 区块")
	var player: Fleet = session.ctx.state.player_fleet()
	player.world_x = 14 + terrain.chunk_cells * 4
	watch_signals(terrain)
	view.refresh()
	assert_signal_emitted(terrain, "chunk_ready", "新区块拼好后发信号")
	assert_false(terrain.is_loaded(center), "离开后卸载旧区块")
	assert_true(terrain.is_loaded(terrain.chunk_of(Vector2i(player.world_x, 12))))
	assert_eq(terrain.loaded_chunks(), 9, "加载数受档位半径限制")
	view.leave()


func test_port_markers_follow_port_table() -> void:
	var session: GameSession = session_fixture()
	var view: Hd2dSeaView = sea_view(session)
	var expected: int = 0
	for row: Dictionary in session.ctx.data.table(&"ports"):
		var port: PortDef = PortDef.new(row)
		if port.world_x >= 0 and port.world_y >= 0:
			expected += 1
			var marker: Node3D = view.ports.get_node("Port_%d" % port.id)
			assert_eq(marker.position.x, view.ship_point(Vector2i(port.world_x, port.world_y)).x)
	assert_eq(view.ports.get_child_count(), expected, "每港一个标记")
	var listed: Dictionary = Hd2dSceneDesc.section(
		Hd2dSceneDesc.new().read("port_sizes.json"), "ports"
	)
	assert_eq(listed.size(), expected, "档位表覆盖每个港口")
	for key: Variant in listed:
		var size: String = listed[key]
		assert_true(view.ports.size_meters.has(size), "档位 %s 有边长" % size)
		assert_eq(view.ports.size_of(str(key)), size)
	assert_eq(view.ports.size_of("original:port:missing"), "medium", "表里没有的港按默认档位")
	view.leave()


func test_sea_scene_description_is_valid() -> void:
	var desc: Dictionary = Hd2dSceneDesc.new().scene(&"sea")
	assert_eq(Hd2dDescSchema.check_scene(&"sea", desc), [] as Array[String])
	var broken: Dictionary = desc.duplicate(true)
	broken["terrain"]["radius_chunks"] = [1, 2]
	broken["ports"]["default_size"] = "huge"
	var problems: Array[String] = Hd2dDescSchema.check_scene(&"sea", broken)
	assert_has(problems, "terrain.radius_chunks: needs 3 tiers")
	assert_eq(problems.size(), 2, str(problems))


func test_sea_view_releases_resources_when_freed() -> void:
	var view: Hd2dSeaView = sea_view(session_fixture())
	var environment: WeakRef = weakref(view.stage.environment)
	var ground: WeakRef = weakref(view.ground)
	var stage: Node = view.get_parent()
	stage.get_parent().remove_child(stage)
	stage.free()
	view = null
	await get_tree().process_frame
	assert_true(ground.get_ref() == null, "地面节点已释放")
	assert_true(environment.get_ref() == null, "舞台环境资源已释放")
