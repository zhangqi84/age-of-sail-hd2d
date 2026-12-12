# 需求：REQ-M10-DUEL   验收：ACC-M10-DUEL
# #82 中文17B98：最多20交换，取消重试同一AI，直接剧情不领奖。
extends GutTest


func choices(cancel_first: bool = false) -> Array[Dictionary]:
	var answers: Array[Dictionary] = []
	if cancel_first:
		answers.append({"expect": "duel_input:duel.attack", "cancelled": true})
	for turn: int in 20:
		answers.append(
			{
				"expect": "duel_input:duel.attack" if turn % 2 == 0 else "duel_input:duel.defend",
				"choose": 0
			}
		)
	return answers


## ACC-M10-DUEL-C10、ACC-M10-DUEL-C16、ACC-M10-DUEL-C20
func test_script_timeout_and_cancel_retry_preserve_history_and_rng() -> void:
	var session: BattleSession = CombatFixture.classic(choices(true), fail_test)
	var hero: Person = session.state.person(session.state.player.hero_id)
	hero.swordplay = 0
	hero.battle_level = 0
	var enemy: Person = session.state.person(1)
	enemy.swordplay = 0
	enemy.battle_level = 0
	var setup: DuelSetup = DuelSetup.new()
	setup.opponent_id = 1
	session.ctx.rng.main.set_trace(true)
	var outcome: DuelOutcome = await (session.services.combat as CombatService).run_duel(
		session.ctx, setup
	)
	assert_eq(outcome.exchanges, 20)
	assert_eq(outcome.balance, 100)
	assert_eq(outcome.result_code, 0)
	assert_false(outcome.midpoint_success)
	assert_eq(outcome.flow_result.kind, FlowResult.Kind.OK)
	assert_eq(session.ctx.rng.main.trace().size(), 60)
	for entry: RngTraceEntry in session.ctx.rng.main.trace():
		if entry.bound == 0:
			assert_eq(entry.before_state, entry.after_state)
	assert_eq(hero.battle_exp, 0)
	assert_eq((session.services.combat as CombatService).get_duel_balance(session.ctx), 100)
	var saved: Dictionary = session.state.to_dict()
	assert_false(saved.has("duel_balance"))
	# 新状态/服务实例不能继承上一局的剧情瞬时余额。
	var restored: GameState = GameState.from_dict(saved)
	session.ctx.state = restored
	assert_eq((session.services.combat as CombatService).get_duel_balance(session.ctx), 0)


## ACC-M10-DUEL-C18
func test_missing_opponent_rejects_before_rng_or_input() -> void:
	var session: BattleSession = CombatFixture.classic([], fail_test)
	var setup: DuelSetup = DuelSetup.new()
	setup.opponent_id = -1
	var before: int = session.ctx.rng.main.seed_state
	var outcome: DuelOutcome = await (session.services.combat as CombatService).run_duel(
		session.ctx, setup
	)
	assert_eq(outcome.flow_result.kind, FlowResult.Kind.CANCELLED)
	assert_eq(session.ctx.rng.main.seed_state, before)


## ACC-M10-DUEL-C03、ACC-M10-DUEL-C04、ACC-M10-DUEL-C09、ACC-M10-DUEL-C21
func test_enemy_flagship_gate_and_timeout_skip_boarding() -> void:
	var answers: Array[Dictionary] = [{"expect": "show_text:dos-zh:MAIN.EXE:byte:0004747E"}]
	for turn: int in 20:
		answers.append(
			{
				"expect": "duel_input:duel.defend" if turn % 2 == 0 else "duel_input:duel.attack",
				"choose": 0
			}
		)
	var session: BattleSession = CombatFixture.classic(answers, fail_test)
	var hero: Person = session.state.person(session.state.player.hero_id)
	var enemy: Person = session.state.person(1)
	hero.swordplay = 0
	enemy.swordplay = 0
	enemy.battle_level = 0
	hero.battle_level = 20
	enemy.luck = 100
	var target: BattleUnit = session.battle.sides[0].units[0]
	var attacker: BattleUnit = session.battle.sides[1].units[0]
	attacker.position = CombatGeometry.neighbor(target.position, 0)
	session.ctx.rng.main.set_trace(true)
	assert_true(await AttackFlow.run(session, attacker, target))
	assert_eq(attacker.crew, 100)
	assert_eq(target.crew, 100)
	var trace: Array[RngTraceEntry] = session.ctx.rng.main.trace()
	assert_eq(trace[0].tag, &"duel.enemy.sword")
	assert_eq(trace[1].tag, &"duel.enemy.crew")
	assert_eq(trace[1].bound, 100)
	assert_eq(trace.size(), 64)
	for entry: RngTraceEntry in trace:
		assert_false(String(entry.tag).begins_with("combat.board"))
	assert_eq(session.battle.result_code, 0)


## ACC-M10-DUEL-C01
func test_player_decline_uses_no_duel_gate_random() -> void:
	var session: BattleSession = CombatFixture.classic(
		[{"expect": "confirm:dos-zh:MESSAGE.DAT:byte:0000573D", "choose": 0}], fail_test
	)
	var attacker: BattleUnit = session.battle.sides[0].units[0]
	var target: BattleUnit = session.battle.sides[1].units[0]
	target.position = CombatGeometry.neighbor(attacker.position, 0)
	session.ctx.rng.main.set_trace(true)
	assert_false(await DuelChallengeFlow.attempt(session, attacker, target, true))
	assert_eq(session.ctx.rng.main.trace().size(), 0)


## ACC-M10-DUEL-C06
func test_same_opponent_retains_balance_other_opponent_resets() -> void:
	var answers: Array[Dictionary] = choices()
	answers.append_array(choices())
	var session: BattleSession = CombatFixture.classic(answers, fail_test)
	var hero: Person = session.state.person(session.state.player.hero_id)
	hero.swordplay = 0
	hero.battle_level = 1
	for id: int in [1, 2]:
		session.state.person(id).swordplay = 0
		session.state.person(id).battle_level = 0
	var setup: DuelSetup = DuelSetup.new()
	setup.naval = true
	setup.player_id = hero.id
	setup.opponent_id = 1
	setup.battle = session.battle
	setup.target = session.battle.sides[1].units[0]
	session.battle.duel_balance = 70
	session.battle.duel_opponent_id = 1
	var result: DuelOutcome = await (session.services.combat as CombatService).run_duel(
		session.ctx, setup
	)
	assert_eq(result.balance, 70)
	assert_eq(result.result_code, 0)
	setup.opponent_id = 2
	hero.swordplay = 0
	result = await (session.services.combat as CombatService).run_duel(session.ctx, setup)
	assert_eq(result.balance, 100)


## ACC-M10-DUEL-C07、ACC-M10-DUEL-C08、ACC-M10-DUEL-C14
func test_naval_endpoints_reward_and_support_clear_are_separate() -> void:
	for mode: int in [0, 1]:
		for role: int in [0, 0xc0]:
			var answers: Array[Dictionary] = []
			if mode == 0:
				answers.append({"expect": "show_text:dos-zh:MAIN.EXE:byte:0004747E"})
			var session: BattleSession = CombatFixture.classic(answers, fail_test)
			var setup: DuelSetup = DuelSetup.new()
			setup.naval = true
			setup.mode = mode
			setup.player_id = session.state.player.hero_id
			setup.opponent_id = 1
			setup.battle = session.battle
			setup.target = session.battle.sides[1].units[0]
			setup.target.role = role
			session.battle.duel_opponent_id = 1
			session.battle.duel_balance = 200 if mode == 1 else 0
			session.state.person(1).battle_level = 1
			var result: DuelOutcome = await (session.services.combat as CombatService).run_duel(
				session.ctx, setup
			)
			assert_eq(result.exchanges, 0)
			assert_eq(session.state.person(setup.player_id).battle_exp, 10)
			assert_eq(result.result_code, 0 if mode == 1 and role != 0 else 6)
			assert_eq(setup.target.crew, 0 if mode == 1 and role != 0 else 100)
			assert_not_null(GameState.from_dict(session.state.to_dict()))


## ACC-M10-DUEL-C16
func test_live_balance_is_visible_during_round_events() -> void:
	var session: BattleSession = CombatFixture.classic(choices(), fail_test)
	var combat: CombatService = session.services.combat
	session.state.person(session.state.player.hero_id).swordplay = 100
	session.state.person(1).swordplay = 0
	var changed: Array[bool] = [false]
	var listener: Callable = func(event: GameEvent) -> void:
		if event.type == &"combat.duel_round":
			var balance: int = event.data.balance
			assert_eq(combat.get_duel_balance(session.ctx), balance)
			changed[0] = changed[0] or balance != 100
	session.ctx.events.emitted.connect(listener)
	var setup: DuelSetup = DuelSetup.new()
	setup.opponent_id = 1
	await combat.run_duel(session.ctx, setup)
	session.ctx.events.emitted.disconnect(listener)
	assert_true(changed[0])


## ACC-M10-DUEL-C19
func test_state_replacement_after_first_exchange_stops_old_duel() -> void:
	var session: BattleSession = CombatFixture.classic(choices(), fail_test)
	var combat: CombatService = session.services.combat
	var replacement: GameState = GameState.from_dict(session.state.to_dict())
	var before: Dictionary = replacement.to_dict()
	var listener: Callable = func(event: GameEvent) -> void:
		if event.type == &"combat.duel_round":
			session.ctx.state = replacement
	session.ctx.events.emitted.connect(listener)
	session.ctx.rng.main.set_trace(true)
	var setup: DuelSetup = DuelSetup.new()
	setup.opponent_id = 1
	var outcome: DuelOutcome = await combat.run_duel(session.ctx, setup)
	session.ctx.events.emitted.disconnect(listener)
	assert_eq(outcome.flow_result.kind, FlowResult.Kind.LOAD_REQUESTED)
	assert_eq(outcome.exchanges, 1)
	assert_eq(session.ctx.rng.main.trace().size(), 3)
	assert_eq(combat.get_duel_balance(session.ctx), 0)
	assert_eq(replacement.to_dict(), before)


## ACC-M10-DUEL-C02
func test_player_side_ai_boards_without_player_duel_gate() -> void:
	var session: BattleSession = CombatFixture.classic([], fail_test)
	var unit: BattleUnit = session.battle.sides[0].units[0]
	var target: BattleUnit = session.battle.sides[1].units[0]
	target.position = CombatGeometry.neighbor(unit.position, 0)
	session.ctx.rng.main.set_trace(true)
	# AttackFlow默认是AI入口；只有PlayerTurnFlow可显式申请玩家门。
	assert_true(await AttackFlow.run(session, unit, target))
	var boarded: bool = false
	for event: GameEvent in session.ctx.events.history():
		boarded = boarded or event.type == &"combat.boarded"
	assert_true(boarded)
	for draw: RngTraceEntry in session.ctx.rng.main.trace():
		assert_false(String(draw.tag).begins_with("duel."))


## ACC-M10-DUEL-C02
func test_player_companion_explicit_command_boards_without_confirmation() -> void:
	var session: BattleSession = CombatFixture.classic([], fail_test)
	var unit: BattleUnit = session.battle.sides[0].units[0]
	# 人工控制权夹具：另一个单位占旗舰位，当前攻击者成为玩家侧僚舰。
	var flagship: BattleUnit = BattleUnit.new()
	flagship.side = 0
	flagship.captain_id = session.state.player.hero_id
	session.battle.sides[0].units.push_front(flagship)
	unit.captain_id = 6
	var target: BattleUnit = session.battle.sides[1].units[0]
	target.position = CombatGeometry.neighbor(unit.position, 0)
	session.ctx.rng.main.set_trace(true)
	assert_true(await AttackFlow.run(session, unit, target, true))
	var boarded: bool = false
	for event: GameEvent in session.ctx.events.history():
		boarded = boarded or event.type == &"combat.boarded"
	assert_true(boarded)
	for draw: RngTraceEntry in session.ctx.rng.main.trace():
		assert_false(String(draw.tag).begins_with("duel."))
