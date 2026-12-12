# 验收：ACC-M09-VM（#250 D1已核分支；未核调度上下文仍保留诊断）
extends GutTest


func context() -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	var ctx: FlowContext = FlowContext.new(
		state,
		data,
		ScriptedInteraction.new([], fail_test),
		events,
		Services.for_state(state, data, events)
	)
	var fleet: Fleet = Fleet.from_dict(state.fleets[0].to_dict())
	fleet.uid = state.alloc_uid()
	fleet.slot = 10
	fleet.ships.clear()
	fleet.status_condition_6 = true
	state.fleets.append(fleet)
	return ctx


func run_order(ctx: FlowContext, slot: int = 10) -> FlowResult:
	StoryVars.new(ctx.state.story, "public").write("v3", slot)
	return await EventRunner.new().run(
		ctx,
		{
			"nodes":
			{
				"a":
				{
					"op": "native",
					"command": "d1",
					"args": {"entity": {"kind": "variable", "name": "v3"}},
					"successors": []
				}
			}
		},
		{"id": "d1", "scope": "public", "start": "a"}
	)


func test_pursuit_retargets_existing_fleet_without_creating_ships_or_random() -> void:
	var ctx: FlowContext = context()
	var fleet: Fleet = ctx.state.fleets[1]
	var target: Fleet = ctx.state.fleets[0]
	target.status_condition_0 = true
	target.world_x = 123
	target.world_y = 45
	fleet.objective = 7
	fleet.objective_argument = 0
	fleet.reset_step = true
	fleet.route_filled.fill(true)
	fleet.exact_target = true
	fleet.status_condition_5 = true
	var ships_before: Array[Dictionary] = []
	for ship: Ship in ctx.state.ships:
		ships_before.append(ship.to_dict())
	var uid_before: int = ctx.state.meta.next_uid
	var seeds: Array[int] = [
		ctx.rng.main.seed_state, ctx.rng.story.seed_state, ctx.rng.ext.seed_state
	]
	var result: FlowResult = await run_order(ctx, 0x10a)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(Vector2i(fleet.target_x, fleet.target_y), Vector2i(123, 45))
	assert_eq(fleet.objective, 7)
	assert_eq(fleet.objective_argument, target.admiral_id)
	assert_true(fleet.rebuild_route)
	assert_false(fleet.reset_step, "0Ch写4000h，不能沿用额外置0200h的普通任务helper")
	assert_false(fleet.exact_target)
	assert_false(fleet.route_filled.has(true))
	assert_false(fleet.status_condition_5)
	assert_true(fleet.ships.is_empty(), "D1不造船")
	assert_eq(ctx.state.meta.next_uid, uid_before)
	assert_eq(ctx.state.ships[0].to_dict(), ships_before[0])
	assert_eq([ctx.rng.main.seed_state, ctx.rng.story.seed_state, ctx.rng.ext.seed_state], seeds)


func test_inactive_target_returns_home_with_mode_zero() -> void:
	var ctx: FlowContext = context()
	var fleet: Fleet = ctx.state.fleets[1]
	fleet.objective = 7
	fleet.objective_argument = 0
	fleet.home_port_id = 0
	fleet.world_x = 99
	fleet.world_y = 88
	ctx.state.fleets[0].status_condition_0 = false
	var result: FlowResult = await run_order(ctx)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(fleet.objective, 0)
	assert_eq(fleet.objective_argument, 0)
	assert_eq(Vector2i(fleet.world_x, fleet.world_y), Vector2i(99, 88), "mode0只预写目标坐标，不能瞬移当前位置")
	assert_eq(
		Vector2i(fleet.target_x, fleet.target_y),
		Vector2i(ctx.data.port(0).world_x, ctx.data.port(0).world_y)
	)


func test_inactive_target_home_coordinates_survive_failed_nearby_search() -> void:
	var ctx: FlowContext = context()
	var tiles: PackedByteArray = []
	tiles.resize(2160 * 1080)
	tiles.fill(255)
	ctx.data._world_map = WorldMapDef.new(2160, 1080, tiles)
	ctx.state.player_fleet().world_x = 30
	ctx.state.player_fleet().world_y = 30
	ctx.state.player_fleet().status_condition_0 = false
	var fleet: Fleet = ctx.state.fleets[1]
	fleet.world_x = 30
	fleet.world_y = 30
	fleet.target_x = 88
	fleet.target_y = 99
	fleet.objective = 7
	fleet.objective_argument = 0
	fleet.home_port_id = 0
	fleet.status_condition_4 = true
	fleet.exact_target = true
	var result: FlowResult = await run_order(ctx)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(Vector2i(fleet.world_x, fleet.world_y), Vector2i(30, 30))
	assert_eq(
		Vector2i(fleet.target_x, fleet.target_y),
		Vector2i(ctx.data.port(0).world_x, ctx.data.port(0).world_y)
	)
	assert_eq(fleet.objective, 0)
	assert_eq(fleet.port_wait_days, 5)
	assert_true(fleet.exact_target)
	assert_true(fleet.status_condition_4)


func test_port_modes_preserve_mode_and_current_position() -> void:
	for mode: int in [0, 1, 2, 3, 9]:
		var ctx: FlowContext = context()
		var fleet: Fleet = ctx.state.fleets[1]
		fleet.world_x = 99
		fleet.world_y = 88
		fleet.objective = mode
		fleet.objective_argument = 0
		var result: FlowResult = await run_order(ctx)
		assert_eq(result.kind, FlowResult.Kind.OK)
		assert_eq(fleet.objective, mode)
		assert_eq(Vector2i(fleet.world_x, fleet.world_y), Vector2i(99, 88))
		assert_eq(
			Vector2i(fleet.target_x, fleet.target_y),
			Vector2i(ctx.data.port(0).world_x, ctx.data.port(0).world_y)
		)


func test_rank_zero_patrol_does_nothing() -> void:
	for scripted: bool in [false, true]:
		var ctx: FlowContext = context()
		var fleet: Fleet = ctx.state.fleets[1]
		fleet.objective = 4
		fleet.status_condition_6 = scripted
		ctx.state.hero_fame[0].rank = 0
		var before: Dictionary = fleet.to_dict()
		var result: FlowResult = await run_order(ctx)
		assert_eq(result.kind, FlowResult.Kind.OK, "38CF2→38D07先返回，未到38C00的40h门")
		assert_eq(fleet.to_dict(), before)


func test_unknown_dispatch_context_cancels_without_partial_fleet_write() -> void:
	var ctx: FlowContext = context()
	var fleet: Fleet = ctx.state.fleets[1]
	fleet.status_condition_6 = false
	fleet.objective = 7
	var before: Dictionary = fleet.to_dict()
	var result: FlowResult = await run_order(ctx)
	assert_eq(result.kind, FlowResult.Kind.CANCELLED)
	assert_eq(fleet.to_dict(), before)


func test_near_port_offsets_take_first_passable_and_keep_fallback_route() -> void:
	for all_land: bool in [false, true]:
		var ctx: FlowContext = context()
		var tiles: PackedByteArray = []
		tiles.resize(2160 * 1080)
		tiles.fill(0xff if all_land else 0)
		if not all_land:
			tiles[28 * 2160 + 30] = 0xff  # 首候选(0,-2)不可通行，下一项(0,2)可用。
		ctx.data._world_map = WorldMapDef.new(2160, 1080, tiles)
		ctx.state.player_fleet().world_x = 30
		ctx.state.player_fleet().world_y = 30
		var fleet: Fleet = ctx.state.fleets[1]
		fleet.world_x = 30
		fleet.world_y = 30
		fleet.status_condition_4 = true
		fleet.objective = 9
		fleet.objective_argument = 0
		fleet.exact_target = true
		var result: FlowResult = await run_order(ctx)
		assert_eq(result.kind, FlowResult.Kind.OK)
		if all_land:
			assert_eq(fleet.objective, 0)
			assert_eq(fleet.port_wait_days, 5)
			assert_true(fleet.exact_target)
			assert_true(fleet.status_condition_4)
			assert_eq(Vector2i(fleet.world_x, fleet.world_y), Vector2i(30, 30))
		else:
			assert_eq(Vector2i(fleet.world_x, fleet.world_y), Vector2i(30, 32))
			assert_false(fleet.status_condition_4)
