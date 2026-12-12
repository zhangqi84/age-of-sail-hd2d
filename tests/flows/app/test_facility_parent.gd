# 需求：REQ-M06-SERVICE   验收：ACC-M06-SERVICE、ACC-X-STAGED-CANCEL
extends GutTest


class CommandProbe:
	extends EconomyService
	var calls: Array[StringName] = []
	var answer: FlowResult = FlowResult.make(FlowResult.Kind.OK, 7)
	var close_yard: bool = false
	var reload: bool = false

	func run_facility_command(
		ctx: FlowContext, _facility: StringName, command: StringName, _port: int
	) -> FlowResult:
		calls.append(command)
		if close_yard:
			expel_from_shipyard()
		if reload:
			ctx.state = GameState.from_dict(ctx.state.to_dict())
		return answer


func _session(answers: Array[Dictionary]) -> GameSession:
	var session: GameSession = GameSession.new(
		GameData.load_from(SyntheticData.write_package()),
		ScriptedInteraction.new(answers, fail_test),
		EventBus.new()
	)
	assert_true(session.reset_title())
	session.ctx.services.economy = CommandProbe.new(session.ctx.state, session.data, session.events)
	return session


## ACC-M06-DISPATCH-C01
func test_each_parent_cancel_and_ordinary_return_protocol() -> void:
	for facility: StringName in FacilityMenuFlow.COMMANDS:
		var answers: Array[Dictionary] = []
		if facility == &"palace":
			# 缺口 #4：王宫先单独说问候（平民受邀 576），确认后再出菜单。
			answers.append({"expect": "show_text:dos-zh:MESSAGE.DAT:byte:0000401A"})
		answers.append({"expect": "facility." + facility, "choose": 0})
		if facility not in [&"harbor", &"supply_port"]:
			answers.append({"expect": "facility." + facility, "choose": 255})
		if facility == &"bank":
			answers.append({"expect": "show_text:ui:facility.bank.farewell"})
		if facility == &"church":
			answers.append({"expect": "show_text:dos-zh:MESSAGE.DAT:byte:000011B3"})
		var session: GameSession = _session(answers)
		var probe: CommandProbe = session.ctx.services.economy
		var result: FlowResult = await FacilityMenuFlow.run(session.ctx, facility, 0)
		assert_eq(probe.calls.size(), 1, facility)
		assert_eq(result.value, 7 if facility in [&"harbor", &"supply_port"] else 0, facility)
		assert_eq((session.interaction as ScriptedInteraction).remaining(), 0, facility)


## ACC-M06-DISPATCH-C04
func test_chinese_lodge_third_selector_exits_but_first_loops() -> void:
	var session: GameSession = _session(
		[{"expect": "facility.lodge", "choose": 0}, {"expect": "facility.lodge", "choose": 2}]
	)
	var probe: CommandProbe = session.ctx.services.economy
	var result: FlowResult = await FacilityMenuFlow.run(session.ctx, &"lodge", 0)
	assert_eq(probe.calls, [&"gossip", &"check_in"])
	assert_eq(result.value, 7)


## ACC-M06-DISPATCH-C05
func test_shipyard_expel_and_fortune_insufficient_leave_without_extra_menu() -> void:
	for facility: StringName in [&"shipyard", &"fortune"]:
		var session: GameSession = _session([{"expect": "facility." + facility, "choose": 0}])
		var probe: CommandProbe = session.ctx.services.economy
		probe.close_yard = facility == &"shipyard"
		probe.answer.data["leave_facility"] = true
		await FacilityMenuFlow.run(session.ctx, facility, 0)
		assert_eq(probe.calls.size(), 1)
		assert_eq((session.interaction as ScriptedInteraction).remaining(), 0)


## ACC-M06-DISPATCH-C08
func test_opening_edges_and_chinese_relation_random_order() -> void:
	assert_false(PortFlow.is_open(0, 11))
	assert_true(PortFlow.is_open(0, 12))
	assert_false(PortFlow.is_open(0, 60))
	assert_true(PortFlow.is_open(1, 11))
	assert_false(PortFlow.is_open(1, 12))
	assert_true(PortFlow.is_open(9, 8))
	assert_false(PortFlow.is_open(9, 9))
	assert_true(PortFlow.is_open(11, 48))
	var session: GameSession = _session([])
	var location: PortLocation = NationDomain.location(session.ctx.state, 0)
	var fame: HeroFame = NationDomain.fame(session.ctx.state)
	location.nation_id = 0
	fame.relations[0] = 80
	session.ctx.rng.main.set_trace(true)
	assert_true(await PortFlow.allowed(session.ctx, 0, 0))
	assert_true(await PortFlow.allowed(session.ctx, 0, 3))
	assert_eq(session.ctx.rng.main.trace().size(), 0)


func test_game_flow_quit_is_distinct_from_return_to_title() -> void:
	var session: GameSession = _session(
		[
			{"expect": "app.title", "choose": 3},
			{"expect": "confirm:ui:title.quit_confirm", "choose": 1}
		]
	)
	var result: FlowResult = await GameFlow.run(session)
	assert_eq(result.value, 0x80)
	assert_eq(session.phase, GameFlow.Phase.QUIT)


## ACC-M06-DISPATCH-C06
func test_disabled_ship_commands_do_not_dispatch_or_draw_rng() -> void:
	var session: GameSession = _session(
		[{"expect": "facility.market", "choose": 0}, {"expect": "facility.market", "choose": 255}]
	)
	for ship: FleetShip in session.ctx.state.player_fleet().ships:
		ship.activity = 0
	var seed: int = session.ctx.rng.main.seed_state
	await FacilityMenuFlow.run(session.ctx, &"market", 0)
	var probe: CommandProbe = session.ctx.services.economy
	assert_true(probe.calls.is_empty())
	assert_eq(session.ctx.rng.main.seed_state, seed)
	var input: ScriptedInteraction = session.interaction
	assert_false(input.menus[0].options[0].enabled)
	assert_false(input.menus[0].options[1].enabled)
	assert_eq(input.remaining(), 0)


## ACC-M06-DISPATCH-C07
func test_capital_moor_and_lodge_info_masks_are_complementary() -> void:
	var session: GameSession = _session([])
	for nation: NationState in session.ctx.state.nations:
		if nation.id >= 6:
			continue
		assert_true(
			FacilityMenuFlow.command_enabled(
				session.ctx, &"harbor", &"moor", nation.capital_port_id
			)
		)
		assert_false(
			FacilityMenuFlow.command_enabled(
				session.ctx, &"lodge", &"port_info", nation.capital_port_id
			)
		)
	assert_false(FacilityMenuFlow.command_enabled(session.ctx, &"harbor", &"moor", -99))
	assert_true(FacilityMenuFlow.command_enabled(session.ctx, &"lodge", &"port_info", -99))


## ACC-M06-DISPATCH-C02
func test_dispatch_table_counts_and_labels_follow_research_index() -> void:
	# 研究 dos-v2/command-contract-index.json：40个普通命令按中文菜单位置排列，
	# 补给港3个变体（menu_id 57）另列；值为 chinese_text_id 的 MENU.DAT 字节偏移。
	var research: Dictionary = {
		&"market": [0x10F, 0x118, 0x121, 0x12A],
		&"pub": [0x204, 0x20D, 0x216, 0x21F, 0x22C, 0x235],
		&"shipyard": [0x2E7, 0x2EE, 0x2F5, 0x2FC, 0x303, 0x30A],
		&"harbor": [0x15C, 0x163, 0x16A],
		&"lodge": [0xDE, 0xEB, 0xF6],
		&"palace": [0x23C, 0x245, 0x24E, 0x257],
		&"guild": [0x9A, 0xA3],
		&"bank": [0x7C, 0x83, 0x8A, 0x91],
		&"item_shop": [0xFF, 0x106],
		&"church": [0x135, 0x13C],
		&"fortune": [0x269, 0x270, 0x277, 0x27E],
		&"supply_port": [0x92D, 0x934, 0x93B],
	}
	var catalog: Dictionary = JSON.parse_string(
		PackFiles.read_text("res://content/text/ui/zh_hans.json")
	)
	var entries: Dictionary = catalog.get("entries", catalog)
	var ordinary: int = 0
	assert_eq(FacilityMenuFlow.COMMANDS.size(), research.size())
	for facility: StringName in research:
		var commands: Array = FacilityMenuFlow.COMMANDS[facility]
		var offsets: Array = research[facility]
		assert_eq(commands.size(), offsets.size(), facility)
		if facility != &"supply_port":
			ordinary += commands.size()
			assert_true(FacilityMenuFlow.BUILDINGS.has(facility), facility)
		for index: int in commands.size():
			var key: String = "ui:facility.%s.%s" % [facility, commands[index]]
			var entry: Dictionary = entries.get(key, {})
			var expected: int = offsets[index]
			var actual: String = entry.get("text_id", "")
			assert_eq(actual, "dos-zh:MENU.DAT:byte:%08X" % expected, key)
	assert_eq(ordinary, 40, "普通设施命令共40个，补给港3个变体不计入")
	assert_eq(FacilityMenuFlow.BUILDINGS.size(), 12, "12个设施根")
	assert_eq(FacilityMenuFlow.BUILDINGS[7], &"scholar", "建筑7由居民类别分派，不冒用经济命令")


## ACC-M06-DISPATCH-C03
func test_unknown_command_is_diagnosed_and_cancelled_without_writes_or_rng() -> void:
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
	var rng: TestSequenceRng = TestSequenceRng.new([])
	ctx.rng.main = rng
	var before: Dictionary = state.to_dict()
	Diagnostics.clear()
	for pair: Array in [[&"market", &"unknown"], [&"residence", &"train"]]:
		var facility: StringName = pair[0]
		var command: StringName = pair[1]
		var result: FlowResult = await EconomyCommands.run(ctx, facility, command, 0)
		assert_eq(result.kind, FlowResult.Kind.CANCELLED)
	var count: int = 0
	for issue: Dictionary in Diagnostics.history():
		if issue["code"] == &"economy.command_not_implemented":
			count += 1
	assert_eq(count, 2)
	assert_eq(state.to_dict(), before)
	assert_eq(rng.bounds, [])


## ACC-M06-DISPATCH-C09
func test_parent_menus_and_dispatched_commands_never_advance_calendar() -> void:
	for facility: StringName in FacilityMenuFlow.COMMANDS:
		var answers: Array[Dictionary] = []
		if facility == &"palace":
			# 缺口 #4：王宫先单独说问候（平民受邀 576），确认后再出菜单。
			answers.append({"expect": "show_text:dos-zh:MESSAGE.DAT:byte:0000401A"})
		answers.append({"expect": "facility." + facility, "choose": 0})
		if facility not in [&"harbor", &"supply_port"]:
			answers.append({"expect": "facility." + facility, "choose": 255})
		if facility == &"bank":
			answers.append({"expect": "show_text:ui:facility.bank.farewell"})
		if facility == &"church":
			answers.append({"expect": "show_text:dos-zh:MESSAGE.DAT:byte:000011B3"})
		var session: GameSession = _session(answers)
		var clock: Dictionary = session.ctx.state.calendar.to_dict()
		await FacilityMenuFlow.run(session.ctx, facility, 0)
		assert_eq(session.ctx.state.calendar.to_dict(), clock, facility)


## ACC-M06-DISPATCH-C10
func test_shipyard_expulsion_survives_save_until_daily_reset() -> void:
	var session: GameSession = _session([])
	session.ctx.services.economy.expel_from_shipyard()
	var loaded: GameState = GameState.from_dict(session.ctx.state.to_dict())
	var economy: CommandProbe = CommandProbe.new(loaded, session.data, session.events)
	assert_false(economy.can_enter_shipyard())
	session.ctx.state = loaded
	session.ctx.services.economy = economy
	var result: FlowResult = await FacilityMenuFlow.run(session.ctx, &"shipyard", 0)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_true(economy.calls.is_empty())
	assert_eq((session.interaction as ScriptedInteraction).remaining(), 0)
	economy.clear_daily_flags()
	assert_true(economy.can_enter_shipyard())


## ACC-M06-DISPATCH-C11
func test_load_during_command_unwinds_parent_without_another_menu() -> void:
	for facility: StringName in [&"market", &"harbor", &"lodge"]:
		var session: GameSession = _session([{"expect": "facility." + facility, "choose": 0}])
		var probe: CommandProbe = session.ctx.services.economy
		probe.reload = true
		var old: GameState = session.ctx.state
		var result: FlowResult = await FacilityMenuFlow.run(session.ctx, facility, 0)
		assert_eq(result.kind, FlowResult.Kind.LOAD_REQUESTED, facility)
		assert_ne(session.ctx.state, old)
		assert_eq(probe.calls.size(), 1)
		assert_eq((session.interaction as ScriptedInteraction).remaining(), 0, facility)
