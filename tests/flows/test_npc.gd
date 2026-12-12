# 需求：REQ-M08-NPC   验收：ACC-M08-NPC
extends GutTest


## ACC-M08-NPC-C16
func test_near_mode_four_checks_player_coordinates_without_eligibility_gate() -> void:
	# #75：EN1FE1B仅比玩家坐标；模式5/6/7及far保持自己的目标资格门。
	for active: bool in [false, true]:
		for in_port: bool in [false, true]:
			for scripted: bool in [false, true]:
				var ctx: FlowContext = context()
				var fleet: Fleet = npc(ctx)
				var player: Fleet = ctx.state.player_fleet()
				fleet.objective = 4
				fleet.objective_argument = 123
				fleet.world_x = player.world_x
				fleet.world_y = player.world_y
				player.status_condition_0 = active
				player.status_condition_4 = in_port
				player.status_condition_6 = scripted
				assert_eq(NpcRules.encounter_target(ctx.state, fleet, false, ctx.data), player)
				assert_eq(fleet.objective, 5)
				assert_eq(fleet.objective_argument, 123)
				fleet.objective = 4
				fleet.world_x += 1
				assert_null(NpcRules.encounter_target(ctx.state, fleet, false, ctx.data))
				assert_eq(fleet.objective, 4)


func context() -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var tiles: PackedByteArray = []
	tiles.resize(2160 * 1080)
	data._world_map = WorldMapDef.new(2160, 1080, tiles)
	var state: GameState = GameState.from_dict(data.initial_state())
	state.world.current_port_id = -1
	state.player_fleet().world_x = 30
	state.player_fleet().world_y = 30
	for fleet: Fleet in state.fleets:
		fleet.status_condition_0 = fleet == state.player_fleet()
	state.rng.main.set_trace(true)
	state.rng.ext.set_trace(true)
	var events: EventBus = EventBus.new()
	# K10隔离测试显式关闭K12；Services默认已在#72接入真实战斗。
	var services: Services = Services.for_state(state, data, events)
	services.combat = null
	return FlowContext.new(state, data, ScriptedInteraction.new([], fail_test), events, services)


func npc(ctx: FlowContext, slot: int = 1) -> Fleet:
	var fleet: Fleet = Fleet.from_dict(ctx.state.player_fleet().to_dict())
	fleet.uid = 80000 + slot
	fleet.slot = slot
	fleet.admiral_id = 1
	fleet.status_condition_0 = true
	fleet.status_condition_4 = false
	fleet.status_condition_5 = false
	fleet.status_condition_6 = false
	fleet.objective = 9
	fleet.target_x = 40
	fleet.target_y = 40
	fleet.route_filled = [false, false, false, false]
	fleet.route_nodes = [0, 0, 0, 0]
	SyntheticData.npc_ships(ctx.state, fleet)
	ctx.state.fleets.append(fleet)
	return fleet


## ACC-M08-NPC-C16
func test_null_combat_near_encounter_keeps_detection_writes_and_skips_move() -> void:
	var ctx: FlowContext = context()
	var fleet: Fleet = npc(ctx)
	fleet.objective = 4
	ctx.state.calendar.tick = 18
	ctx.state.hero_fame[0].rank = 1
	var before: Dictionary = ctx.state.to_dict()
	var world: WorldService = ctx.services.world
	var result: FlowResult = await world.run_sea_step(ctx)
	assert_eq(result.kind, FlowResult.Kind.OK)
	before["fleets"][-1]["objective"] = 5
	assert_eq(ctx.state.to_dict(), before)
	assert_eq(ctx.rng.main.trace().size(), 0)
	assert_eq(ctx.rng.ext.trace().size(), 0)


## ACC-M08-NPC-C06
func test_docked_wait_updates_only_tick_zero_even_outside_window_and_mode_nine_never_decrements(
) -> void:
	var ctx: FlowContext = context()
	var fleet: Fleet = npc(ctx)
	fleet.world_x = 300
	fleet.status_condition_4 = true
	fleet.objective = 0
	fleet.port_wait_days = 5
	var world: WorldService = ctx.services.world
	ctx.state.calendar.tick = 1
	await world.run_sea_step(ctx)
	assert_eq(fleet.port_wait_days, 5)
	ctx.state.calendar.tick = 0
	await world.run_sea_step(ctx)
	assert_eq(fleet.port_wait_days, 4)
	fleet.objective = 9
	await world.run_sea_step(ctx)
	assert_eq(fleet.port_wait_days, 4)
	assert_eq(ctx.rng.main.trace().size(), 0)


## ACC-M08-NPC-C06
func test_daily_near_at_sea_skips_but_in_city_runs_wait() -> void:
	var ctx: FlowContext = context()
	var fleet: Fleet = npc(ctx)
	fleet.status_condition_4 = true
	fleet.objective = 0
	fleet.port_wait_days = 5
	var world: WorldService = ctx.services.world
	await NpcFlow.daily(ctx, world, fleet)
	assert_eq(fleet.port_wait_days, 5)
	ctx.state.world.current_port_id = 0
	await NpcFlow.daily(ctx, world, fleet)
	assert_eq(fleet.port_wait_days, 4)


## ACC-M08-NPC-C05
func test_arrival_snaps_to_port_then_consumes_r8_and_immediately_counts_wait() -> void:
	for mode: int in [0, 1, 2, 3, 9]:
		var ctx: FlowContext = context()
		var fleet: Fleet = npc(ctx)
		fleet.objective = mode
		fleet.objective_argument = 0
		var world: WorldService = ctx.services.world
		NpcPortFlow.arrival(world, fleet, ctx.rng.main)
		assert_eq(fleet.world_x, ctx.data.port(0).world_x)
		assert_eq(fleet.world_y, ctx.data.port(0).world_y)
		assert_eq(fleet.port_wait_days, 7 if mode in [0, 1, 2] else 8)
		assert_eq(fleet.status_condition_4, mode != 3)
		assert_true(fleet.status_condition_5)
		assert_eq(ctx.rng.main.trace().size(), 1)
		assert_eq(ctx.rng.main.trace()[0].bound, 8)


## ACC-M08-NPC-C10
func test_wd2_missing_writers_has_no_fake_random_and_empty_business_tail_returns_home() -> void:
	var ctx: FlowContext = context()
	var fleet: Fleet = npc(ctx)
	fleet.objective = 0
	fleet.status_condition_4 = true
	fleet.port_wait_days = 1
	var world: WorldService = ctx.services.world
	world.bind_domain_writers(null, null)  # #83已实现；缺服务边界须显式配置。
	NpcPortFlow.process(world, fleet, ctx.rng.main)
	assert_eq(fleet.port_wait_days, 0)
	assert_true(fleet.status_condition_4)
	assert_eq(ctx.rng.main.trace().size(), 0)
	fleet.objective = 1
	fleet.money_hundreds = 1
	fleet.home_port_id = 0
	NpcPortFlow.process(world, fleet, ctx.rng.main)
	assert_eq(fleet.objective, 0)
	assert_false(fleet.status_condition_4)
	assert_true(fleet.rebuild_route)
	assert_eq(ctx.rng.main.trace().size(), 0)


## ACC-M08-NPC-C04
func test_class_guard_counts_inactive_and_slot_zero_belongs_to_five_six_group() -> void:
	var ctx: FlowContext = context()
	ctx.state.fleets = [ctx.state.player_fleet()]
	var zero: Fleet = ctx.state.player_fleet()
	zero.slot = 0
	zero.status_condition_6 = false
	var five: Fleet = npc(ctx, 5)
	five.status_condition_0 = false
	assert_false(NpcMissionRules.class_allowed(ctx.state, zero))
	five.status_condition_4 = true
	assert_true(NpcMissionRules.class_allowed(ctx.state, zero))


## ACC-M08-NPC-C11
func test_pursuit_inside_does_not_roll_outside_rolls_and_target_wait_returns_home_without_roll(
) -> void:
	var ctx: FlowContext = context()
	var fleet: Fleet = npc(ctx, 5)
	fleet.objective = 5
	fleet.objective_argument = ctx.state.player.hero_id
	fleet.home_port_id = 0
	var hero: Person = ctx.state.person(ctx.state.player.hero_id)
	hero.fleet_interaction_eligible = true
	hero.fleet_link = Person.FleetLink.FLEET
	hero.fleet_uid = ctx.state.player_fleet().uid
	var area: Rect2i = NpcRules.window(Vector2i(30, 30))
	NpcReactionRules.pursuit(ctx.state, ctx.data, fleet, area, ctx.rng.main)
	assert_true(fleet.exact_target)
	assert_eq(ctx.rng.main.trace().size(), 0)
	fleet.world_x = 300
	NpcReactionRules.pursuit(ctx.state, ctx.data, fleet, area, ctx.rng.main)
	assert_eq(ctx.rng.main.trace().size(), 1)
	assert_eq(ctx.rng.main.trace()[0].bound, 4)
	ctx.state.player_fleet().port_wait_days = 3
	NpcReactionRules.give_up(ctx.state, ctx.data, fleet, ctx.state.person(1), ctx.rng.main)
	assert_eq(fleet.objective, 0)
	assert_eq(ctx.rng.main.trace().size(), 1)


## ACC-M08-NPC-C16
## ACC-M08-NPC-C17
func test_far_encounter_skips_move_and_all_battle_random() -> void:
	var ctx: FlowContext = context()
	var fleet: Fleet = npc(ctx, 1)
	fleet.world_x = 300
	fleet.objective = 4
	fleet.strength = 100
	var target: Fleet = npc(ctx, 2)
	target.world_x = 300
	target.strength = 1
	var before: Dictionary = fleet.to_dict()
	before["objective"] = 5
	var world: WorldService = ctx.services.world
	await NpcFlow.daily(ctx, world, fleet)
	assert_eq(fleet.to_dict(), before)
	assert_eq(ctx.rng.main.trace().size(), 0)


## ACC-M08-NPC-C26
func test_y_major_heading_keeps_original_x_seed_in_all_quadrants() -> void:
	var fleet: Fleet = Fleet.new()
	fleet.world_x = 100
	fleet.world_y = 100
	for direction: Vector2i in [Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
		fleet.reset_step = true
		var target: Vector2i = Vector2i(100, 100) + direction * Vector2i(1, 10)
		assert_eq(NpcRules.heading(fleet, target), MoveRules.VECTORS.find(direction))
		assert_eq(fleet.step_error, -9)
		assert_false(fleet.reset_step)


## ACC-M08-EXPLORE-C34
func test_chart_reveal_waits_for_clamped_simulation_window_change() -> void:
	var ctx: FlowContext = context()
	ctx.state.world.charted_cells.fill(false)
	ctx.state.world.total_charted = 0
	ctx.state.world.unreported_charted = 0
	ctx.state.player_fleet().world_x = 23
	var world: WorldService = ctx.services.world
	world.initialize_sea_view()
	var before: Dictionary = ctx.state.world.to_dict()
	ctx.state.player_fleet().world_x = 24
	world.update_sea_view()
	var before_charted_cells: Array = before.charted_cells
	assert_eq(ctx.state.world.charted_cells, before_charted_cells)
	var before_total_charted: int = before.total_charted
	assert_eq(ctx.state.world.total_charted, before_total_charted)
	var before_unreported_charted: int = before.unreported_charted
	assert_eq(ctx.state.world.unreported_charted, before_unreported_charted)
	assert_eq(ctx.state.world.saved_sea_x, world.sea_origin.x)
	ctx.state.player_fleet().world_x = 48
	world.update_sea_view()
	assert_true(ctx.state.world.charted_cells[96 + 2])
	var old_count: int = before.unreported_charted
	assert_gt(ctx.state.world.unreported_charted, old_count)


## ACC-M08-NPC-C16
func test_daily_near_sets_waypoint_bit_without_random_or_navigation() -> void:
	var ctx: FlowContext = context()
	var fleet: Fleet = npc(ctx)
	fleet.waypoint_active = false
	await NpcFlow.daily(ctx, ctx.services.world as WorldService, fleet)
	assert_true(fleet.waypoint_active)
	assert_eq(NpcRules.position(fleet), Vector2i(30, 30))
	assert_eq(ctx.rng.main.trace().size(), 0)


## ACC-M08-NPC-C10
func test_daily_leaving_no_business_port_moves_home_on_same_day() -> void:
	var ctx: FlowContext = context()
	var fleet: Fleet = npc(ctx)
	fleet.world_x = 300
	fleet.world_y = 300
	fleet.objective = 1
	fleet.objective_argument = 1
	fleet.home_port_id = 0
	fleet.money_hundreds = 1
	fleet.port_wait_days = 1
	fleet.status_condition_4 = true
	var world: WorldService = ctx.services.world
	# 独立两个节点，无障碍海面：回家路线直接到同位置目的节点。
	world.npc_graph = NpcGraph.new()
	world.npc_graph.nodes = [
		{"x": 300, "y": 300, "neighbors": [1], "costs": [1]},
		{"x": 500, "y": 500, "neighbors": [0], "costs": [1]}
	]
	world.npc_graph.nearest_last = 1
	ctx.data.rows_for_test(&"ports")[0]["world_x"] = 500
	ctx.data.rows_for_test(&"ports")[0]["world_y"] = 500
	await NpcFlow.daily(ctx, world, fleet)
	assert_eq(fleet.objective, 0)
	assert_ne(NpcRules.position(fleet), Vector2i(300, 300))


## ACC-M08-NPC-C16
## ACC-M08-NPC-C17
func test_inactive_pursuit_target_returns_home_in_near_and_far_contact() -> void:
	for far: bool in [false, true]:
		for mode: int in [5, 6, 7]:
			var ctx: FlowContext = context()
			var fleet: Fleet = npc(ctx)
			fleet.objective = mode
			fleet.objective_argument = 0
			fleet.home_port_id = 1
			var hero: Person = ctx.state.person(0)
			hero.fleet_interaction_eligible = true
			hero.fleet_link = Person.FleetLink.FLEET
			hero.fleet_uid = ctx.state.player_fleet().uid
			ctx.state.player_fleet().status_condition_0 = false
			# 行为通过真实contact入口验证；新签名由调用期决定，避免缺方法造成解析失败。
			NpcRules.encounter_target(ctx.state, fleet, far, ctx.data)
			assert_eq(fleet.objective, 0)
			assert_eq(fleet.objective_argument, 1)


## ACC-M08-NPC-C18
func test_exchange_rank_zero_home_only_in_18_to_53_and_without_story40() -> void:
	for tick: int in [17, 18, 53, 54]:
		for story: bool in [false, true]:
			var ctx: FlowContext = context()
			var fleet: Fleet = npc(ctx)
			fleet.objective = 5
			fleet.home_port_id = 1
			fleet.status_condition_6 = story
			ctx.state.calendar.tick = tick
			ctx.state.hero_fame[0].rank = 0
			await EncounterFlow.run(
				ctx, ctx.services.world as WorldService, fleet, ctx.state.player_fleet()
			)
			assert_eq(fleet.objective, 0 if tick in [18, 53] and not story else 5)
			assert_eq(ctx.rng.main.trace().size(), 0)


## ACC-M08-NPC-C18
func test_remote_player_contact_does_not_enter_combat_or_diagnose_it() -> void:
	var ctx: FlowContext = context()
	var fleet: Fleet = npc(ctx)
	ctx.state.calendar.tick = 18
	Diagnostics.clear()
	await EncounterFlow.run(
		ctx, ctx.services.world as WorldService, fleet, ctx.state.player_fleet(), true
	)
	assert_eq(Diagnostics.history().size(), 0)
	assert_eq(ctx.rng.main.trace().size(), 0)


func test_repeated_unwired_encounters_diagnose_once_after_rank_gate() -> void:
	var ctx: FlowContext = context()
	var fleet: Fleet = npc(ctx)
	ctx.state.calendar.tick = 18
	ctx.state.hero_fame[0].rank = 1
	Diagnostics.clear()
	for repeat: int in 2:
		await EncounterFlow.run(
			ctx, ctx.services.world as WorldService, fleet, ctx.state.player_fleet()
		)
	assert_eq(Diagnostics.history().size(), 1)
	var code: StringName = Diagnostics.history()[0].code
	assert_eq(code, &"world.encounter_combat_unwired")
	assert_eq(ctx.rng.main.trace().size(), 0)
