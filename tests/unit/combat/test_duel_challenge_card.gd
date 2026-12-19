# 需求：A2 海战子层第 13～15 帧单挑卡（用户 11-11 选 B）   验收：无（交互分镜-海战子层第 13～15 帧，未编验收号）
# 接舷单挑：问句、门没过、敌方发起三种卡片跟着原文问句走，作答与取随机不变（经典皮肤照旧弹原文）。
extends GutTest


class CardSpy:
	extends ScriptedInteraction
	var cards: Array[ConfirmCardSpec] = []

	func set_confirm_card(card: ConfirmCardSpec) -> void:
		if card != null:
			cards.append(card)


func _spy(session: BattleSession, answers: Array[Dictionary]) -> CardSpy:
	var spy: CardSpy = CardSpy.new(answers, fail_test)
	session.ctx.ui.set(&"_interaction", spy)
	return spy


func test_cards_carry_no_result_lines() -> void:
	var hero: Person = Person.new()
	var foe: Person = Person.new()
	var card: DuelChallengeCard = DuelChallengeCard.offer(hero, foe)
	assert_eq(card.id, DuelChallengeCard.CARD_MENU)
	assert_eq(card.left_person, hero, "我方在左")
	assert_eq(card.headline.id, &"ui:combat.duel_challenge.ask")
	assert_true(card.lines.is_empty(), "用户 11-12：不写胜败结果走向")
	assert_false(card.notice, "是/否两个按钮")
	var called: DuelChallengeCard = DuelChallengeCard.challenged(hero, foe)
	assert_eq(called.left_person, foe, "敌方发起时敌方在左")
	assert_true(called.notice, "只有“应战”")
	assert_true(called.lines.is_empty(), "敌方发起也不写结果")


## 选“是”但人数门没过：先是问句卡，再是两行说明卡（第二行引原文 771），点一下才继续。
func test_blocked_gate_shows_two_cards() -> void:
	var session: BattleSession = CombatFixture.classic([], fail_test)
	var answers: Array[Dictionary] = [
		{"expect": "confirm:" + String(CombatText.message(770).id), "choose": 1},
		{"expect": "show_text:" + String(CombatText.message(771).id)}
	]
	var spy: CardSpy = _spy(session, answers)
	session.state.person(session.state.player.hero_id).luck = 10
	var unit: BattleUnit = session.battle.sides[0].units[0]
	var target: BattleUnit = session.battle.sides[1].units[0]
	target.position = CombatGeometry.neighbor(unit.position, 0)
	unit.crew = 10
	target.crew = 15
	session.ctx.rng.main = TestSequenceRng.new([0])
	assert_false(await DuelChallengeFlow.attempt(session, unit, target, true))
	assert_eq(spy.cards.size(), 2)
	var asked: DuelChallengeCard = spy.cards[0] as DuelChallengeCard
	var blocked: DuelChallengeCard = spy.cards[1] as DuelChallengeCard
	assert_eq(asked.kind, DuelChallengeCard.ASK)
	assert_eq(blocked.kind, DuelChallengeCard.BLOCKED)
	assert_eq(blocked.lines[0].id, CombatText.message(771).id, "第二行就是原文 771")
	assert_eq(blocked.lines[1].id, &"ui:duel.tutorial.ui.continue", "最后一行“点击继续”")
	assert_eq(spy.remaining(), 0)


## 敌方发起：开场原文 4747E 带上“应战”卡，敌方提督在左。
func test_enemy_challenge_announces_with_card() -> void:
	var session: BattleSession = CombatFixture.classic([], fail_test)
	var setup: DuelSetup = DuelSetup.new()
	setup.player_id = session.state.player.hero_id
	setup.opponent_id = 1
	var spy: CardSpy = _spy(session, [{"expect": "show_text:dos-zh:MAIN.EXE:byte:0004747E"}])
	await DuelChallengeFlow.announce(session, setup)
	assert_eq(spy.cards.size(), 1)
	var card: DuelChallengeCard = spy.cards[0] as DuelChallengeCard
	assert_eq(card.kind, DuelChallengeCard.CHALLENGED)
	assert_eq(card.left_person, session.state.person(1))
	assert_eq(card.headline.id, &"ui:combat.duel_challenge.challenged")


func test_crew_comparison_warns_only_when_outnumbered() -> void:
	for crew: int in [0, 20, 30]:
		var card: DuelChallengeCard = DuelChallengeCard.offer(Person.new(), Person.new(), crew, 20)
		assert_eq(card.own_crew, crew)
		assert_eq(card.enemy_crew, 20)
		assert_eq(card.crew_hint != null, crew < 20)
		assert_true(card.lines.is_empty())
