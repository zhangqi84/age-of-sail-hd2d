# 需求：REQ-M05-NAV / REQ-M08-EXPLORE   验收：ACC-M05-NAV / ACC-M08-EXPLORE（航行开销 #1918）
extends GutTest


class SurveyMap:
	extends WorldMapDef
	var tiles_read := 0
	var buffers_read := 0

	func tile(position: Vector2i) -> int:
		tiles_read += 1
		return super.tile(position)

	func bytes() -> PackedByteArray:
		buffers_read += 1
		return super.bytes()


class SurveyData:
	extends GameData
	var definitions := 0

	func port(identifier: int) -> PortDef:
		definitions += 1
		return super.port(identifier)

	func discovery(identifier: int) -> DiscoveryDef:
		definitions += 1
		return super.discovery(identifier)


func test_auto_local_reads_window_once_and_keeps_waypoint() -> void:
	var grid := PackedByteArray()
	grid.resize(72 * 72)
	for y: int in range(7, 14):
		grid[y * 72 + 10] = 0x34
	var map := SurveyMap.new(72, 72, grid)
	var fleet := Fleet.new()
	fleet.world_x = 6
	fleet.world_y = 10
	var area := Rect2i(0, 0, 72, 72)
	var dest := Vector2i(15, 10)
	var plain := WorldMapDef.new(72, 72, grid)
	for turn: bool in [true, false]:
		map.tiles_read = 0
		map.buffers_read = 0
		assert_true(AutoPilotRules.local(fleet, map, area, dest, turn))
		var expected := NpcLocalRoute.waypoint(plain, area, Vector2i(6, 10), dest, turn)
		assert_eq(Vector2i(fleet.waypoint_x, fleet.waypoint_y), expected)
		assert_lte(map.tiles_read + map.buffers_read * 72 * 72, 72 * 72, "一次航点只读取一次近窗")


func test_lookout_does_not_build_far_definitions() -> void:
	var base := GameData.load_from(SyntheticData.write_package())
	var data := SurveyData.new()
	data._tables = base._tables
	var state := GameState.from_dict(base.initial_state())
	state.world.current_port_id = -1
	state.player_fleet().world_x = 50
	state.player_fleet().world_y = 50
	for table: StringName in [&"ports", &"discoveries"]:
		for row: Dictionary in data.rows_for_test(table):
			row["world_x"] = 53
			row["world_y"] = 50
	for location: PortLocation in state.port_locations:
		location.known = false
		location.lookout_excluded = false
	for site: DiscoveryState in state.discoveries:
		site.excluded = false
		site.rumor = false
	var events := EventBus.new()
	var ctx := FlowContext.new(
		state,
		data,
		ScriptedInteraction.new([], fail_test),
		events,
		Services.for_state(state, base, events)
	)
	state.rng.main.set_trace(true)
	var world: WorldService = ctx.services.world
	var result := await LookoutFlow.run(ctx, world, Rect2i(40, 40, 24, 24), 2)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(data.definitions, 0, "视距外不逐条建定义")
	assert_eq(state.rng.main.trace().size(), 0)


func test_world_ids_in_falls_back_when_trailing_row_is_malformed() -> void:
	var data := GameData.load_from(SyntheticData.write_package())
	var rows: Array = data.rows_for_test(&"ports")
	var valid_id: int = rows[0]["id"]
	rows[0]["world_x"] = 50
	rows[0]["world_y"] = 50
	rows.append({"id": 9999, "world_x": "bad"})
	rows.append({"id": "oops", "world_x": 50, "world_y": 50})
	var found := data.world_ids_in(&"ports", Rect2i(48, 48, 5, 5))
	assert_true(found.has(valid_id), "异常坐标与非数值编号不得清空合法候选或报错")
	assert_false(found.is_empty())
	assert_true(data.pool(&"ports", &"original").has(valid_id), "非数值编号不得破坏原版分池")


func test_lookout_keeps_main_rng_stream_when_malformed_id_present() -> void:
	var run_once := func(inject_bad_id: bool) -> Dictionary:
		var data := GameData.load_from(SyntheticData.write_package())
		var state := GameState.from_dict(data.initial_state())
		state.world.current_port_id = -1
		state.player_fleet().world_x = 50
		state.player_fleet().world_y = 50
		for person: Person in state.persons:
			person.intuition = 0
		var rows: Array = data.rows_for_test(&"ports")
		for row: Dictionary in rows:
			row["world_x"] = 200
			row["world_y"] = 200
		rows[0]["world_x"] = 53
		rows[0]["world_y"] = 50
		if inject_bad_id:
			rows.append({"id": "oops", "world_x": 200, "world_y": 200})
		for location: PortLocation in state.port_locations:
			location.known = false
			location.lookout_excluded = false
		for site: DiscoveryState in state.discoveries:
			site.excluded = true
		var events := EventBus.new()
		var ctx := FlowContext.new(
			state,
			data,
			ScriptedInteraction.new([], fail_test),
			events,
			Services.for_state(state, data, events)
		)
		state.rng.main.set_trace(true)
		state.rng.ext.set_trace(true)
		var world: WorldService = ctx.services.world
		await LookoutFlow.run(ctx, world, Rect2i(40, 40, 24, 24), 4)
		return {
			"main_count": state.rng.main.trace().size(),
			"main_seed": state.rng.main.seed_state,
			"ext_count": state.rng.ext.trace().size(),
			"ext_seed": state.rng.ext.seed_state,
		}

	var clean: Dictionary = await run_once.call(false)
	var dirty: Dictionary = await run_once.call(true)
	var clean_count: int = clean["main_count"]
	assert_gt(clean_count, 0, "对照应消耗主随机流")
	assert_eq(dirty, clean, "注入非数值编号后原版港应保持完全相同的主/扩展随机流推进")
