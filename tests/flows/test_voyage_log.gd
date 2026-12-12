# 需求：REQ-M08-EXPLORE、REQ-M10-RESULT   验收：ACC-M08-EXPLORE、ACC-M10-RESULT
# #321 航海日志：入港/出航/购买/海战写入点与MENU26第8项显示，均经生产入口。
extends GutTest


class LogProbe:
	extends ScriptedInteraction
	var state: GameState
	var logged_before_text: Array[bool] = []

	func show_text(ref: TextRef) -> Choice:
		logged_before_text.append(not state.voyage_log.is_empty())
		return await super.show_text(ref)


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
	state.player_fleet().world_x = 40
	state.player_fleet().world_y = 40
	state.world.current_port_id = -1
	state.party.person_ids.fill(-1)
	state.calendar.year_offset = 3
	state.calendar.month = 4
	state.calendar.day = 9
	return _context(state, data, answers)


func _context(state: GameState, data: GameData, answers: Array[Dictionary]) -> FlowContext:
	var events: EventBus = EventBus.new()
	return FlowContext.new(
		state,
		data,
		ScriptedInteraction.new(answers, fail_test),
		events,
		Services.for_state(state, data, events)
	)


func entry_values(entry: VoyageLogEntry) -> Array[int]:
	return [
		entry.date_code, entry.kind, entry.subject, entry.detail, entry.price_low, entry.quantity
	]


## ACC-M08-EXPLORE-C39
func test_arrival_logs_days_and_port_with_calendar_date() -> void:
	var ctx: FlowContext = voyage_context([{"expect": "confirm:ui:voyage.enter_port", "choose": 1}])
	ctx.state.party.days_at_sea = 2
	assert_eq(await ctx.services.voyage.port_call(ctx), 1)
	assert_eq(ctx.state.voyage_log.size(), 1)
	# (12*3+4)*31+9 = 1249
	assert_eq(entry_values(ctx.state.voyage_log[0]), [1249, 0, 2, 1, 0, 0] as Array[int])


## ACC-M08-EXPLORE-C39
func test_declined_arrival_writes_nothing() -> void:
	var ctx: FlowContext = voyage_context([{"expect": "confirm:ui:voyage.enter_port", "choose": 0}])
	await ctx.services.voyage.port_call(ctx)
	assert_eq(ctx.state.voyage_log.size(), 0)


## ACC-M08-EXPLORE-C39
func test_departure_logs_supply_days_after_confirmation() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	state.world.current_port_id = 0
	state.player_fleet().ships[0].crew = 1
	var inventory: ShipInventory = ShipRules.inventory(state, 2000)
	inventory.sailing_crew_percent = 50
	inventory.secondary_crew_percent = 50
	inventory.crew_health = 100
	inventory.food = 100
	inventory.water = 100
	var snapshot: Dictionary = state.to_dict()
	var gate: Dictionary = HarborRules.departure(state)
	var days: int = gate["days"]
	var ctx: FlowContext = _context(
		state, data, [{"expect": "confirm:ui:harbor.confirm", "choose": 1}]
	)
	await HarborSailFlow.run(ctx, 0)
	assert_eq(ctx.state.voyage_log.size(), 1)
	var entry: VoyageLogEntry = ctx.state.voyage_log[0]
	assert_eq([entry.kind, entry.subject, entry.detail] as Array[int], [1, days, 0] as Array[int])

	var declined: FlowContext = _context(
		GameState.from_dict(snapshot), data, [{"expect": "confirm:ui:harbor.confirm", "choose": 0}]
	)
	await HarborSailFlow.run(declined, 0)
	assert_eq(declined.state.voyage_log.size(), 0)


## ACC-M08-EXPLORE-C39
func test_purchase_logs_goods_price_and_quantity() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.new_game(data, 0)
	state.ports[0].specialty_goods_id = -1
	var answers: Array[Dictionary] = [
		{"expect": "show_text:ui:market.greeting"},
		{"expect": "show_text:ui:market.specialty"},
		{"expect": "market.buy.goods", "choose": 0},
		{"expect": "show_text:ui:market.assessment"},
		{"expect": "confirm:ui:market.price", "choose": 1},
		{"expect": "market.buy.ship", "choose": 2000},
		{"expect": "show_text:ui:market.quantity_prelude"},
		{"expect": "input_number:ui:market.quantity", "choose": 10},
		{"expect": "show_text:ui:market.specialty"},
		{"expect": "market.buy.goods", "cancelled": true}
	]
	var ctx: FlowContext = _context(state, data, answers)
	var offer: MarketOffer = ctx.services.economy.offers(0)[0]
	var money: int = state.player.money
	await BuyFlow.run(ctx, 0)
	assert_eq(state.player.money, money - offer.price * 10)
	assert_eq(state.voyage_log.size(), 1)
	var entry: VoyageLogEntry = state.voyage_log[0]
	assert_eq(
		[entry.kind, entry.subject, entry.detail, entry.price_low, entry.quantity] as Array[int],
		[12, offer.goods_id, 0, offer.price, 10] as Array[int]
	)


func battle(answers: Array[Dictionary]) -> BattleSession:
	var session: BattleSession = CombatFixture.session(answers, fail_test)
	session.services.story = StoryService.new()
	if not session.services.world is WorldService:
		session.services.world = WorldService.new(
			session.state, session.ctx.data, session.ctx.events
		)
	session.state.person(1).raw_fleet_index = 23
	session.battle.sides[1].units[0].durability = 0
	return session


func shown(id: int) -> Dictionary:
	return {"expect": "show_text:" + String(CombatText.message(id).id)}


## ACC-M10-RESULT-C37
func test_battle_results_log_opponent_slot_and_result_before_message() -> void:
	var cases: Dictionary = {1: [[shown(563)], 1], 3: [[shown(564)], 2], 2: [[shown(565)], 0]}
	for code: int in cases:
		var spec: Array = cases[code]
		var raw_answers: Array = spec[0]
		var answers: Array[Dictionary] = []
		answers.assign(raw_answers)
		var session: BattleSession = battle([])
		var state: GameState = session.state
		var probe: LogProbe = LogProbe.new(answers, fail_test)
		probe.state = state
		session.ctx.ui = UiPort.new(probe, session.ctx.rng)
		await OutcomeFlow.terminal(session, code)
		assert_eq(state.voyage_log.size(), 1, "code%d" % code)
		var entry: VoyageLogEntry = state.voyage_log[0]
		var expected: int = spec[1]
		assert_eq([entry.kind, entry.subject, entry.detail] as Array[int], [2, 23, expected])
		assert_eq(probe.logged_before_text, [true] as Array[bool], "code%d先写日志" % code)
		assert_eq(probe.remaining(), 0)


## ACC-M10-RESULT-C37
func test_cancel_eight_writes_no_log() -> void:
	var session: BattleSession = battle([])
	await OutcomeFlow.terminal(session, 8)
	assert_eq(session.state.voyage_log.size(), 0)


func display_context(count: int, answers: Array[Dictionary]) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	state.world.current_port_id = -1
	state.calendar.year_offset = 0
	state.calendar.month = 0
	var ctx: FlowContext = _context(state, data, answers)
	var world: WorldService = ctx.services.world
	for index: int in count:
		state.calendar.day = index % 31
		world.append_voyage_log(VoyageLogRules.KIND_PORT_FOUND, index)
	return ctx


## ACC-M08-EXPLORE-C39
func test_menu26_item8_pages_from_last_and_reads_port_names() -> void:
	var ctx: FlowContext = display_context(
		7,
		[
			{"expect": "fleet.information", "choose": 8},
			{"expect": "fleet.information.log", "choose": -1},
			{"expect": "fleet.information.log", "choose": 1},
			{"expect": "fleet.information.log", "cancelled": true},
			{"expect": "fleet.information", "cancelled": true}
		]
	)
	var before: Dictionary = ctx.state.to_dict()
	await InfoMenuFlow.run(ctx)
	var input: ScriptedInteraction = ctx.ui._interaction
	assert_eq(input.remaining(), 0)
	assert_eq(ctx.state.to_dict(), before)
	assert_true(input.menus[0].options[8].enabled)
	var last: InfoPanelSpec = input.menus[1]
	var first: InfoPanelSpec = input.menus[2]
	assert_eq(last.fields.size(), 1)
	assert_eq(first.fields.size(), 6)
	assert_eq(last.options.size(), 1)
	assert_eq(last.options[0].label.id, VoyageLogFlow.PREVIOUS_PAGE)
	assert_eq(first.options[0].label.id, VoyageLogFlow.NEXT_PAGE)
	var label: TextRef = first.fields[2]["label"]
	assert_eq(label.id, VoyageLogFlow.DATE_FORMAT)
	assert_eq(label.args, [1501, 1, 3])
	var value: TextRef = first.fields[2]["value"]
	assert_eq(String(value.id), VoyageLogFlow.MESSAGES[381])
	var port_name: TextRef = value.args[0]
	assert_eq(String(port_name.id), ctx.state.port_locations[2].name_text_id)
	# §6.14：页面带当前页与总页数，条目带类别，供 HD 日志窗口画页码、置灰翻页按钮、取图标。
	var last_page: VoyageLogSpec = input.menus[1]
	var first_page: VoyageLogSpec = input.menus[2]
	assert_eq([last_page.page, last_page.pages], [1, 2])
	assert_eq([first_page.page, first_page.pages], [0, 2])
	var kind: int = first.fields[2]["kind"]
	assert_eq(kind, VoyageLogRules.KIND_PORT_FOUND)


## ACC-M08-EXPLORE-C39
func test_single_page_only_waits_and_battle_text_uses_menu52_53() -> void:
	var ctx: FlowContext = display_context(
		0,
		[
			{"expect": "fleet.information", "choose": 8},
			{"expect": "fleet.information.log", "choose": 0},
			{"expect": "fleet.information", "cancelled": true}
		]
	)
	var world: WorldService = ctx.services.world
	world.append_voyage_log(VoyageLogRules.KIND_BATTLE, 23, 1)
	world.append_voyage_log(VoyageLogRules.KIND_BATTLE, 61, 2)
	world.append_voyage_log(5, 0)
	await InfoMenuFlow.run(ctx)
	var input: ScriptedInteraction = ctx.ui._interaction
	assert_eq(input.remaining(), 0)
	var page: InfoPanelSpec = input.menus[1]
	var navy: TextRef = page.fields[0]["value"]
	assert_eq(String(navy.id), VoyageLogFlow.MESSAGES[837])
	var parts: Array[StringName] = []
	for part: Variant in navy.args:
		var ref: TextRef = part
		parts.append(ref.id)
	assert_eq(
		parts,
		[
			InvestigationText.nation(2).id,
			VoyageLogFlow.FLEET_CLASSES[1],
			VoyageLogFlow.BATTLE_RESULTS[1]
		]
	)
	var pirate: TextRef = page.fields[1]["value"]
	var pirate_class: TextRef = pirate.args[1]
	assert_eq(pirate_class.id, VoyageLogFlow.FLEET_CLASSES[0])
	var unknown: String = page.fields[2]["value"]
	assert_eq(unknown, "")


## ACC-M08-EXPLORE-C39
func test_full_log_drops_oldest_and_new_game_clears() -> void:
	var ctx: FlowContext = display_context(50, [])
	assert_eq(ctx.state.voyage_log.size(), 48)
	assert_eq(ctx.state.voyage_log[0].subject, 2)
	assert_eq(ctx.state.voyage_log[47].subject, 49)
	var world: WorldService = ctx.services.world
	world.initialize_new_game_voyage_log()
	assert_true(ctx.state.voyage_log.is_empty())
