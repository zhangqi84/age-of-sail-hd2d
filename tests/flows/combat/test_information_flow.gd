# 需求：REQ-M10-COMMAND、REQ-M13-INPUT   验收：ACC-M10-COMMAND、ACC-X-RNG-BOUND、ACC-X-STAGED-CANCEL
extends GutTest


## ACC-M10-COMMAND-C22、ACC-M10-COMMAND-C24、ACC-M10-COMMAND-C01
func test_seven_information_branches_return_without_committing_turn() -> void:
	var session: BattleSession = CombatFixture.session([], fail_test)
	var own: int = -1
	for unit: BattleUnit in session.battle.sides[0].units:
		if unit.ship_uid == 2000:
			own = unit.id()
	var answers: Array[Dictionary] = [
		{"expect": "combat.information", "choose": 0},
		{"expect": "combat.information.fleet", "choose": 0, "wait_units": 7},
		{"expect": "combat.information", "choose": 1},
		{"expect": "combat.information.people", "choose": 0},
		{"expect": "combat.information.person", "choose": 0, "wait_units": 7},
		{"expect": "combat.information.people", "cancelled": true},
		{"expect": "combat.information", "choose": 2},
		{"expect": "combat.information.ships", "choose": own},
		{"expect": "combat.information.ship", "choose": 0, "wait_units": 7},
		{"expect": "combat.information.ships", "cancelled": true},
		{"expect": "combat.information", "choose": 3},
		{"expect": "combat.information.fleet", "choose": 0},
		{"expect": "combat.information", "choose": 4},
		{"expect": "combat.information.admiral", "choose": 0, "wait_units": 7},
		{"expect": "combat.information", "choose": 5},
		{"expect": "pick_on_map:combat.information.enemy_ship", "cancelled": true},
		{"expect": "combat.information", "choose": 6},
		{"expect": "combat.information.operations", "choose": 0, "wait_units": 7},
		{"expect": "combat.information", "cancelled": true},
	]
	session.ctx.ui = UiPort.new(ScriptedInteraction.new(answers, fail_test), session.ctx.rng)
	var combat: CombatService = session.services.combat
	combat._battle = session.battle
	var extra: BattleUnit = BattleUnit.new()
	extra.ship_uid = 998
	extra.crew = 1
	extra.durability = 1
	session.battle.sides[0].units.append(extra)
	var actor: BattleUnit = session.battle.sides[0].units[0]
	var before: Dictionary = session.state.to_dict()
	var orders: int = actor.orders
	await InformationFlow.run(session, actor)
	# 只有人物面板停在列表轮询里（1000:ADA7 → 1fea:5BD0），等 7 单位取 7 次 R100；其余面板走 47AB 不取，
	# 包括只有一支敌舰队时的敌方提督（1000:AEBC 人物窗后调 47AB）。
	_assert_only_idle_draws(session, before, 7)
	assert_eq(actor.orders, orders)
	assert_eq(session.battle.round_seq, 0)
	var ui: ScriptedInteraction = session.ctx.ui._interaction
	assert_eq(ui.remaining(), 0)
	assert_true(session.owns())
	for spec: MenuSpec in ui.menus:
		if spec.id == &"combat.information.operations":
			var table: TableMenuSpec = spec
			assert_false(table.cells.is_empty(), "作战一览必须包含合格船行")
			assert_eq(table.options.size(), table.cells.size(), "生产列表以options计行")


## RC-080：本船单位按舰队船槽 fleet_ship_uid 区分时，详情仍按 ship_uid 显示真实船只字段。
func test_own_ship_panel_uses_unit_ship_uid_not_fleet_slot() -> void:
	var session: BattleSession = CombatFixture.session([], fail_test)
	var own: BattleUnit = null
	for unit: BattleUnit in session.battle.sides[0].units:
		if unit.ship_uid == 2000:
			own = unit
	assert_not_null(own)
	if own == null:
		return
	own.fleet_ship_uid = 7001
	var answers: Array[Dictionary] = [
		{"expect": "combat.information", "choose": 2},
		{"expect": "combat.information.ships", "choose": 7001},
		{"expect": "combat.information.ship", "choose": 0},
		{"expect": "combat.information.ships", "cancelled": true},
		{"expect": "combat.information", "cancelled": true},
	]
	session.ctx.ui = UiPort.new(ScriptedInteraction.new(answers, fail_test), session.ctx.rng)
	var combat: CombatService = session.services.combat
	combat._battle = session.battle
	await InformationFlow.run(session, session.battle.sides[0].units[0])
	var ui: ScriptedInteraction = session.ctx.ui._interaction
	assert_eq(ui.remaining(), 0)
	var panel: InfoPanelSpec = null
	for spec: MenuSpec in ui.menus:
		if spec.id == &"combat.information.ship":
			panel = spec
	assert_not_null(panel)
	if panel == null:
		return
	var expected: Dictionary = session.services.fleet.get_ship_info(2000)
	var valid: bool = expected.get("valid", false)
	assert_true(valid)
	var fields: Array = expected.get("fields", [])
	assert_eq(panel.fields.size(), fields.size())
	assert_gt(panel.fields.size(), 1, "不能只剩兜底的入口标题一行")


class MapRecorder:
	extends ScriptedInteraction
	var maps: Array[MapPickSpec] = []

	func pick_on_map(spec: MapPickSpec) -> Choice:
		maps.append(spec)
		return await super.pick_on_map(spec)


## ACC-M10-COMMAND-C26
func test_multiple_enemy_fleets_select_before_panel_and_cancel_to_root() -> void:
	for branch: int in [3, 4]:
		var panel_id: String = (
			"combat.information.person" if branch == 4 else "combat.information.fleet"
		)
		var answers: Array[Dictionary] = [
			{"expect": "combat.information", "choose": branch},
			{"expect": "combat.information.fleets", "cancelled": true},
			{"expect": "combat.information", "choose": branch},
			{"expect": "combat.information.fleets", "choose": 2},
			{"expect": panel_id, "choose": 0, "wait_units": 7},
			{"expect": "combat.information.fleets", "cancelled": true},
			{"expect": "combat.information", "cancelled": true}
		]
		var session: BattleSession = CombatFixture.session(answers, fail_test)
		var combat: CombatService = session.services.combat
		combat._battle = session.battle
		var second: Fleet = Fleet.from_dict(session.state.fleets[-1].to_dict())
		second.uid = session.state.alloc_uid()
		second.admiral_id = 7
		session.state.fleets.append(second)
		var side: BattleSide = session.battle.sides[2]
		side.fleet_uid = second.uid
		side.admiral_id = second.admiral_id
		var before: Dictionary = session.state.to_dict()
		await InformationFlow.run(session)
		var ui: ScriptedInteraction = session.ctx.ui._interaction
		assert_eq(ui.remaining(), 0)
		_assert_only_idle_draws(session, before, 7 if branch == 4 else 0)
		assert_eq(ui.menus.size(), answers.size())
		assert_eq(ui.menus[2].id, &"combat.information", "取消舰队列表返回情报根菜单")
		var picker: MenuSpec = ui.menus[1]
		var values: Array[int] = []
		for option: MenuOption in picker.options:
			values.append(option.value)
		assert_eq(values, [1, 2])
		var shown: InfoPanelSpec = ui.menus[4]
		var title: TextRef = InformationText.person_name(session.state.person(second.admiral_id))
		assert_eq(shown.title.id, title.id, "面板绑定选中舰队的提督")
		assert_eq(session.battle.round_seq, 0)


## ACC-M10-COMMAND-C27
func test_enemy_ship_picker_filters_candidates_and_opens_selected_panel() -> void:
	var session: BattleSession = CombatFixture.session([], fail_test)
	var combat: CombatService = session.services.combat
	combat._battle = session.battle
	var enemy: BattleUnit = session.battle.sides[1].units[0]
	for mode: int in 3:
		var excluded: BattleUnit = BattleUnit.new()
		excluded.ship_uid = 9000 + mode
		excluded.side = 1
		excluded.crew = 1
		excluded.durability = 1
		excluded.position = enemy.position
		if mode == 0:
			excluded.position = session.battle.viewport.end
		elif mode == 1:
			excluded.orders = 0x40
		else:
			excluded.durability = 0
		session.battle.sides[1].units.append(excluded)
	var answers: Array[Dictionary] = [
		{"expect": "combat.information", "choose": 5},
		{"expect": "pick_on_map:combat.information.enemy_ship", "choose": enemy.id()},
		{"expect": "combat.information.enemy_ship_panel", "choose": 0, "wait_units": 7},
		{"expect": "pick_on_map:combat.information.enemy_ship", "cancelled": true},
		{"expect": "combat.information", "cancelled": true}
	]
	var ui: MapRecorder = MapRecorder.new(answers, fail_test)
	session.ctx.ui = UiPort.new(ui, session.state.rng)
	var before: Dictionary = session.state.to_dict()
	var orders: int = enemy.orders
	await InformationFlow.run(session)
	assert_eq(ui.remaining(), 0)
	assert_eq(ui.maps.size(), 2)
	for spec: MapPickSpec in ui.maps:
		assert_eq(spec.options.size(), 1)
		assert_eq(spec.options[0].value, enemy.id())
	var panel: InfoPanelSpec = ui.menus[1]
	assert_eq(panel.id, &"combat.information.enemy_ship_panel")
	assert_eq(panel.fields.size(), 5, "他船面板为提督和原码四项船况")
	var durability: TextRef = panel.fields[1]["value"]
	var current: int = durability.args[1]
	var maximum: int = durability.args[2]
	assert_eq(current, enemy.durability)
	assert_eq(maximum, enemy.max_durability)
	assert_eq(enemy.orders, orders)
	assert_eq(session.state.to_dict(), before)
	assert_eq(session.battle.round_seq, 0)


## ACC-M10-COMMAND-C28
func test_missing_world_reports_once_and_keeps_item_command_in_same_turn() -> void:
	var answers: Array[Dictionary] = [
		{"expect": "battle_input:combat.command", "action": "item"},
		{"expect": "battle_input:combat.command", "action": "item"},
		{"expect": "battle_input:combat.command", "action": "wait"},
		{"expect": "confirm:dos-zh:MESSAGE.DAT:byte:0000578E", "choose": 1}
	]
	var session: BattleSession = CombatFixture.session(answers, fail_test)
	session.services.world = null
	session.state.party.item_ids[0] = 52
	var actor: BattleUnit = session.battle.sides[0].units[0]
	var before: Dictionary = session.state.to_dict()
	var orders: int = actor.orders
	Diagnostics.clear()
	await PlayerTurnFlow.run(session, actor)
	var count: int = 0
	for issue: Dictionary in Diagnostics.history():
		if issue["code"] == &"combat.item_world_unwired":
			count += 1
	assert_eq(count, 1, "两次道具入口只记录一次缺world诊断")
	var ui: ScriptedInteraction = session.ctx.ui._interaction
	assert_eq(ui.remaining(), 0)
	assert_eq(actor.orders, orders)
	assert_eq(session.state.to_dict(), before)


class RebindInteraction:
	extends ScriptedInteraction
	var session: BattleSession
	var replacement: GameState

	func choose(menu: MenuSpec) -> Choice:
		if menu.id == &"combat.information" and replacement != null:
			session.ctx.state = replacement
			return Choice.answer(6)
		return await super.choose(menu)


## ACC-X-STAGED-CANCEL-C04
func test_parent_command_loop_information_cancel_keeps_marks_turn_time_and_menu_waits() -> void:
	var session: BattleSession = CombatFixture.session(
		[
			{"expect": "battle_input:combat.command", "action": "information"},
			{"expect": "combat.information", "choose": 0},
			{"expect": "combat.information.fleet", "choose": 0, "wait_units": 2},
			{"expect": "combat.information", "cancelled": true, "wait_units": 1},
			{"expect": "battle_input:combat.command", "action": "wait"},
			{"expect": "confirm:dos-zh:MESSAGE.DAT:byte:0000578E", "choose": 1}
		],
		fail_test
	)
	var combat: CombatService = session.services.combat
	combat._battle = session.battle
	var rng: TestSequenceRng = TestSequenceRng.new([])
	session.ctx.rng.main = rng
	var actor: BattleUnit = session.battle.sides[0].units[0]
	var marks: Array[int] = []
	for side: BattleSide in session.battle.sides:
		for unit: BattleUnit in side.units:
			marks.append(unit.orders)
	var before: Dictionary = session.state.to_dict()
	await PlayerTurnFlow.run(session, actor)
	var after: Array[int] = []
	for side: BattleSide in session.battle.sides:
		for unit: BattleUnit in side.units:
			after.append(unit.orders)
	assert_eq(after, marks, "情报取消不改任一船战斗标记")
	assert_eq(session.state.to_dict(), before, "完整状态含日历不变")
	assert_eq(session.battle.round_seq, 0)
	assert_eq(rng.bounds, [100], "取消的菜单等待照常消费，面板等待不消费")
	assert_eq((session.ctx.ui._interaction as ScriptedInteraction).remaining(), 0)


## ACC-X-STAGED-CANCEL-C05
func test_rebind_during_information_wait_stops_without_writing_new_session() -> void:
	var session: BattleSession = CombatFixture.session([], fail_test)
	var input: RebindInteraction = RebindInteraction.new(
		[{"expect": "battle_input:combat.command", "action": "information"}], fail_test
	)
	input.session = session
	input.replacement = GameState.from_dict(session.state.to_dict())
	session.ctx.ui = UiPort.new(input, session.ctx.rng)
	var actor: BattleUnit = session.battle.sides[0].units[0]
	var orders: int = actor.orders
	var fresh: Dictionary = input.replacement.to_dict()
	await PlayerTurnFlow.run(session, actor)
	input.session = null
	assert_false(session.owns())
	assert_eq(session.result.kind, FlowResult.Kind.LOAD_REQUESTED)
	assert_eq(input.replacement.to_dict(), fresh, "新会话不被旧情报写入")
	assert_eq(actor.orders, orders)
	assert_eq(input.remaining(), 0)


## 情报不写业务状态；主域随机只按已核面板的等待单位前进（docs/research/input-wait-rng.md §5）。
func _assert_only_idle_draws(session: BattleSession, before: Dictionary, draws: int) -> void:
	var after: Dictionary = session.state.to_dict()
	var seeds: Dictionary = before["rng"]
	var seed: int = seeds["main"]
	var reference: GameRng = GameRng.create_main(seed)
	reference.idle_draws(draws)
	var now: Dictionary = after["rng"]
	var main: int = now["main"]
	assert_eq(main, reference.seed_state)
	after.erase("rng")
	var expected: Dictionary = before.duplicate(true)
	expected.erase("rng")
	assert_eq(after, expected)
