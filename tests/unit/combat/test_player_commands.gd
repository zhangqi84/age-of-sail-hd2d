# 需求：REQ-M10-COMMAND   验收：ACC-M10-COMMAND
extends GutTest


## ACC-M10-COMMAND-C33
func test_root_cancel_disabled_retreat_and_rejected_wait_return_to_menu() -> void:
	var session: BattleSession = CombatFixture.session(
		[
			{"expect": "battle_input:combat.command", "cancelled": true},
			{"expect": "battle_input:combat.command", "action": "retreat"},
			{"expect": "battle_input:combat.command", "action": "wait"},
			{"expect": "confirm:dos-zh:MESSAGE.DAT:byte:0000578E", "choose": 0},
			{"expect": "battle_input:combat.command", "action": "wait"},
			{"expect": "confirm:dos-zh:MESSAGE.DAT:byte:0000578E", "choose": 1}
		],
		fail_test
	)
	var unit: BattleUnit = session.battle.sides[0].units[0]
	await PlayerTurnFlow.run(session, unit)
	assert_eq(unit.orders, 0x22)
	assert_eq(session.state.calendar.tick, 20)
	assert_true(session.owns())


## ACC-M10-COMMAND-C32
func test_move_and_rotation_cancel_do_not_end_turn() -> void:
	var session: BattleSession = CombatFixture.session(
		[
			{"expect": "battle_input:combat.command", "action": "move"},
			{"expect": "battle_input:combat.move", "cancelled": true},
			{"expect": "battle_input:combat.turn", "cancelled": true},
			{"expect": "battle_input:combat.command", "action": "wait"},
			{"expect": "confirm:dos-zh:MESSAGE.DAT:byte:0000578E", "choose": 1}
		],
		fail_test
	)
	var unit: BattleUnit = session.battle.sides[0].units[0]
	await PlayerTurnFlow.run(session, unit)
	assert_eq(unit.position, Vector2i(20, 24))
	assert_eq(unit.direction, 0)


## ACC-M10-COMMAND-C32
func test_move_commit_then_attack_cancel_still_ends_turn() -> void:
	var session: BattleSession = CombatFixture.session(
		[
			{"expect": "battle_input:combat.command", "action": "move"},
			{"expect": "battle_input:combat.move", "action": "step", "choose": 0},
			{"expect": "battle_input:combat.move", "action": "commit"},
			{"expect": "confirm:dos-zh:MESSAGE.DAT:byte:0000571B", "choose": 1},
			{"expect": "pick_on_map:combat.attack", "cancelled": true}
		],
		fail_test
	)
	var unit: BattleUnit = session.battle.sides[0].units[0]
	await PlayerTurnFlow.run(session, unit)
	assert_eq(unit.position, Vector2i(20, 23))
	assert_eq(session.battle.viewport.position, Vector2i(14, 17))
	assert_eq(unit.ammunition, 10)


## ACC-M10-COMMAND-C35
func test_signal_propagates_on_exit_and_order_target_cancel_clears_lock() -> void:
	var session: BattleSession = CombatFixture.session(
		[
			{"expect": "combat.signal", "choose": 0},
			{"expect": "combat.signal", "choose": 2},
			{"expect": "combat.signal", "cancelled": true},
			{"expect": "pick_on_map:combat.orders.ship", "choose": 12345},
			{"expect": "combat.orders", "choose": 2},
			{"expect": "pick_on_map:combat.orders.target", "cancelled": true},
			{"expect": "combat.orders", "choose": 1},
			{"expect": "combat.orders", "cancelled": true}
		],
		fail_test
	)
	var head: BattleUnit = session.battle.sides[0].units[0]
	var escort: BattleUnit = BattleUnit.new()
	escort.ship_uid = 12345
	escort.side = 0
	escort.crew = 1
	escort.durability = 1
	escort.position = head.position + Vector2i(0, 1)
	escort.orders = 0x20
	session.battle.sides[0].units.append(escort)
	await PlayerOrderFlow.signals(session, head)
	assert_eq(escort.orders, 0x2b)
	await PlayerOrderFlow.individual(session, head)
	assert_eq(escort.orders, 0x3b)
	assert_eq(escort.target_uid, -1)


## ACC-M10-COMMAND-C01
func test_information_and_cancelled_item_return_without_random_or_action() -> void:
	var answers: Array[Dictionary] = [
		{"expect": "battle_input:combat.command", "action": "information"}
	]
	for index: int in 7:
		answers.append({"expect": "combat.information", "choose": index})
	answers.append_array(
		[
			{"expect": "combat.information", "cancelled": true},
			{"expect": "battle_input:combat.command", "action": "item"},
			{"expect": "item.pick", "cancelled": true},
			{"expect": "battle_input:combat.command", "action": "wait"},
			{"expect": "confirm:dos-zh:MESSAGE.DAT:byte:0000578E", "choose": 1}
		]
	)
	var session: BattleSession = CombatFixture.session(answers, fail_test)
	session.state.party.item_ids[0] = 1
	session.ctx.rng.main.set_trace(true)
	await PlayerTurnFlow.run(session, session.battle.sides[0].units[0])
	assert_eq(session.ctx.rng.main.trace().size(), 0)
	assert_eq(session.state.party.item_ids[0], 1)


## ACC-M10-RESULT-C01、ACC-M10-COMMAND-C36
func test_retreat_only_sets_exit_and_clears_opposing_enabled_locks() -> void:
	var session: BattleSession = CombatFixture.session(
		[
			{"expect": "battle_input:combat.command", "action": "retreat"},
			{"expect": "confirm:dos-zh:MESSAGE.DAT:byte:000057A1", "choose": 1}
		],
		fail_test
	)
	var unit: BattleUnit = session.battle.sides[0].units[0]
	var enemy: BattleUnit = session.battle.sides[1].units[0]
	unit.position = Vector2i(0, 24)
	session.battle.map.tiles[AiScores.index(unit.position)] = 0x25
	enemy.orders |= 0x80
	enemy.target_uid = unit.id()
	await PlayerTurnFlow.run(session, unit)
	assert_eq(unit.orders & 0x40, 0x40)
	assert_eq(session.battle.map.tiles[AiScores.index(unit.position)], 5)
	assert_eq(enemy.target_uid, -1)
	assert_eq(ResultRules.check(session.battle), 3)


## ACC-M10-COMMAND-C37
func test_attack_candidates_include_attackable_enemy_outside_viewport() -> void:
	var session: BattleSession = CombatFixture.session([], fail_test)
	var interaction: ScriptedInteraction = ScriptedInteraction.new(
		[{"expect": "pick_on_map:combat.attack", "cancelled": true}], fail_test
	)
	session.ctx.ui = UiPort.new(interaction, session.ctx.rng)
	session.battle.viewport = Rect2i(0, 0, 1, 1)
	assert_false(await PlayerTurnFlow.attack(session, session.battle.sides[0].units[0]))
	assert_eq(interaction.remaining(), 0)


## TEXT-9：个别指令窗三行照中文 106A5..1076C：“策略：”“战术：”“对象：”后接按位取的原文值。
func test_individual_order_rows_use_original_labels_and_values() -> void:
	var session: BattleSession = CombatFixture.session([], fail_test)
	var unit: BattleUnit = BattleUnit.new()
	unit.ship_uid = 12345
	unit.orders = 0x02 | 0x10
	var rows: Array[Array] = _order_rows(session.battle, unit)
	assert_eq(rows[0], ["000460DD", "000460E4"], "策略：攻击")
	assert_eq(rows[1], ["000460FE", "00046105"], "战术：炮击为主")
	assert_eq(rows[2], ["0004611F", "00046137"], "对象：委任")
	unit.orders = 0x80
	var enemy: BattleUnit = BattleUnit.new()
	enemy.ship_uid = 777
	enemy.ordinal = 2
	enemy.role = 0x80
	session.battle.sides[1].units.append(enemy)
	unit.target_uid = 777
	rows = _order_rows(session.battle, unit)
	assert_eq(rows[0], ["000460DD", "000460F1"], "策略：退避")
	assert_eq(rows[1], ["000460FE", "00046112"], "战术：肉搏为主")
	var target: TextRef = PlayerOrderFlow.order_entries(session.battle, unit)[2].label.args[1]
	var side: TextRef = target.args[0]
	var serial: TextRef = target.args[1]
	var ship_label: TextRef = serial.args[0]
	assert_eq(String(side.id), "dos-zh:MAIN.EXE:byte:00046126", "敌援军")
	assert_eq(String(serial.id), "dos-zh:MAIN.EXE:byte:00046134")
	assert_eq(String(ship_label.id), "dos-zh:MAIN.EXE:byte:0003D60C", "２号舰")


func _order_rows(battle: BattleState, unit: BattleUnit) -> Array[Array]:
	var rows: Array[Array] = []
	for option: MenuOption in PlayerOrderFlow.order_entries(battle, unit):
		var row: Array = []
		for part: Variant in option.label.args:
			var ref: TextRef = part
			row.append(String(ref.id).get_slice(":", 3))
		rows.append(row)
	return rows
