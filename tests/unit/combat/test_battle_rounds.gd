# 需求：REQ-M10-COMMAND   验收：ACC-M10-COMMAND
# 合成全序位集成；不是原版种子oracle，原版共同规则证据另列。
extends GutTest


## ACC-M10-COMMAND-C34
func test_complete_round_visits_40_positions_and_only_then_increments_tick() -> void:
	var session: BattleSession = CombatFixture.session(
		[
			{"expect": "battle_input:combat.command", "action": "wait"},
			{"expect": "confirm:dos-zh:MESSAGE.DAT:byte:0000578E", "choose": 1}
		],
		fail_test
	)
	var result: int = await BattleRoundFlow.run(session)
	assert_eq(result, -1)
	assert_eq(session.state.calendar.tick, 21)
	var sequences: Array[int] = []
	for event: GameEvent in session.ctx.events.history():
		if event.type == &"combat.round":
			sequences.append(event.data["seq"])
	assert_eq(sequences.size(), 40)
	for index: int in 40:
		assert_eq(sequences[index], index)


## RC-225：顶栏回合数按整回合累加，玩家下令时不再停在序位 0；天黑退出不多算一回合。
func test_round_number_counts_whole_rounds_not_sequence_positions() -> void:
	var answers: Array[Dictionary] = []
	for round_index: int in 2:
		answers.append({"expect": "battle_input:combat.command", "action": "wait"})
		answers.append({"expect": "confirm:dos-zh:MESSAGE.DAT:byte:0000578E", "choose": 1})
	var session: BattleSession = CombatFixture.session(answers, fail_test)
	assert_eq(session.battle.shown_round(), 1, "战前对话也显示第 1 回合")
	assert_eq(await BattleRoundFlow.run(session), -1)
	assert_eq(session.battle.shown_round(), 1)
	assert_eq(await BattleRoundFlow.run(session), -1)
	assert_eq(session.battle.shown_round(), 2)
	session.state.calendar.tick = 63
	assert_eq(await BattleRoundFlow.run(session), 1)
	assert_eq(session.battle.shown_round(), 2)


## ACC-M10-RESULT-C02、ACC-M10-COMMAND-C43
func test_night_exit_precedes_input_and_primary_zero_precedes_primary_one() -> void:
	var session: BattleSession = CombatFixture.session([], fail_test)
	session.state.calendar.tick = 63
	assert_eq(await BattleRoundFlow.run(session), 1)
	assert_eq(session.battle.round_seq, 0)
	session.battle.sides[0].units[0].crew = 0
	session.battle.sides[1].units[0].crew = 0
	assert_eq(ResultRules.check(session.battle), 5)
	session.battle.sides[0].units[0].orders |= 0x40
	assert_eq(ResultRules.check(session.battle), 3)
	for code: int in [6, 7, 8, 9]:
		session.battle.result_code = code
		assert_eq(ResultRules.check(session.battle), code)


## ACC-M10-COMMAND-C42
func test_fixed_seed_full_round_replay_is_deterministic_without_claiming_dos_oracle() -> void:
	for seed_value: int in [42, 7]:
		var snapshots: Array[Dictionary] = []
		for attempt: int in 2:
			var session: BattleSession = CombatFixture.session(
				[
					{"expect": "battle_input:combat.command", "action": "wait"},
					{"expect": "confirm:dos-zh:MESSAGE.DAT:byte:0000578E", "choose": 1}
				],
				fail_test
			)
			session.ctx.rng.main.seed_state = seed_value
			session.ctx.rng.main.set_trace(true)
			assert_eq(await BattleRoundFlow.run(session), -1)
			var target: BattleUnit = session.battle.sides[0].units[0]
			var enemy: BattleUnit = session.battle.sides[1].units[0]
			snapshots.append(
				{
					"crew": target.crew,
					"hull": target.durability,
					"enemy": enemy.position,
					"shots": enemy.ammunition,
					"rng": session.ctx.rng.main.seed_state,
					"tick": session.state.calendar.tick,
					"draws": session.ctx.rng.main.trace().size()
				}
			)
		assert_eq(snapshots[0], snapshots[1])


## ACC-M10-COMMAND-C40
func test_crewless_target_stays_obstacle_and_experience_is_max_hull_times_ten() -> void:
	var session: BattleSession = CombatFixture.session([], fail_test)
	var unit: BattleUnit = session.battle.sides[0].units[0]
	var target: BattleUnit = session.battle.sides[1].units[0]
	target.crew = 1
	target.durability = 100
	session.battle.map.tiles[AiScores.index(target.position)] = 0x45
	session.ctx.rng.main.seed_state = 0
	assert_true(await AttackFlow.run(session, unit, target))
	assert_eq(target.crew, 0)
	assert_eq(session.battle.map.tiles[AiScores.index(target.position)], 0x85)
	assert_eq(session.state.person(unit.captain_id).battle_exp, target.max_durability * 10)
	assert_eq(unit.ammunition, 9)
	assert_eq(session.state.fleet(session.battle.sides[1].fleet_uid).ships[0].activity, 1)


## ACC-M10-COMMAND-C40
func test_sink_clears_activity_and_only_enabled_enemy_locks() -> void:
	var session: BattleSession = CombatFixture.session([], fail_test)
	var unit: BattleUnit = session.battle.sides[0].units[0]
	var target: BattleUnit = session.battle.sides[1].units[0]
	target.durability = 1
	unit.orders |= 0x80
	unit.target_uid = target.id()
	target.orders |= 0x80
	target.target_uid = target.id()
	session.battle.map.tiles[AiScores.index(target.position)] = 0x45
	assert_true(await AttackFlow.run(session, unit, target))
	assert_eq(session.battle.map.tiles[AiScores.index(target.position)], 5)
	assert_eq(unit.target_uid, -1)
	assert_eq(target.target_uid, target.id())
	assert_eq(session.state.fleet(session.battle.sides[1].fleet_uid).ships[0].activity, 0)
	assert_not_null(session.state.ship(target.ship_uid))


## ACC-M10-RESULT-C10、ACC-M10-COMMAND-C44
func test_context_replacement_from_event_stops_before_experience_and_ammo() -> void:
	var session: BattleSession = CombatFixture.session([], fail_test)
	var unit: BattleUnit = session.battle.sides[0].units[0]
	var target: BattleUnit = session.battle.sides[1].units[0]
	session.ctx.events.emitted.connect(
		func(event: GameEvent) -> void:
			if event.type == &"combat.shot":
				session.ctx.state = GameState.new(),
		CONNECT_ONE_SHOT
	)
	assert_false(await AttackFlow.run(session, unit, target))
	assert_eq(session.result.kind, FlowResult.Kind.LOAD_REQUESTED)
	assert_eq(unit.ammunition, 10)
	assert_eq(session.state.person(unit.captain_id).battle_exp, 0)
