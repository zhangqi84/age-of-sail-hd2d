# gdlint: disable=max-public-methods
# 需求：REQ-M05-NAV   验收：ACC-M05-NAV、ACC-M04-COST、ACC-M04-RETURN、ACC-X-TIME-SEAM、ACC-M05-SEAMS
extends GutTest

var scripted: ScriptedInteraction


class StoppingWorld:
	extends RefCounted
	var ticks: Array[int] = []
	var terminal: bool = true
	var stop_after: int = 1
	var weather_count: int = 0

	func run_weather(_ctx: FlowContext) -> FlowResult:
		weather_count += 1
		return FlowResult.make()

	func run_sea_step(ctx: FlowContext) -> FlowResult:
		ticks.append(ctx.state.calendar.tick)
		return FlowResult.make(
			(
				FlowResult.Kind.GAME_OVER
				if terminal and ticks.size() > stop_after
				else FlowResult.Kind.OK
			)
		)


func context(answers: Array[Dictionary]) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var raw: PackedByteArray = []
	raw.resize(10000)
	raw[40 * 100 + 42] = 0x74
	raw[40 * 100 + 43] = 0x75
	raw[41 * 100 + 42] = 0x76
	raw[41 * 100 + 43] = 0x77
	raw[60 * 100 + 60] = 0x59
	data._world_map = WorldMapDef.new(100, 100, raw)
	data.rows_for_test(&"ports")[1]["world_x"] = 42
	data.rows_for_test(&"ports")[1]["world_y"] = 40
	state.port_locations[1].known = true
	state.player_fleet().world_x = 40
	state.player_fleet().world_y = 40
	state.player_fleet().heading = 8
	state.world.current_port_id = -1
	var events: EventBus = EventBus.new()
	var services: Services = Services.for_state(state, data, events)
	services.world = StoppingWorld.new()
	scripted = ScriptedInteraction.new(answers, fail_test)
	return FlowContext.new(state, data, scripted, events, services)


## ACC-M04-COST-C14、ACC-X-TIME-SEAM-C01、ACC-M05-SEAMS-C05
func test_departure_preserves_position_and_city_cost_then_stopped_step_costs_one() -> void:
	var ctx: FlowContext = context(
		[{"expect": "sea_input", "action": "stop"}, {"expect": "sea_input", "action": "stop"}]
	)
	ctx.state.world.current_port_id = 0
	ctx.state.party.days_at_sea = 10
	await ctx.services.calendar.run_advance(
		ctx, ActionCost.make(ActionCost.Kind.CITY_BUILDING, 4, &"dock")
	)
	var ending: VoyageEnd = await ctx.services.voyage.run_voyage(ctx, 0)
	assert_eq(ending.kind, VoyageEnd.Kind.INTERRUPTED)
	assert_eq(ending.flow_result.kind, FlowResult.Kind.GAME_OVER)
	assert_eq(ctx.state.calendar.tick, 5)
	assert_eq(ctx.state.party.days_at_sea, 0)
	assert_eq(ctx.services.voyage.get_player_position(), Vector2i(40, 40))
	assert_eq(ctx.state.world.current_port_id, -1)
	var world: StoppingWorld = ctx.services.world
	assert_eq(world.ticks, [4, 5])
	assert_false(ctx.services.calendar.can_continue())
	assert_eq(scripted.remaining(), 0)


## ACC-M04-COST-C15、ACC-M04-RETURN-C07
func test_ignored_menu_costs_zero_and_cancelled_sea_input_still_consumes_tick() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "sea_input", "action": "inventory"},
			{"expect": "sea_input", "cancelled": true},
			{"expect": "sea_input", "action": "stop"},
		]
	)
	await ctx.services.voyage.run_voyage(ctx, -1)
	assert_eq(ctx.state.calendar.tick, 1)
	var world: StoppingWorld = ctx.services.world
	assert_eq(world.weather_count, 1)
	assert_eq(scripted.remaining(), 0)


## ACC-X-TIME-SEAM-C03、ACC-X-TIME-SEAM-C15、ACC-M05-SEAMS-C06
func test_explicit_port_accept_finishes_time_and_world_before_arrived() -> void:
	var ctx: FlowContext = context([{"expect": "confirm:ui:voyage.enter_port", "choose": 1}])
	var world: StoppingWorld = ctx.services.world
	world.terminal = false
	ctx.state.port(0).market_rates[2] = 0
	ctx.state.port(1).market_rates[2] = 100
	ctx.services.economy.begin_harbor_supply(0)
	assert_eq(ctx.services.economy.supply_price(&"food"), 10)
	var ending: VoyageEnd = await VoyageFlow.complete_port_call(ctx, ctx.services.voyage)
	assert_eq(ending.kind, VoyageEnd.Kind.ARRIVED)
	assert_eq(ending.port_id, 1)
	assert_eq(ctx.state.calendar.tick, 1)
	assert_eq(world.ticks, [0])
	assert_eq(ctx.services.voyage.get_player_position(), Vector2i(40, 40))
	assert_eq(scripted.remaining(), 0)

	ctx.services.economy.begin_harbor_supply(100)
	assert_eq(ctx.services.economy.supply_price(&"food"), 30, "未补给的B港也必须替换继承引用")


## ACC-X-TIME-SEAM-C04、ACC-M05-NAV-C22、ACC-M05-SEAMS-C07
func test_reject_port_restores_no_port_and_unknown_marker_cannot_bypass_visibility() -> void:
	# RC-431：未知港旁靠港不入港，改为提示靠不了（原版静默）。
	var ctx: FlowContext = context(
		[
			{"expect": "confirm:ui:voyage.enter_port", "choose": 0},
			{"expect": "show_text:ui:voyage.port_unknown"}
		]
	)
	var world: StoppingWorld = ctx.services.world
	world.terminal = false
	var ending: VoyageEnd = await VoyageFlow.complete_port_call(ctx, ctx.services.voyage)
	assert_eq(ending.flow_result.kind, FlowResult.Kind.CANCELLED)
	assert_eq(ctx.state.world.current_port_id, -1)
	assert_eq(ctx.state.calendar.tick, 1)
	ctx.state.port_locations[1].known = false
	assert_eq(await ctx.services.voyage.port_call(ctx), -1)
	assert_eq(scripted.remaining(), 0)


## ACC-M05-NAV-C24、ACC-M05-SEAMS-C08
func test_landing_uses_explicit_runtime_site_and_preserves_fleet_position() -> void:
	# 生产登陆点判定在SeaLandingFlow中调用同一规则；舰队位置不变由test_sea_menu覆盖。
	var ctx: FlowContext = context([])
	var sites: Dictionary[int,Vector2i] = {901: Vector2i(59, 59)}
	assert_eq(ArrivalRules.landing_site_at(Vector2i(60, 60), sites), 901)
	assert_eq(ctx.services.voyage.get_player_position(), Vector2i(40, 40))
	sites[901] = Vector2i(20, 20)
	assert_eq(ArrivalRules.landing_site_at(Vector2i(60, 60), sites), -1, "开放陆地不伪造村落ID")


## ACC-M05-NAV-C27
func test_normal_service_projection_tracks_domain_cargo_and_crew_changes_then_moves() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "sea_input", "action": "move", "choose": 2},
			{"expect": "sea_input", "action": "move", "choose": 2}
		]
	)
	var wind: Dictionary = JSON.parse_string(
		PackFiles.read_text("res://tests/oracles/navigation/wind.json")
	)
	assert_true(ctx.data._load_navigation(wind))
	var ship_type: Dictionary = ctx.data.rows_for_test(&"ship_types")[0]
	ship_type.merge({"min_crew": 10, "capacity": 100, "wind_matrix_column": 0}, true)
	var desc: FleetShip = ctx.services.fleet.descriptor(2000)
	desc.crew = 10
	desc.cannon_type = 0
	desc.cannons = 0
	desc.sails = 65
	desc.rudder = 80
	ctx.state.ship(2000).crew_capacity = 50
	ctx.state.person(0).nav_level = 8
	ctx.state.person(0).seamanship = 80
	var inventory: ShipInventory = ShipRules.inventory(ctx.state, 2000)
	inventory.sailing_crew_percent = 100
	inventory.load_cache = 30000
	ctx.state.voyage.wind_direction = 2
	ctx.state.voyage.wind_speed = 3
	ctx.state.voyage.current_speed = 0
	ctx.state.player_fleet().heading = 2
	assert_eq(ctx.services.voyage.project_ships(false)[0].load, 10)
	ctx.services.fleet.cargo.load(inventory, 0, 0, 80)
	assert_eq(ctx.services.voyage.project_ships(false)[0].load, 90)
	assert_true(ctx.services.fleet.set_crew(2000, 20))
	assert_eq(ctx.services.voyage.project_ships(false)[0].load, 100)
	assert_eq(ctx.services.voyage.get_actual_speed(), 19)
	ctx.services.fleet.cargo.unload(inventory, 0, 40)
	assert_eq(ctx.services.voyage.project_ships(false)[0].load, 60)
	assert_eq(ctx.services.voyage.get_actual_speed(), 28)
	var ending: VoyageEnd = await ctx.services.voyage.run_voyage(ctx, -1)
	assert_eq(ending.flow_result.kind, FlowResult.Kind.GAME_OVER)
	assert_eq(ctx.state.calendar.tick, 1)
	assert_eq(ctx.state.player_fleet().fraction_x, 28)
	assert_eq(ctx.state.player_fleet().fraction_y, 0)
	assert_eq(scripted.remaining(), 0)


## ACC-M05-NAV-C22
func test_port_rejection_exits_without_prompting_second_neighbor() -> void:
	var ctx: FlowContext = context([{"expect": "confirm:ui:voyage.enter_port", "choose": 0}])
	var bytes: PackedByteArray = []
	bytes.resize(10000)
	bytes[38 * 100 + 39] = 0x74
	bytes[40 * 100 + 42] = 0x74
	ctx.data._world_map = WorldMapDef.new(100, 100, bytes)
	ctx.data.rows_for_test(&"ports")[0]["world_x"] = 39
	ctx.data.rows_for_test(&"ports")[0]["world_y"] = 38
	ctx.state.port_locations[0].known = true
	assert_eq(await ctx.services.voyage.port_call(ctx), -1)
	assert_eq(ctx.state.world.current_port_id, -1)
	assert_eq(scripted.remaining(), 0)


class LoadingInput:
	extends ScriptedInteraction
	var context: FlowContext

	func sea_input() -> SeaCommand:
		context.state = GameState.from_dict(SyntheticData.state_dict())
		context.state.calendar.tick = 37
		context.services = Services.for_state(context.state, context.data, context.events)
		var result: SeaCommand = SeaCommand.new()
		result.action = &"move"
		result.value = 2
		return result


## ACC-M04-RETURN-C06、ACC-X-TIME-SEAM-C07、ACC-M05-SEAMS-C09
func test_loading_during_input_exits_before_old_movement_and_parent_tick() -> void:
	var ctx: FlowContext = context([])
	var old_state: GameState = ctx.state
	var old_calendar: CalendarService = ctx.services.calendar
	var old_voyage: VoyageService = ctx.services.voyage
	var input: LoadingInput = LoadingInput.new([], fail_test)
	input.context = ctx
	ctx.ui = UiPort.new(input, ctx.rng)
	var ending: VoyageEnd = await old_voyage.run_voyage(ctx, -1)
	assert_eq(ending.flow_result.kind, FlowResult.Kind.LOAD_REQUESTED)
	assert_eq(old_state.calendar.tick, 0)
	assert_eq(ctx.state.calendar.tick, 37)
	assert_false(old_calendar.owns(ctx))
	assert_false(old_calendar.can_continue())
	assert_true(ctx.services.calendar.can_continue())
	input.context = null


class LoadingWorld:
	extends RefCounted

	func run_sea_step(ctx: FlowContext) -> FlowResult:
		ctx.state = GameState.from_dict(SyntheticData.state_dict())
		ctx.state.calendar.tick = 37
		ctx.services = Services.for_state(ctx.state, ctx.data, ctx.events)
		return FlowResult.make()


## ACC-M04-RETURN-C06、ACC-X-TIME-SEAM-C07、ACC-M05-SEAMS-C14
func test_world_callback_adoption_returns_load_and_closes_old_calendar() -> void:
	var ctx: FlowContext = context(
		[{"expect": "sea_input", "action": "stop"}, {"expect": "sea_input", "action": "stop"}]
	)
	var old_state: GameState = ctx.state
	var old_calendar: CalendarService = ctx.services.calendar
	var old_voyage: VoyageService = ctx.services.voyage
	ctx.services.world = LoadingWorld.new()
	var ending: VoyageEnd = await old_voyage.run_voyage(ctx, -1)
	assert_eq(ending.flow_result.kind, FlowResult.Kind.LOAD_REQUESTED)
	assert_eq(old_state.calendar.tick, 0, "局部NPC读档发生在玩家移动/INC之前")
	assert_eq(ctx.state.calendar.tick, 37, "新日期不追加旧上下文追赶")
	assert_false(old_calendar.can_continue())
	assert_true(ctx.services.calendar.can_continue())


class BattleWorld:
	extends RefCounted
	var entry_tick: int = -1
	var completed: int = 0
	var caught: Array[int] = []

	func run_sea_step(ctx: FlowContext) -> FlowResult:
		entry_tick = ctx.state.calendar.tick
		for seq: int in 40:
			if ctx.services.calendar.battle_round(seq):
				completed += 1
		return FlowResult.make(FlowResult.Kind.GAME_OVER)

	func npc_day_slot(ctx: FlowContext) -> FlowResult:
		caught.append(ctx.services.calendar.strategic_slot())
		return FlowResult.make()


## ACC-M04-RETURN-C03、ACC-M04-RETURN-C05、ACC-X-TIME-SEAM-C06、ACC-M05-SEAMS-C10
func test_tick_62_encounter_completes_one_round_before_night_and_skips_parent_inc() -> void:
	var ctx: FlowContext = context([{"expect": "sea_input", "action": "move", "choose": 2}])
	ctx.state.calendar.tick = 62
	ctx.services = Services.for_state(ctx.state, ctx.data, ctx.events)
	var world: BattleWorld = BattleWorld.new()
	ctx.services.world = world
	var before: Vector2i = ctx.services.voyage.get_player_position()
	var ending: VoyageEnd = await ctx.services.voyage.run_voyage(ctx, -1)
	assert_eq(world.entry_tick, 62)
	assert_eq(world.completed, 1)
	assert_eq(world.caught, [62], "先追赶战斗消耗的时隙，再交付G终止")
	assert_eq(ctx.state.calendar.tick, 63)
	assert_eq(ctx.services.voyage.get_player_position(), before)
	assert_eq(ctx.state.player_fleet().fraction_x, 0)
	assert_eq(ending.flow_result.kind, FlowResult.Kind.GAME_OVER)
	assert_false(ctx.services.calendar.battle_round(0))


## ACC-M04-RETURN-C05、ACC-X-TIME-SEAM-C08
func test_nonzero_g_skips_player_movement_and_parent_tick() -> void:
	var ctx: FlowContext = context([{"expect": "sea_input", "action": "move", "choose": 2}])
	var world: StoppingWorld = ctx.services.world
	world.stop_after = 0
	var before: Dictionary = ctx.state.player_fleet().to_dict()
	await ctx.services.voyage.run_voyage(ctx, -1)
	assert_eq(ctx.state.calendar.tick, 0)
	var old_x: int = before.world_x
	assert_eq(ctx.state.player_fleet().world_x, old_x)
	var old_fraction: int = before.fraction_x
	assert_eq(ctx.state.player_fleet().fraction_x, old_fraction)
	assert_eq(world.ticks, [0])


## ACC-M05-NAV-C22
func test_port_accept_continues_remaining_neighbors() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "confirm:ui:voyage.enter_port", "choose": 1},
			{"expect": "confirm:ui:voyage.enter_port", "choose": 1}
		]
	)
	var bytes: PackedByteArray = []
	bytes.resize(10000)
	bytes[38 * 100 + 39] = 0x74
	bytes[40 * 100 + 42] = 0x74
	ctx.data._world_map = WorldMapDef.new(100, 100, bytes)
	ctx.data.rows_for_test(&"ports")[0]["world_x"] = 39
	ctx.data.rows_for_test(&"ports")[0]["world_y"] = 38
	ctx.state.port_locations[0].known = true
	assert_eq(await ctx.services.voyage.port_call(ctx), 1)
	assert_eq(ctx.state.world.current_port_id, 1)
	assert_true(ctx.state.voyage.anchored)
	assert_eq(scripted.remaining(), 0)
	assert_eq(
		(
			ctx
			. events
			. history()
			. filter(func(e: GameEvent) -> bool: return e.type == &"voyage.arrived")
			. size()
		),
		2
	)


## ACC-M05-NAV-C10
func test_stop_toggles_anchor_without_destroying_previous_heading() -> void:
	var ctx: FlowContext = context([{"expect": "sea_input", "action": "stop"}])
	var world: StoppingWorld = ctx.services.world
	world.stop_after = 0
	ctx.state.player_fleet().heading = 2
	ctx.state.voyage.anchored = false
	await ctx.services.voyage.run_voyage(ctx, -1)
	assert_true(ctx.state.voyage.anchored)
	assert_eq(ctx.state.player_fleet().heading, 2)


## ACC-M05-NAV-C35
func test_manual_step_beside_port_never_prompts_port_call() -> void:
	# 中文368B4：只有自动航行位（DS1005&C0）才走368CC到达扫描；手动分支不调2114C靠港确认。
	# 靠港扫描1FEA:C0D9只有自动到达（3E09:3623）与登陆选点（3E09:6E37）两个调用方，菜单靠港另走显式命令。
	var ctx: FlowContext = context(
		[
			{"expect": "sea_input", "action": "move", "choose": 2},
			{"expect": "sea_input", "action": "move", "choose": 2}
		]
	)
	ctx.state.voyage.anchored = false
	ctx.state.voyage.auto_navigation = false
	var ending: VoyageEnd = await ctx.services.voyage.run_voyage(ctx, -1)
	assert_eq(ending.flow_result.kind, FlowResult.Kind.GAME_OVER)
	assert_eq(ctx.state.world.current_port_id, -1, "紧贴港口手动航行不自动入港")
	assert_eq(scripted.remaining(), 0, "没有弹出靠港确认")


## ACC-M05-NAV-C30
func test_unwired_npc_stage_diagnoses_once_and_preserves_parent_step() -> void:
	var ctx: FlowContext = context([])
	ctx.services.world = null
	Diagnostics.clear()
	for step: int in 2:
		var result: FlowResult = await VoyageFlow.run_local_npcs(ctx, ctx.services.voyage)
		assert_eq(result.kind, FlowResult.Kind.OK)
		result = await VoyageFlow.finish_step(ctx, ctx.services.voyage)
		assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(ctx.state.calendar.tick, 2)
	assert_eq(
		(
			Diagnostics
			. history()
			. filter(func(d: Dictionary) -> bool: return d.code == &"voyage.world_unwired")
			. size()
		),
		1
	)


class PartialBattleWorld:
	extends RefCounted
	var calls: int = 0

	func run_sea_step(ctx: FlowContext) -> FlowResult:
		calls += 1
		if calls == 3:
			return FlowResult.make(FlowResult.Kind.GAME_OVER)
		for seq: int in 17:
			ctx.services.calendar.battle_round(seq)
		return FlowResult.make()


## ACC-M04-RETURN-C02、ACC-M04-RETURN-C04、ACC-X-TIME-SEAM-C18、ACC-M05-SEAMS-C10
func test_partial_battle_return_resets_sequence_for_next_encounter_after_parent_step() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "sea_input", "cancelled": true},
			{"expect": "sea_input", "cancelled": true},
			{"expect": "sea_input", "cancelled": true}
		]
	)
	ctx.services.world = PartialBattleWorld.new()
	Diagnostics.clear()
	await ctx.services.voyage.run_voyage(ctx, -1)
	assert_eq(ctx.state.calendar.tick, 2)
	assert_false(
		Diagnostics.history().any(
			func(d: Dictionary) -> bool: return d.code == &"time.battle_sequence"
		)
	)


## ACC-X-TIME-SEAM-C09
func test_npc_terminal_prevents_port_prompt_and_port_write() -> void:
	var ctx: FlowContext = context([])
	var world: StoppingWorld = ctx.services.world
	world.stop_after = 0
	var ending: VoyageEnd = await VoyageFlow.complete_port_call(ctx, ctx.services.voyage)
	assert_eq(ending.flow_result.kind, FlowResult.Kind.GAME_OVER)
	assert_eq(ctx.state.world.current_port_id, -1)
	assert_eq(ctx.state.calendar.tick, 0)
	assert_eq(scripted.remaining(), 0)


## ACC-M04-RETURN-C07
func test_menu_cancel_still_runs_one_parent_tick_and_port_menu_enters_after_npc() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "sea_input", "action": "menu"},
			{"expect": "sea.29", "cancelled": true},
			{"expect": "sea_input", "action": "menu"},
			{"expect": "sea.29", "choose": 2}
		]
	)
	var ending: VoyageEnd = await ctx.services.voyage.run_voyage(ctx, -1)
	assert_eq(ending.flow_result.kind, FlowResult.Kind.GAME_OVER)
	assert_eq(ctx.state.calendar.tick, 1)
	assert_eq(ctx.state.world.current_port_id, -1)
	assert_eq(scripted.remaining(), 0)


## ACC-X-TIME-SEAM-C03、ACC-M05-SEAMS-C06
func test_menu_port_call_finishes_single_tick() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "sea_input", "action": "menu"},
			{"expect": "sea.29", "choose": 2},
			{"expect": "confirm:ui:voyage.enter_port", "choose": 1}
		]
	)
	var ending: VoyageEnd = await ctx.services.voyage.run_voyage(ctx, -1)
	assert_eq(ending.kind, VoyageEnd.Kind.ARRIVED)
	assert_eq(ending.port_id, 1)
	assert_eq(ctx.state.calendar.tick, 1)
	assert_eq(scripted.remaining(), 0)


## ACC-M05-NAV-C23
func test_accept_port_clears_disease_weather_but_preserves_announcement_bits() -> void:
	var ctx: FlowContext = context([{"expect": "confirm:ui:voyage.enter_port", "choose": 1}])
	ctx.state.voyage.anomaly = 3
	ctx.state.voyage.rats = true
	ctx.state.voyage.scurvy = true
	ctx.state.voyage.announcement_pending = true
	ctx.state.voyage.announced = true
	assert_eq(await ctx.services.voyage.port_call(ctx), 1)
	assert_eq(ctx.state.voyage.anomaly, 0)
	assert_false(ctx.state.voyage.rats)
	assert_false(ctx.state.voyage.scurvy)
	assert_true(ctx.state.voyage.announcement_pending)
	assert_true(ctx.state.voyage.announced)


## ACC-M05-NAV-C22、ACC-M05-SEAMS-C07
func test_accept_a_then_refuse_b_keeps_a_commits_but_restores_no_port() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "confirm:ui:voyage.enter_port", "choose": 1},
			{"expect": "confirm:ui:voyage.enter_port", "choose": 0}
		]
	)
	var bytes: PackedByteArray = []
	bytes.resize(10000)
	bytes[38 * 100 + 39] = 0x74
	bytes[40 * 100 + 42] = 0x74
	ctx.data._world_map = WorldMapDef.new(100, 100, bytes)
	ctx.data.rows_for_test(&"ports")[0]["world_x"] = 39
	ctx.data.rows_for_test(&"ports")[0]["world_y"] = 38
	ctx.state.port_locations[0].known = true
	ctx.state.port(0).market_rates[2] = 100
	ctx.state.port(1).market_rates[2] = 0
	ctx.services.economy.begin_harbor_supply(1)
	ctx.services.city._walk = CityWalkState.new()
	assert_eq(await ctx.services.voyage.port_call(ctx), -1)
	assert_eq(ctx.state.world.current_port_id, -1)
	assert_true(ctx.state.voyage.anchored)
	assert_eq(ctx.services.economy.supply_price(&"food"), 30)
	assert_null(ctx.services.city.get_walk_state())
	var arrivals: Array[GameEvent] = ctx.events.history().filter(
		func(e: GameEvent) -> bool: return e.type == &"voyage.arrived"
	)
	assert_eq(arrivals.size(), 1)
	var arrived_id: int = arrivals[0].data.port_id
	assert_eq(arrived_id, 0)
	assert_eq(scripted.remaining(), 0)


## ACC-X-TIME-SEAM-C16、ACC-M05-NAV-C19
## RC-417（用户 2026-11-27 定“改成到达即结束”）：到达后不再重开任意点选点，NPC 与时钟照常走一步、下锚。
func test_auto_arrival_ends_still_runs_npc_and_one_calendar_step() -> void:
	# RC-431：到达处邻格是未知港，靠不了港时提示一句（原版静默）。
	var ctx: FlowContext = context(
		[
			{"expect": "sea_input", "cancelled": true},
			{"expect": "show_text:ui:voyage.port_unknown"},
			{"expect": "sea_input", "cancelled": true}
		]
	)
	for location: PortLocation in ctx.state.port_locations:
		location.known = false
	var fleet: Fleet = ctx.state.player_fleet()
	fleet.target_x = fleet.world_x
	fleet.target_y = fleet.world_y
	ctx.state.voyage.auto_navigation = true
	var ending: VoyageEnd = await ctx.services.voyage.run_voyage(ctx, -1)
	assert_eq(ending.flow_result.kind, FlowResult.Kind.GAME_OVER)
	assert_eq(ctx.state.calendar.tick, 1)
	var world: StoppingWorld = ctx.services.world
	assert_eq(world.ticks, [0, 1])
	assert_false(ctx.state.voyage.auto_navigation)
	assert_true(ctx.state.voyage.anchored)
	assert_eq(scripted.remaining(), 0)


## ACC-M05-NAV-C28
func test_moved_event_reports_fractional_success_and_actual_collision_failure() -> void:
	var ctx: FlowContext = context([])
	var fleet: Fleet = ctx.state.player_fleet()
	fleet.heading = 8
	fleet.fraction_x = 0
	fleet.fraction_y = 0
	ctx.state.voyage.current_speed = 10
	ctx.state.voyage.current_direction = 2
	var before: Vector2i = ctx.services.voyage.get_player_position()
	assert_true(ctx.services.voyage._move(2))
	var emitted: Array[GameEvent] = ctx.events.history()
	assert_eq(emitted[-1].type, &"voyage.moved")
	assert_true(emitted[-1].data.has("moved"))
	var reported: bool = emitted[-1].data.get("moved", false)
	assert_true(reported)
	assert_eq(ctx.services.voyage.get_player_position(), before, "分数步没有换格也属于成功")
	var blocked: PackedByteArray = []
	blocked.resize(10000)
	blocked.fill(255)
	ctx.data._world_map = WorldMapDef.new(100, 100, blocked)
	ctx.state.voyage.current_direction = 2
	ctx.state.voyage.current_speed = 60
	assert_false(ctx.services.voyage._move(2))
	emitted = ctx.events.history()
	assert_eq(emitted[-1].type, &"voyage.moved")
	reported = emitted[-1].data.get("moved", true)
	assert_false(reported)
	assert_eq(ctx.state.calendar.tick, 0, "事件字段不额外推进日历")
