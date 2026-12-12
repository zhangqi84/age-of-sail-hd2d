# 需求：REQ-M10-DUEL   验收：无（RC-374 回归）
# 出处：RC16 两小时项，休达外海我方 43 人接舷敌旗舰 320 人，决斗选“是”后没进单挑、海战直接战败。
# 查明是规则：人数门（水手＋运气随机 ≥ 敌方水手）没过，先出 771“近不了船长的身”（用户 11-24：要玩家点一下才继续），再退回普通接舷（合同
# FE28..FE49、AttackFlow）；人数悬殊时这一次接舷就能把我方旗舰水手打光。这里钉住这条路径：不开单挑、771 出一次、
# 接舷结算一次。
extends GutTest


class Gate:
	extends ScriptedInteraction
	signal opened

	func show_text(_ref: TextRef) -> Choice:
		await opened
		return Choice.answer(1)


func _run(own_crew: int, enemy_crew: int) -> BattleSession:
	var session: BattleSession = CombatFixture.classic(
		[
			{"expect": "confirm:" + String(CombatText.message(770).id), "choose": 1},
			{"expect": "show_text:" + String(CombatText.message(771).id)}
		],
		fail_test
	)
	session.state.person(session.state.player.hero_id).luck = 99
	var unit: BattleUnit = session.battle.sides[0].units[0]
	var target: BattleUnit = session.battle.sides[1].units[0]
	target.position = CombatGeometry.neighbor(unit.position, 0)
	unit.crew = own_crew
	target.crew = enemy_crew
	target.combat_share = 100
	target.boarding_factor = 100
	session.ctx.rng.main = TestSequenceRng.new([98])
	await AttackFlow.run(session, unit, target, true)
	return session


func _count(session: BattleSession, type: StringName) -> int:
	var total: int = 0
	for event: GameEvent in session.ctx.events.history():
		total += 1 if event.type == type else 0
	return total


func test_hopeless_crew_gap_skips_duel_and_boards_once() -> void:
	# 43 + 98 = 141 < 320：运气抽到最大也过不了门。
	var session: BattleSession = await _run(43, 320)
	var ui: ScriptedInteraction = session.ctx.ui._interaction
	assert_eq(ui.remaining(), 0, "771 说明确实出过一次")
	assert_eq(_count(session, &"combat.duel_started"), 0, "没有开单挑")
	assert_eq(_count(session, &"combat.boarded"), 1, "退回普通接舷，只结算一次")
	assert_eq(session.battle.sides[0].units[0].crew, 0, "一次接舷就打光我方旗舰水手（上限 50）")


## 说明卡等着玩家点的时候不推进：接舷要等 show_text 返回。
func test_boarding_waits_for_the_blocked_card() -> void:
	var session: BattleSession = CombatFixture.classic([], fail_test)
	var gate: Gate = Gate.new(
		[{"expect": "confirm:" + String(CombatText.message(770).id), "choose": 1}], fail_test
	)
	session.ctx.ui.set(&"_interaction", gate)
	session.state.person(session.state.player.hero_id).luck = 99
	var unit: BattleUnit = session.battle.sides[0].units[0]
	var target: BattleUnit = session.battle.sides[1].units[0]
	target.position = CombatGeometry.neighbor(unit.position, 0)
	unit.crew = 43
	target.crew = 320
	target.combat_share = 100
	target.boarding_factor = 100
	session.ctx.rng.main = TestSequenceRng.new([98])
	var run: Callable = func() -> void: await AttackFlow.run(session, unit, target, true)
	run.call()
	for frame: int in 5:
		await get_tree().process_frame
	assert_eq(_count(session, &"combat.boarded"), 0, "没点之前不接舷")
	assert_eq(unit.crew, 43)
	gate.opened.emit()
	for frame: int in 5:
		await get_tree().process_frame
	assert_eq(_count(session, &"combat.boarded"), 1, "点了之后只接舷一次")
