# 需求：REQ-M05-NAV   验收：ACC-M05-NAV
# 中文20F16/20F28：接受入港先把港口位置标志 OR 50h（已知、来访），拒绝入港不改。
extends GutTest


func voyage_context(answers: Array[Dictionary]) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var raw: PackedByteArray = []
	raw.resize(10000)
	raw[40 * 100 + 42] = 0x74
	data._world_map = WorldMapDef.new(100, 100, raw)
	data.rows_for_test(&"ports")[1]["world_x"] = 42
	data.rows_for_test(&"ports")[1]["world_y"] = 40
	state.port_locations[1].known = true
	state.port_locations[1].visited = false
	state.player_fleet().world_x = 40
	state.player_fleet().world_y = 40
	state.world.current_port_id = -1
	state.party.person_ids.fill(-1)
	var events: EventBus = EventBus.new()
	return FlowContext.new(
		state,
		data,
		ScriptedInteraction.new(answers, fail_test),
		events,
		Services.for_state(state, data, events)
	)


func test_accepted_arrival_marks_port_visited() -> void:
	var ctx: FlowContext = voyage_context([{"expect": "confirm:ui:voyage.enter_port", "choose": 1}])
	assert_eq(await ctx.services.voyage.port_call(ctx), 1)
	assert_true(ctx.state.port_locations[1].known)
	assert_true(ctx.state.port_locations[1].visited, "20F28 OR 50h 置来访位")


func test_declined_arrival_keeps_port_unvisited() -> void:
	var ctx: FlowContext = voyage_context([{"expect": "confirm:ui:voyage.enter_port", "choose": 0}])
	assert_eq(await ctx.services.voyage.port_call(ctx), -1)
	assert_false(ctx.state.port_locations[1].visited)
