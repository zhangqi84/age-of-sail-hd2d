# 需求：REQ-M07-CONDITION   验收：ACC-M07-CONDITION
extends GutTest


func context(answers: Array[Dictionary]) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	return FlowContext.new(
		state,
		data,
		ScriptedInteraction.new(answers, fail_test),
		events,
		Services.for_state(state, data, events)
	)


## ACC-M07-CONDITION-C02、ACC-X-STAGED-CANCEL-C20
func test_arrow_cancel_keeps_prior_change() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "fleet.crew.ratio", "choose": 0},
			{"expect": "fleet.crew.ratio", "cancelled": true}
		]
	)
	var inventory: ShipInventory = ctx.state.inventories[0]
	var old: int = inventory.sailing_crew_percent
	var result: FlowResult = await CrewAssignFlow.run(ctx, ctx.services.fleet, inventory.ship_uid)
	assert_eq(result.kind, FlowResult.Kind.CANCELLED)
	assert_eq(inventory.sailing_crew_percent, old + 1)


## ACC-M07-CONDITION-C01：比例面板显示三组比例与 floor 人数，余数归第三组；选船列表带人数与待分配池。
func test_ratio_panel_and_ship_list_show_counts() -> void:
	var ui: ScriptedInteraction = ScriptedInteraction.new(
		[
			{"expect": "fleet.crew.ratio", "cancelled": true},
			{"expect": "fleet.crew.ship", "cancelled": true},
			{"expect": "confirm:ui:fleet.dismiss_pool", "choose": 1}
		],
		fail_test
	)
	var ctx: FlowContext = context([])
	ctx.ui = UiPort.new(ui, ctx.rng)
	var desc: FleetShip = ctx.state.player_fleet().ships[0]
	desc.crew = 37
	ctx.state.ship(2000).crew_capacity = 50
	var inventory: ShipInventory = ctx.state.inventories[0]
	inventory.sailing_crew_percent = 40
	inventory.secondary_crew_percent = 30
	await CrewAssignFlow.run(ctx, ctx.services.fleet, 2000)
	await CrewAssignFlow.run_reassign(ctx, ctx.services.fleet, CrewRules.new(4, 60))
	var panel: InfoPanelSpec = ui.menus[0] as InfoPanelSpec
	assert_not_null(panel)
	assert_eq(panel.options.size(), 6)
	var values: Array = panel.fields.map(func(field: Dictionary) -> Array: return field.value.args)
	assert_eq(values, [[40, 14], [30, 11], [30, 12]])
	var ships: MenuSpec = ui.menus[1]
	assert_eq(ships.title.args, [4])
	assert_eq(ships.options[0].label.args.slice(1), [37, 50])
	# A3 ⑩ 定稿帧 18：只读行元数据（船型、现有、定员）与待分配人数，菜单 id 与选项不变。
	var panel_spec: FleetPanelSpec = ships as FleetPanelSpec
	assert_not_null(panel_spec, "水手编组选船是 FleetPanelSpec")
	assert_eq(panel_spec.kind, FleetPanelSpec.CREW)
	assert_eq(panel_spec.pool, 4)
	var first: Dictionary = panel_spec.row(0)
	var crew: int = first.get("crew", -1)
	var capacity: int = first.get("capacity", -1)
	var ship_type: int = first.get("ship_type", -2)
	assert_eq(crew, 37)
	assert_eq(capacity, 50)
	assert_eq(ship_type, ctx.state.ship(2000).type_id)


## ACC-M07-CONDITION-C07、ACC-X-STAGED-CANCEL-C20
func test_number_cancel_keeps_previous_health_and_remaining_pool_requires_confirmation() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "fleet.crew.ship", "choose": 2000},
			{"expect": "input_number:ui:fleet.crew.count", "choose": 15},
			{"expect": "fleet.crew.ship", "choose": 2000},
			{"expect": "input_number:ui:fleet.crew.count", "cancelled": true},
			{"expect": "fleet.crew.ship", "cancelled": true},
			{"expect": "confirm:ui:fleet.dismiss_pool", "choose": 0},
			{"expect": "fleet.crew.ship", "cancelled": true},
			{"expect": "confirm:ui:fleet.dismiss_pool", "choose": 1}
		]
	)
	var desc: FleetShip = ctx.state.player_fleet().ships[0]
	desc.crew = 10
	ctx.state.ship(2000).crew_capacity = 20
	ctx.state.inventories[0].crew_health = 100
	var pool: CrewRules = CrewRules.new(10, 60)
	var result: FlowResult = await CrewAssignFlow.run_reassign(ctx, ctx.services.fleet, pool)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(desc.crew, 15)
	assert_eq(ctx.state.inventories[0].crew_health, 86)
	assert_eq(pool.people, 0)


## ACC-M07-PEOPLE-C07、ACC-M07-PEOPLE-C29
func test_payroll_insufficient_is_not_partial_payment() -> void:
	var ctx: FlowContext = context([{"expect": "show_text:ui:fleet.payroll"}])
	ctx.state.world.current_port_id = -1
	ctx.state.voyage.anomaly = 0
	ctx.state.party.person_ids.fill(-1)
	ctx.state.party.person_ids[0] = 1
	ctx.state.party.wages_tens[0] = 10
	ctx.state.player.money = 99
	await ctx.services.fleet.pay_wages(ctx)
	assert_eq(ctx.state.player.money, 99)
	assert_true(ctx.state.person(1).wage_arrears)
	ctx.state.world.current_port_id = 0
	ctx.state.player.money = 100
	await ctx.services.fleet.pay_wages(ctx)
	assert_eq(ctx.state.player.money, 0)
	assert_true(ctx.state.person(1).wage_arrears)


## ACC-M07-CONDITION-C08、ACC-M07-CONDITION-C26
func test_daily_periodic_adapter_skips_port_then_consumes_once_at_sea() -> void:
	var ctx: FlowContext = context([])
	ctx.state.world.current_port_id = 0
	var inventory: ShipInventory = ctx.state.inventories[0]
	var desc: FleetShip = ctx.state.player_fleet().ships[0]
	desc.crew = 10
	inventory.crew_health = 100
	inventory.food = 100
	inventory.water = 100
	ctx.state.party.food_percent = 100
	ctx.state.party.water_percent = 100
	ctx.state.person(inventory.captain_id).leadership = 100
	var runner: PeriodicFlow = PeriodicFlow.new()
	await runner.run(ctx, [&"fleet.daily_consumption"])
	assert_eq(inventory.food, 100)
	ctx.state.world.current_port_id = -1
	var result: FlowResult = await runner.run(ctx, [&"fleet.daily_consumption"])
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(inventory.food, 89)
	assert_eq(inventory.water, 89)


## ACC-M07-CONDITION-C14
func test_empty_crew_returns_game_over_after_supply_passes() -> void:
	var ctx: FlowContext = context([{"expect": "show_text:ui:fleet.crew_empty"}])
	ctx.state.world.current_port_id = -1
	ctx.state.player_fleet().ships[0].crew = 0
	ctx.state.inventories[0].food = 10
	ctx.state.inventories[0].water = 10
	var result: FlowResult = await ctx.services.fleet.run_daily_consumption(ctx)
	assert_eq(result.kind, FlowResult.Kind.GAME_OVER)
	assert_eq(result.value, 0x19)
	assert_eq(str(result.data["defeat_reason"]), "supply_crew")
	assert_eq(ctx.state.inventories[0].food, 9)
	assert_eq(ctx.state.inventories[0].water, 9)


## ACC-M07-CONDITION-C23、ACC-M07-CONDITION-C24、ACC-M07-CONDITION-C29
func test_depletion_reports_transition_and_unwired_world_does_not_apply_existing_disease() -> void:
	# 中文原版食水耗尽不显示提示（1FEA:9716 日结链），只发 fleet.supplies_low 事件。
	var ctx: FlowContext = context([])
	ctx.services.world = null  # 明确测试未接入服务，不依赖Services默认装配。
	ctx.state.world.current_port_id = -1
	var inventory: ShipInventory = ctx.state.inventories[0]
	var desc: FleetShip = ctx.state.player_fleet().ships[0]
	desc.crew = 10
	inventory.crew_health = 100
	inventory.food = 1
	inventory.water = 1
	ctx.state.person(inventory.captain_id).knowledge = 100
	ctx.state.voyage.scurvy = true
	ctx.rng.main.set_trace(true)
	Diagnostics.clear()
	await ctx.services.fleet.run_daily_consumption(ctx)
	assert_eq(inventory.food, 0)
	assert_eq(inventory.water, 0)
	assert_eq(ctx.rng.main.trace().size(), 0)
	# 次日已空不重复提示，尚有船员因此不触发结束提示。
	await ctx.services.fleet.run_daily_consumption(ctx)
	assert_eq(ctx.rng.main.trace().size(), 0)
	assert_eq(
		(
			Diagnostics
			. history()
			. filter(
				func(d: Dictionary) -> bool: return d.code == &"fleet.disease_generation_unwired"
			)
			. size()
		),
		1
	)


class DiseaseWorld:
	extends RefCounted
	var resources: Array[int] = []

	func run_daily_disease(ctx: FlowContext) -> FlowResult:
		resources.append(ctx.state.inventories[0].food)
		ctx.services.fleet.apply_disease(&"rats", ctx.rng.main)
		ctx.services.fleet.apply_disease(&"scurvy", ctx.rng.main)
		return FlowResult.make()


## ACC-M07-CONDITION-C13、ACC-M07-CONDITION-C23
func test_world_disease_hook_runs_once_after_food_water() -> void:
	var ctx: FlowContext = context([])
	ctx.state.world.current_port_id = -1
	ctx.state.inventories[0].food = 100
	ctx.state.inventories[0].water = 100
	ctx.state.inventories[0].crew_health = 100
	ctx.state.player_fleet().ships[0].crew = 10
	ctx.state.party.food_percent = 100
	ctx.state.party.water_percent = 100
	ctx.state.person(0).knowledge = 100
	var world: DiseaseWorld = DiseaseWorld.new()
	ctx.services.world = world
	ctx.rng.main.set_trace(true)
	await ctx.services.fleet.run_daily_consumption(ctx)
	assert_eq(world.resources, [89])
	assert_eq(ctx.state.inventories[0].food, 79)
	assert_eq(ctx.state.inventories[0].water, 89)
	assert_eq(ctx.rng.main.trace().size(), 1)
	assert_eq(ctx.rng.main.trace()[0].bound, 2)


## ACC-M07-CONDITION-C23
func test_scurvy_missing_captain_still_consumes_active_ship_random() -> void:
	var ctx: FlowContext = context([])
	ctx.state.inventories[0].captain_id = -1
	var before: int = ctx.state.player_fleet().ships[0].crew
	ctx.rng.main.set_trace(true)
	Diagnostics.clear()
	ctx.services.fleet.apply_disease(&"scurvy", ctx.rng.main)
	assert_eq(ctx.rng.main.trace().size(), 1)
	assert_eq(ctx.rng.main.trace()[0].bound, 2)
	assert_eq(ctx.state.player_fleet().ships[0].crew, before)
	var diagnostic: StringName = Diagnostics.history()[0].code
	assert_eq(diagnostic, &"fleet.disease_captain_missing")


class LoadingDiseaseWorld:
	extends RefCounted

	func run_daily_disease(ctx: FlowContext) -> FlowResult:
		ctx.state = GameState.from_dict(SyntheticData.state_dict())
		ctx.services = Services.for_state(ctx.state, ctx.data, ctx.events)
		return FlowResult.make()


## ACC-M07-CONDITION-C26
func test_disease_callback_adopts_new_state_without_old_empty_crew_message() -> void:
	var ctx: FlowContext = context([])
	ctx.state.world.current_port_id = -1
	ctx.state.player_fleet().ships[0].crew = 0
	ctx.state.inventories[0].food = 10
	ctx.state.inventories[0].water = 10
	ctx.services.world = LoadingDiseaseWorld.new()
	var old: GameState = ctx.state
	var result: FlowResult = await ctx.services.fleet.run_daily_consumption(ctx)
	assert_eq(result.kind, FlowResult.Kind.LOAD_REQUESTED)
	assert_ne(ctx.state, old)
	var ui: ScriptedInteraction = ctx.ui._interaction
	assert_eq(ui.texts.size(), 0)


class ReplacingCalendarWorld:
	extends RefCounted

	func run_daily_disease(ctx: FlowContext) -> FlowResult:
		ctx.state.calendar = Calendar.from_dict(ctx.state.calendar.to_dict())
		ctx.services.calendar = CalendarService.new(ctx.state)
		return FlowResult.make()


## ACC-M07-CONDITION-C26
func test_disease_callback_replaces_clock_without_continuing_old_end_check() -> void:
	var ctx: FlowContext = context([])
	ctx.state.world.current_port_id = -1
	ctx.state.player_fleet().ships[0].crew = 0
	ctx.state.inventories[0].food = 10
	ctx.state.inventories[0].water = 10
	ctx.services.world = ReplacingCalendarWorld.new()
	var result: FlowResult = await ctx.services.fleet.run_daily_consumption(ctx)
	assert_eq(result.kind, FlowResult.Kind.LOAD_REQUESTED)
	var ui: ScriptedInteraction = ctx.ui._interaction
	assert_eq(ui.texts.size(), 0)


func test_no_active_ship_carries_defeat_reason() -> void:
	var ctx: FlowContext = context([{"expect": "show_text:ui:fleet.crew_empty"}])
	ctx.state.world.current_port_id = -1
	ctx.state.player_fleet().ships[0].activity = 0
	var result: FlowResult = await ctx.services.fleet.run_daily_consumption(ctx)
	assert_eq(result.kind, FlowResult.Kind.GAME_OVER)
	assert_eq(str(result.data.get("defeat_reason")), "no_ships")
