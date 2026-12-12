# 需求：REQ-M10-DUEL   验收：ACC-M10-DUEL
# M3收尾G组：exports/combat/dos-v1/duel/contracts.json 门槛、翻转、入口与成长补测。
# 期望按合同文字手算，不由被测实现生成；完整伤害向量仍由duel_vectors.json提供。
extends GutTest


func _codes() -> Array[StringName]:
	var codes: Array[StringName] = []
	for record: Dictionary in Diagnostics.history():
		var code: StringName = record.code
		codes.append(code)
	return codes


func _inputs(first_attacks: bool, count: int = 20) -> Array[Dictionary]:
	var answers: Array[Dictionary] = []
	for turn: int in count:
		var attacks: bool = (turn % 2 == 0) == first_attacks
		answers.append(
			{
				"expect": "duel_input:duel.attack" if attacks else "duel_input:duel.defend",
				"choose": 0
			}
		)
	return answers


func _tags(rng: GameRng) -> Array[StringName]:
	var tags: Array[StringName] = []
	for entry: RngTraceEntry in rng.trace():
		tags.append(entry.tag)
	return tags


## ACC-M10-DUEL-C01、ACC-M10-DUEL-C09
func test_player_gate_draws_luck_only_after_yes_and_accepted_timeout_returns_true() -> void:
	var answers: Array[Dictionary] = [
		{"expect": "confirm:" + String(CombatText.message(770).id), "choose": 1}
	]
	answers.append_array(_inputs(true))
	var session: BattleSession = CombatFixture.classic(answers, fail_test)
	var hero: Person = session.state.person(session.state.player.hero_id)
	hero.luck = 10
	var unit: BattleUnit = session.battle.sides[0].units[0]
	var target: BattleUnit = session.battle.sides[1].units[0]
	target.position = CombatGeometry.neighbor(unit.position, 0)
	unit.crew = 10
	target.crew = 15
	# R(Luck=10)=5：u16(10+5)=15 ≥ 15 成功；其后全0使单挑无伤害、20交换超时。
	var rng: TestSequenceRng = TestSequenceRng.new([5])
	session.ctx.rng.main = rng
	assert_true(await DuelChallengeFlow.attempt(session, unit, target, true))
	assert_eq(rng.bounds[0], 10)
	assert_eq(rng.tags[0], &"duel.player.luck")
	assert_eq(session.battle.result_code, 0)
	assert_eq(target.crew, 15)
	var ui: ScriptedInteraction = session.ctx.ui._interaction
	assert_eq(ui.remaining(), 0)


## ACC-M10-DUEL-C01
func test_player_gate_unsigned_word_wrap_fails_with_771_and_falls_back_to_boarding() -> void:
	var session: BattleSession = CombatFixture.classic(
		[
			{"expect": "confirm:" + String(CombatText.message(770).id), "choose": 1},
			{"expect": "show_text:" + String(CombatText.message(771).id)}
		],
		fail_test
	)
	var hero: Person = session.state.person(session.state.player.hero_id)
	hero.luck = 10
	var unit: BattleUnit = session.battle.sides[0].units[0]
	var target: BattleUnit = session.battle.sides[1].units[0]
	target.position = CombatGeometry.neighbor(unit.position, 0)
	unit.crew = 65535
	target.crew = 1
	# 65535+1按u16回绕为0，无符号比较0<1失败。
	session.ctx.rng.main = TestSequenceRng.new([1])
	assert_false(await DuelChallengeFlow.attempt(session, unit, target, true))
	# 普通值失败（10+R10=0 < 15）后AttackFlow继续普通接舷。
	var other: BattleSession = CombatFixture.classic(
		[
			{"expect": "confirm:" + String(CombatText.message(770).id), "choose": 1},
			{"expect": "show_text:" + String(CombatText.message(771).id)}
		],
		fail_test
	)
	other.state.person(other.state.player.hero_id).luck = 10
	var attacker: BattleUnit = other.battle.sides[0].units[0]
	var victim: BattleUnit = other.battle.sides[1].units[0]
	victim.position = CombatGeometry.neighbor(attacker.position, 0)
	attacker.crew = 10
	victim.crew = 15
	var rng: TestSequenceRng = TestSequenceRng.new([0])
	other.ctx.rng.main = rng
	await AttackFlow.run(other, attacker, victim, true)
	assert_eq(rng.tags[0], &"duel.player.luck")
	var boarded: bool = false
	for event: GameEvent in other.ctx.events.history():
		boarded = boarded or event.type == &"combat.boarded"
	assert_true(boarded)


## ACC-M10-DUEL-C05
func test_enemy_challenge_flips_balance_with_current_values_as_unsigned_byte() -> void:
	var answers: Array[Dictionary] = [{"expect": "show_text:dos-zh:MAIN.EXE:byte:0004747E"}]
	answers.append_array(_inputs(false))
	var session: BattleSession = CombatFixture.classic(answers, fail_test)
	var combat: CombatService = session.services.combat
	var hero: Person = session.state.person(session.state.player.hero_id)
	var enemy: Person = session.state.person(1)
	hero.swordplay = 0
	enemy.swordplay = 100
	enemy.battle_level = 0
	enemy.luck = 255
	var target: BattleUnit = session.battle.sides[0].units[0]
	var attacker: BattleUnit = session.battle.sides[1].units[0]
	attacker.position = CombatGeometry.neighbor(target.position, 0)
	session.battle.duel_opponent_id = 1
	session.battle.duel_balance = 70
	var seen: Array[int] = []
	var listener: Callable = func(event: GameEvent) -> void:
		if event.type == &"combat.duel_started":
			seen.append(combat.get_duel_balance(session.ctx))
		elif event.type == &"combat.duel_ended":
			var balance: int = event.data.balance
			seen.append(balance)
	session.ctx.events.emitted.connect(listener)
	assert_true(await DuelChallengeFlow.attempt(session, attacker, target))
	session.ctx.events.emitted.disconnect(listener)
	# 进入前 u8(200-70)=130；返回后用单挑结束时的当前值再翻转，不恢复70。
	assert_eq(seen[0], 130)
	assert_ne(seen[1], 130)
	assert_eq(session.battle.duel_balance, IntOps.u8(200 - seen[1]))


## ACC-M10-DUEL-C12
func test_ai_single_r10_uses_family_and_armor_gates() -> void:
	var attack_gates: Dictionary = {
		0: Vector2i(3, 6), 1: Vector2i(6, 7), 2: Vector2i(2, 7), 3: Vector2i(2, 3)
	}
	var defense_gates: Dictionary = {
		0: Vector2i(2, 3),
		19: Vector2i(2, 3),
		20: Vector2i(2, 7),
		59: Vector2i(2, 7),
		60: Vector2i(6, 7)
	}
	for attacks: bool in [true, false]:
		var gates: Dictionary = attack_gates if attacks else defense_gates
		for key: int in gates:
			var gate: Vector2i = gates[key]
			for roll: int in 10:
				var fighter: DuelFighter = DuelFighter.new()
				fighter.family = key if attacks else 0
				fighter.armor = 0 if attacks else key
				var rng: TestSequenceRng = TestSequenceRng.new([roll])
				var expected: int = 0 if roll < gate.x else (2 if roll > gate.y else 1)
				assert_eq(
					DuelRules.ai(fighter, attacks, rng), expected, "%s %d %d" % [attacks, key, roll]
				)
				assert_eq(rng.bounds, [10])


## ACC-M10-DUEL-C13
func test_npc_equipment_level_selector_and_player_equipped_scan() -> void:
	var session: BattleSession = CombatFixture.classic([], fail_test)
	var data: GameData = session.ctx.data
	var state: GameState = session.state
	var person: Person = state.person(1)
	# 武器下标 min(level,24)>>3，等于3时改为 nav%3+3；护具下标 min(nav,24)>>3。
	var cases: Array[Vector3i] = [
		Vector3i(0, 0, 15),
		Vector3i(8, 0, 7),
		Vector3i(16, 24, 13),
		Vector3i(24, 5, 11),
		Vector3i(99, 4, 14),
		Vector3i(30, 3, 12)
	]
	var armors: Dictionary = {0: 17, 5: 17, 24: 19, 4: 17, 3: 17}
	for row: Vector3i in cases:
		person.battle_level = row.x
		person.nav_level = row.y
		var fighter: DuelFighter = DuelEquipment.build(state, data, person, false)
		assert_not_null(fighter)
		var weapon_id: int = data.id_of(StringName("original:item:%d" % row.z))
		var armor_id: int = data.id_of(StringName("original:item:%d" % armors[row.y]))
		var weapon_def: ItemDef = data.item(weapon_id)
		assert_lt(weapon_def.category, 4, "原武器表应全为武器类别")
		assert_eq(fighter.family, weapon_def.category, str(row))
		assert_eq(fighter.weapon, DuelEquipment._item(state, weapon_id).rating_or_discovery)
		var armor_def: ItemDef = data.item(armor_id)
		if armor_def.category == 6 and weapon_def.category != 6:
			assert_eq(fighter.armor, DuelEquipment._item(state, armor_id).rating_or_discovery)
	# 玩家只扫已装备物品；未装备不计入。
	var hero: Person = state.person(state.player.hero_id)
	for item: ItemState in state.items:
		item.equipped = false
	var bare: DuelFighter = DuelEquipment.build(state, data, hero, true)
	assert_eq(bare.weapon, 0)
	assert_eq(bare.armor, 0)
	assert_eq(bare.family, 0)


## ACC-M10-DUEL-C17
func test_dos_bound_zero_keeps_state_and_bound_one_still_advances() -> void:
	for level: int in [0, 1, 2, 3]:
		var attacker: DuelFighter = DuelFighter.new()
		attacker.battle_level = level
		var rng: GameRng = GameRng.create_main(12345)
		rng.set_trace(true)
		DuelRules.damage(attacker, DuelFighter.new(), 0, 0, 0, 0, rng)
		var bonus: RngTraceEntry = rng.trace()[0]
		assert_eq(bonus.tag, &"duel.bonus")
		assert_eq(bonus.bound, level >> 1)
		assert_eq(bonus.value, 0)
		if level < 2:
			assert_eq(bonus.after_state, bonus.before_state)
		else:
			assert_ne(bonus.after_state, bonus.before_state)


## ACC-M10-DUEL-C14
func test_reward_ten_or_three_times_level_and_conditional_r3_growth_capped() -> void:
	# [mode, 起始余额, 对手剑, 期望经验, 是否抽R3]
	var cases: Array[Array] = [
		[1, 200, 50, 70, true], [1, 0, 50, 21, true], [0, 0, 10, 70, false], [0, 200, 10, 21, false]
	]
	for row: Array in cases:
		var mode: int = row[0]
		var answers: Array[Dictionary] = []
		if mode == 0:
			answers.append({"expect": "show_text:dos-zh:MAIN.EXE:byte:0004747E"})
		var session: BattleSession = CombatFixture.classic(answers, fail_test)
		var hero: Person = session.state.person(session.state.player.hero_id)
		hero.swordplay = 30
		hero.courage = 99
		hero.battle_level = 20
		hero.battle_exp = 0
		var enemy: Person = session.state.person(1)
		enemy.battle_level = 7
		enemy.swordplay = row[2]
		var setup: DuelSetup = DuelSetup.new()
		setup.naval = true
		setup.mode = mode
		setup.player_id = hero.id
		setup.opponent_id = 1
		setup.battle = session.battle
		setup.target = session.battle.sides[1].units[0]
		session.battle.duel_opponent_id = 1
		session.battle.duel_balance = row[1]
		var rng: TestSequenceRng = TestSequenceRng.new([2, 2])
		session.ctx.rng.main = rng
		var outcome: DuelOutcome = await (session.services.combat as CombatService).run_duel(
			session.ctx, setup
		)
		assert_eq(outcome.exchanges, 0)
		var exp: int = row[3]
		assert_eq(hero.battle_exp, exp, str(row))
		var grows: bool = row[4]
		if grows:
			assert_eq(rng.tags, [&"duel.reward.sword", &"duel.reward.courage"])
			assert_eq(hero.swordplay, 32)
			assert_eq(hero.courage, 100)  # 99+2 封顶100。
		else:
			assert_eq(rng.tags.size(), 0)
			assert_eq(hero.swordplay, 30)


## ACC-M10-DUEL-C18
func test_invalid_entries_reject_before_random_and_state_writes() -> void:
	var session: BattleSession = CombatFixture.classic([], fail_test)
	var combat: CombatService = session.services.combat
	session.ctx.rng.main.set_trace(true)
	var before: Dictionary = session.state.to_dict()
	var bad_mode: DuelSetup = DuelSetup.new()
	bad_mode.opponent_id = 1
	bad_mode.mode = 2
	var no_battle: DuelSetup = DuelSetup.new()
	no_battle.opponent_id = 1
	no_battle.naval = true
	var no_person: DuelSetup = DuelSetup.new()
	no_person.opponent_id = 999999
	var setups: Array[DuelSetup] = [null, bad_mode, no_battle, no_person]
	var expected: Array[StringName] = [
		&"duel.invalid_entry", &"duel.invalid_setup", &"duel.invalid_setup", &"duel.person_missing"
	]
	for index: int in setups.size():
		Diagnostics.clear()
		var outcome: DuelOutcome = await combat.run_duel(session.ctx, setups[index])
		assert_eq(outcome.flow_result.kind, FlowResult.Kind.CANCELLED)
		assert_has(_codes(), expected[index])
	var naval: DuelSetup = DuelSetup.new()
	naval.naval = true
	naval.player_id = session.state.player.hero_id
	naval.opponent_id = 1
	naval.battle = session.battle
	naval.target = session.battle.sides[1].units[0]
	session.services.fleet = null
	Diagnostics.clear()
	assert_eq(
		(await combat.run_duel(session.ctx, naval)).flow_result.kind, FlowResult.Kind.CANCELLED
	)
	assert_has(_codes(), &"duel.fleet_unwired")
	# 正在单挑时重入同一服务被拒绝。
	combat._duel_running = true
	Diagnostics.clear()
	var direct: DuelSetup = DuelSetup.new()
	direct.opponent_id = 1
	assert_eq(
		(await combat.run_duel(session.ctx, direct)).flow_result.kind, FlowResult.Kind.CANCELLED
	)
	assert_has(_codes(), &"duel.invalid_entry")
	combat._duel_running = false
	assert_eq(session.ctx.rng.main.trace().size(), 0)
	assert_eq(session.state.to_dict(), before)
	assert_eq(session.battle.duel_opponent_id, -1)


## ACC-M10-DUEL-C22
func test_missing_combat_service_reports_and_uses_ordinary_boarding() -> void:
	var session: BattleSession = CombatFixture.classic([], fail_test)
	var unit: BattleUnit = session.battle.sides[1].units[0]
	var target: BattleUnit = session.battle.sides[0].units[0]
	unit.position = CombatGeometry.neighbor(target.position, 0)
	session.services.combat = null
	session.ctx.rng.main.set_trace(true)
	Diagnostics.clear()
	assert_true(await AttackFlow.run(session, unit, target))
	assert_eq(_codes().count(&"combat.duel_unwired"), 1)
	for tag: StringName in _tags(session.ctx.rng.main):
		assert_false(String(tag).begins_with("duel."))
	var boarded: bool = false
	for event: GameEvent in session.ctx.events.history():
		boarded = boarded or event.type == &"combat.boarded"
	assert_true(boarded)
