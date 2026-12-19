# 需求：REQ-M10-COMMAND   验收：ACC-M10-COMMAND
# M3收尾G组：情报bit20/40、作战一览状态列全组合、面板诊断、道具成功后回同船与回合接缝。
# 期望按 docs/validation/m5-a-research.md T6（1039C/10458/102BC、101FE/1023E）手算。
extends GutTest


func _codes() -> Array[StringName]:
	var codes: Array[StringName] = []
	for record: Dictionary in Diagnostics.history():
		var code: StringName = record.code
		codes.append(code)
	return codes


func _unit(uid: int, crew: int, durability: int, orders: int, position: Vector2i) -> BattleUnit:
	var unit: BattleUnit = BattleUnit.new()
	unit.ship_uid = uid
	unit.crew = crew
	unit.durability = durability
	unit.orders = orders
	unit.position = position
	return unit


func _service(session: BattleSession) -> CombatService:
	var combat: CombatService = session.services.combat
	combat._battle = session.battle
	return combat


## ACC-M10-COMMAND-C02
func test_information_items_five_and_six_cover_every_enable_branch() -> void:
	var empty: CombatService = CombatService.new()
	for index: int in range(-1, 8):
		assert_false(empty.is_information_enabled(index, 1), "无战斗%d" % index)
	var session: BattleSession = CombatFixture.session([], fail_test)
	var combat: CombatService = _service(session)
	var enemy: BattleUnit = session.battle.sides[1].units[0]
	var head: BattleUnit = session.battle.sides[0].units[0]
	for index: int in 5:
		assert_true(combat.is_information_enabled(index, head.id()))
	assert_false(combat.is_information_enabled(7, head.id()))
	assert_false(combat.is_information_enabled(-1, head.ship_uid))
	# 第5项：需视窗内、未离脱、耐久非0且可行动（船员非0）的敌船。
	assert_true(combat.is_information_enabled(5, head.id()))
	var inside: Vector2i = enemy.position
	for change: Array in [
		["crew", 0], ["durability", 0], ["orders", 0x62], ["position", Vector2i(0, 0)]
	]:
		var key: String = change[0]
		var old: Variant = enemy.get(key)
		enemy.set(key, change[1])
		assert_false(combat.is_information_enabled(5, head.id()), key)
		enemy.set(key, old)
	assert_eq(enemy.position, inside)
	# 第6项：从当前船之后的己方节点找可行动单位，不回头、不计当前船。
	assert_false(combat.is_information_enabled(6, head.id()))
	var second: BattleUnit = _unit(501, 1, 1, 0x20, head.position + Vector2i(0, 1))
	var third: BattleUnit = _unit(502, 1, 1, 0x20, head.position + Vector2i(0, 2))
	session.battle.sides[0].units.append_array([second, third])
	assert_true(combat.is_information_enabled(6, head.id()))
	assert_true(combat.is_information_enabled(6, second.id()))
	assert_false(combat.is_information_enabled(6, third.id()))
	assert_false(combat.is_information_enabled(6, -1))
	assert_false(combat.is_information_enabled(6, 99999))
	for change: Array in [["crew", 0], ["durability", 0], ["orders", 0x60]]:
		var key: String = change[0]
		var old: Variant = third.get(key)
		third.set(key, change[1])
		assert_false(combat.is_information_enabled(6, second.id()), key)
		third.set(key, old)
	# 视窗外的后继仍算（bit40不查视窗）。
	third.position = Vector2i(0, 0)
	assert_true(combat.is_information_enabled(6, second.id()))


func _expected_status(orders: int, target: BattleUnit) -> Array[int]:
	var ids: Array[int] = []
	ids.append(0x46026 if orders & 8 else (0x4602c if orders & 4 else 0x46032))
	ids.append(0x46038 if orders & 1 else 0x4603e)
	ids.append(0x46044 if orders & 2 else 0x4604a)
	ids.append(0x46050 if orders & 0x10 else 0x46058)
	if orders & 0x80:
		if target != null:
			ids.append(0x46060 if target.role & 0x80 else 0x46063)
			if target.ordinal < 10:
				ids.append(0x46066)
	else:
		ids.append(0x46069)
	return ids


## ACC-M10-COMMAND-C03
func test_operation_status_column_for_every_order_byte_and_target_shape() -> void:
	var serials: Array[int] = [
		0x3d600, 0x3d605, 0x3d60c, 0x3d613, 0x3d61a, 0x3d621, 0x3d628, 0x3d62f, 0x3d636, 0x3d63d
	]
	var targets: Array = [null]
	for role: int in [0, 0x40, 0x80, 0xc0]:
		for ordinal: int in [0, 9, 10]:
			var target: BattleUnit = BattleUnit.new()
			target.role = role
			target.ordinal = ordinal
			targets.append(target)
	for orders: int in 256:
		for raw: Variant in targets:
			var target: BattleUnit = raw
			Diagnostics.clear()
			var refs: Array[TextRef] = InformationPanelRules.status(
				{"flagship": false, "orders": orders, "target": target}
			)
			var ids: Array[int] = []
			for ref: TextRef in refs:
				ids.append(String(ref.id).get_slice(":", 3).hex_to_int())
			assert_eq(ids, _expected_status(orders, target), "orders%02X" % orders)
			if orders & 0x80 and target != null and target.ordinal < 10:
				var serial: TextRef = refs[-1].args[0]
				assert_eq(String(serial.id).get_slice(":", 3).hex_to_int(), serials[target.ordinal])
			if orders & 0x80 and target == null:
				assert_has(_codes(), &"combat.information_target_missing")
			if orders & 0x80 and target != null and target.ordinal >= 10:
				assert_has(_codes(), &"combat.information_serial_unresearched")
	var flagship: Array[TextRef] = InformationPanelRules.status(
		{"flagship": true, "orders": 0xff, "target": null}
	)
	assert_eq(flagship.size(), 1)
	assert_eq(flagship[0].id, &"dos-zh:MAIN.EXE:byte:00046081")


## ACC-M10-COMMAND-C03
func test_operation_rows_follow_player_chain_and_serial_is_ordinal_plus_one() -> void:
	var session: BattleSession = CombatFixture.session([], fail_test)
	var combat: CombatService = _service(session)
	var head: BattleUnit = session.battle.sides[0].units[0]
	var left: BattleUnit = _unit(601, 1, 1, 0x60, head.position)
	left.ordinal = 1
	var escort: BattleUnit = _unit(602, 1, 1, 0xa0, head.position)
	escort.ordinal = 2
	escort.target_uid = session.battle.sides[1].units[0].id()
	session.battle.sides[0].units.append_array([left, escort])
	var rows: Array[Dictionary] = combat.list_operation_rows()
	assert_eq(rows.size(), 2)
	var first: BattleUnit = rows[0]["unit"]
	var last: BattleUnit = rows[1]["unit"]
	assert_eq(first, head)
	assert_eq(last, escort)
	var serial: int = rows[1]["serial"]
	assert_eq(serial, 3)
	var flagship: bool = rows[0]["flagship"]
	assert_true(flagship)
	var target: BattleUnit = rows[1]["target"]
	assert_eq(target, session.battle.sides[1].units[0])


class NoPanelFleet:
	extends FleetService

	func build_information_panel(_kind: StringName, _info: Dictionary) -> InfoPanelSpec:
		return null


## ACC-M10-COMMAND-C04
func test_unresearched_panel_reports_once_per_kind_and_stays_read_only() -> void:
	var session: BattleSession = CombatFixture.session(
		[
			{"expect": "combat.information", "choose": 0},
			{"expect": "combat.information.fleet", "choose": 0},
			{"expect": "combat.information", "choose": 0},
			{"expect": "combat.information.fleet", "choose": 0},
			{"expect": "combat.information", "choose": 3},
			{"expect": "combat.information.fleet", "choose": 0},
			{"expect": "combat.information", "choose": 4},
			{"expect": "combat.information.admiral", "choose": 0},
			{"expect": "combat.information", "cancelled": true}
		],
		fail_test
	)
	_service(session)
	session.services.fleet = NoPanelFleet.new(session.state, session.ctx.data, session.ctx.events)
	session.ctx.rng.main.set_trace(true)
	var before: Dictionary = session.state.to_dict()
	Diagnostics.clear()
	await InformationFlow.run(session, session.battle.sides[0].units[0])
	var kinds: Array[StringName] = []
	for record: Dictionary in Diagnostics.history():
		if record.code == &"combat.information_panel_unresearched":
			var kind: StringName = record.data.kind
			kinds.append(kind)
	assert_eq(kinds, [&"combat.information.fleet", &"combat.information.admiral"])
	var ui: ScriptedInteraction = session.ctx.ui._interaction
	for spec: MenuSpec in ui.menus:
		if spec is InfoPanelSpec:
			var panel: InfoPanelSpec = spec
			assert_eq(panel.fields.size(), 1)
	assert_eq(ui.remaining(), 0)
	assert_eq(session.state.to_dict(), before)
	assert_eq(session.ctx.rng.main.trace().size(), 0)


## ACC-M10-COMMAND-C04
func test_information_without_services_reports_once_and_opens_nothing() -> void:
	var session: BattleSession = CombatFixture.session([], fail_test)
	session.services.combat = null
	Diagnostics.clear()
	await InformationFlow.run(session)
	await InformationFlow.run(session)
	assert_eq(_codes().count(&"combat.information_service_unwired"), 1)
	var ui: ScriptedInteraction = session.ctx.ui._interaction
	assert_eq(ui.menus.size(), 0)


## ACC-M10-COMMAND-C05
func test_successful_battle_item_use_returns_to_same_ship_command() -> void:
	var session: BattleSession = CombatFixture.session(
		[
			{"expect": "battle_input:combat.command", "action": "item"},
			{"expect": "item.pick", "choose": 0},
			{"expect": "item.action", "choose": 1},
			{"expect": "show_text:dos-zh:MAIN.EXE:byte:000484DC"},
			{"expect": "item.pick", "cancelled": true},
			{"expect": "battle_input:combat.command", "action": "wait"},
			{"expect": "confirm:" + String(CombatText.message(775).id), "choose": 1}
		],
		fail_test
	)
	var rows: Array = session.ctx.data.rows_for_test(&"items")
	var row: Dictionary = rows[41]
	row["category"] = 9
	session.state.party.item_ids.assign([41])
	session.state.voyage.rats = true
	var unit: BattleUnit = session.battle.sides[0].units[0]
	var before: Array[int] = [unit.orders, unit.crew, unit.durability, unit.ammunition]
	var rng: TestSequenceRng = TestSequenceRng.new([])
	session.ctx.rng.main = rng
	await PlayerTurnFlow.run(session, unit)
	assert_false(session.state.voyage.rats)
	assert_eq(session.state.party.item_ids, [-1])
	assert_eq([unit.orders, unit.crew, unit.durability, unit.ammunition], before)
	assert_eq(rng.bounds.size(), 0)
	var ui: ScriptedInteraction = session.ctx.ui._interaction
	assert_eq(ui.remaining(), 0)
	assert_true(session.owns())


## ACC-M10-COMMAND-C34
func test_round_without_calendar_cancels_after_first_slot_without_ticking() -> void:
	var session: BattleSession = CombatFixture.session([], fail_test)
	session.battle.sides[0].is_player = false  # 两侧都由AI走，避免玩家输入。
	session.services.calendar = null
	var tick: int = session.state.calendar.tick
	Diagnostics.clear()
	var code: int = await BattleRoundFlow.run(session)
	assert_eq(code, 8)
	assert_eq(session.result.kind, FlowResult.Kind.CANCELLED)
	assert_eq(_codes().count(&"combat.calendar_unwired"), 1)
	assert_eq(session.state.calendar.tick, tick)
	assert_eq(session.battle.round_seq, 0)


func test_retreat_hint_excludes_land_and_does_not_change_map() -> void:
	var session: BattleSession = CombatFixture.session([], fail_test)
	var battle: BattleState = session.battle
	var unit: BattleUnit = battle.sides[0].units[0]
	unit.position = Vector2i(50, 3)
	battle.map.tiles.fill(1)
	for y: int in BattleMap.HEIGHT:
		battle.map.tiles[AiScores.index(Vector2i(51, y))] = 0x84
	var before: PackedByteArray = battle.map.tiles.duplicate()
	var retreat: MenuOption = CommandRules.options(battle, unit, battle.viewport, false)[7]
	assert_false(retreat.enabled)
	var args: Array = retreat.hint[1].args
	var nearest: TextRef = args[0]
	var distance: int = args[1]
	var closed: TextRef = args[2]
	assert_eq(nearest.id, &"ui:sea.gauge.dir_0")
	assert_eq(distance, 3)
	assert_eq(closed.id, &"ui:sea.gauge.dir_2")
	assert_eq(before, battle.map.tiles)
	unit.position.y = 0
	assert_true(CommandRules.options(battle, unit, battle.viewport, false)[7].hint.is_empty())


func test_retreat_hint_separates_closed_edges_in_both_locales() -> void:
	var map: BattleMap = BattleMap.new()
	map.tiles.fill(0x84)
	map.tiles[AiScores.index(Vector2i(0, 10))] = 1
	var text: TextService = TextService.load_from("res://content/text")
	for count: int in [3, 2]:
		if count == 2:
			map.tiles[AiScores.index(Vector2i(10, 47))] = 1
		var line: TextRef = CommandRules.retreat_hint(map, Vector2i(5, 10))[1]
		text.set_locale(&"zh_Hans")
		assert_string_contains(text.plain(line), "北、东、南侧" if count == 3 else "北、东侧")
		text.set_locale(&"zh_Hant")
		assert_string_contains(text.plain(line), "北、東、南側" if count == 3 else "北、東側")


func test_battle_defeat_distinguishes_duel_crew_and_hull() -> void:
	var battle: BattleState = BattleState.new()
	var ship: BattleUnit = BattleUnit.new()
	battle.sides[2].is_player = true
	battle.sides[2].units.append(ship)
	assert_eq(OutcomeFlow.defeat_reason(battle, 7), &"battle_duel")
	assert_eq(OutcomeFlow.defeat_reason(battle, 5), &"battle_sunk")
	ship.durability = 1
	assert_eq(OutcomeFlow.defeat_reason(battle, 5), &"battle_crew")
