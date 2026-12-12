# 需求：单挑新手引导（用户 2026-11-10 通过原型）   验收：无（新手引导分镜-甲板读招.md §4、§5 的流程用例，分镜未编验收号）
# 引导局：写死的牌与对手每一手结算成分镜讲的结果、11 课前不到船舷；整套流程的步骤、猜错重来、跳过、再练一次，
# 走完后接正式单挑，不动主随机流。
extends GutTest


class TutorialPolicy:
	extends ScriptedInteraction
	var specs: Array[DeckDuelSpec] = []
	## 第 8 课先出一次错牌（劈对架）。
	var guess_wrong: bool = false
	## 到这一课第一次询问时回答跳过；0 不跳。
	var skip_at: int = 0
	## 结束页回答“再练一次”的次数。
	var again: int = 0

	func duel_input(spec: DuelInputSpec) -> DuelCommand:
		var turn: DeckDuelSpec = spec as DeckDuelSpec
		if turn == null:
			return await super(spec)
		specs.append(turn)
		var command: DuelCommand = DuelCommand.new()
		command.action = DeckDuelSpec.PLAY
		var info: Dictionary = turn.tutorial
		if info.is_empty():
			command.value = DeckDuelPolicy._choose(turn)
			return command
		var lesson: int = info["lesson"]
		if skip_at > 0 and lesson == skip_at:
			command.action = DeckDuelTutorial.SKIP
			return command
		var step: StringName = info["step"]
		if step == DeckDuelTutorial.END:
			command.value = DeckDuelTutorial.AGAIN if again > 0 else 0
			again -= 1
		elif step == DeckDuelTutorial.ASK:
			if guess_wrong and lesson == 8:
				guess_wrong = false
				command.value = turn.actions.find(&"slash")
			elif lesson == 11:
				command.value = DeckDuelPolicy._choose(turn)
			else:
				var allow: Array = info["allow"]
				var pick: String = "kick" if allow.is_empty() else str(allow[0])
				command.value = turn.actions.find(StringName(pick))
		return command


func run_with(policy: TutorialPolicy) -> Array:
	var session: BattleSession = CombatFixture.session([], fail_test, policy)
	var service: CombatService = session.services.combat as CombatService
	service.duel_rules = CombatService.DUEL_DECK
	service.deck_tutorial = true
	session.ctx.events.set_history_enabled(true)
	session.ctx.rng.main.set_trace(true)
	var setup: DuelSetup = DuelSetup.new()
	setup.opponent_id = 1
	var outcome: DuelOutcome = await service.run_duel(session.ctx, setup)
	return [session, outcome, service]


func events(session: BattleSession, type: StringName) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for event: GameEvent in session.ctx.events.history():
		if event.type == type:
			result.append(event.data)
	return result


## 每一手照分镜：谁推动、站位怎么变；推动减到 30%，第 11 课前最多推到 183，不到船舷。
func test_scripted_exchanges_match_storyboard() -> void:
	var script: Dictionary = DeckDuelTutorial.load_script()
	var table: DeckDuelFlow.Table = DeckDuelTutorial.arranged_table(script)
	var game: DeckDuelMatch = table.game
	assert_eq(game.distance, 1, "引导局贴身开局（原型第 2 课就是贴身；一步之外开局时“劈”带够不着红签，和气泡矛盾）")
	assert_eq(game.player.hand.size(), 10)
	assert_eq(game.enemy.hand.size(), 10)
	var all: Array[StringName] = game.player.hand + game.enemy.hand
	for key: StringName in table.catalog.deck():
		all.erase(key)
	assert_true(all.is_empty(), "两边手牌合起来正好是整副 20 张（第 10 课讲记牌）")
	assert_eq(game.player_mult, 100, "两边评级相同")
	# [课, 玩家, 对手, 玩家推动, 对手推动, 之后站位]
	var expected: Array = [
		[2, &"slash", &"forward", true, false, 1],
		[3, &"thrust", &"slash", true, false, 1],
		[4, &"parry", &"thrust", true, false, 1],
		[5, &"heavy", &"parry", true, false, 2],
		[6, &"thrust", &"slash", true, false, 2],
		[6, &"forward", &"dodge", false, false, 1],
		[7, &"dodge", &"heavy", false, false, 1],
		[8, &"kick", &"parry", true, false, 2],
		[9, &"ultimate", &"slash", true, false, 2],
	]
	var lessons: Array = script["lessons"]
	var played: int = 0
	for index: int in lessons.size():
		var lesson: Dictionary = lessons[index]
		for step: Variant in lesson.get("steps", []):
			var row: Dictionary = step
			if row.has("momentum"):
				game.player.momentum = DeckDuelCatalog.number(row, "momentum", 0)
			if not row.has("enemy"):
				continue
			var want: Array = expected[played]
			played += 1
			var at: int = want[0]
			var mine: StringName = want[1]
			var foe: StringName = want[2]
			var me_pushes: bool = want[3]
			var foe_pushes: bool = want[4]
			var gap: int = want[5]
			assert_eq(index + 1, at, "第 %d 手在第 %d 课" % [played, at])
			var allow: Array = row.get("allow", [])
			if not allow.is_empty():
				assert_eq(StringName(str(allow[0])), mine)
			assert_eq(StringName(str(row["enemy"])), foe)
			assert_true(mine in game.options(game.player), "%s 这一手能出" % mine)
			var result: Dictionary = game.play(mine, foe)
			var push_enemy: int = result["push_enemy"]
			var push_player: int = result["push_player"]
			assert_eq(push_enemy > 0, me_pushes, "第 %d 课 %s：玩家推动" % [at, mine])
			assert_eq(push_player > 0, foe_pushes, "第 %d 课 %s：对手推动" % [at, mine])
			assert_eq(game.distance, gap, "第 %d 课 %s 之后站位" % [at, mine])
			assert_lt(game.balance, table.catalog.param("max_balance", 200), "不到船舷")
	assert_eq(played, expected.size())


## 第 8 课猜错（劈对架）在估值里是输的，流程据此不结算、讲一句再看。
func test_wrong_guess_scores_negative() -> void:
	var table: DeckDuelFlow.Table = DeckDuelTutorial.arranged_table(DeckDuelTutorial.load_script())
	table.game.distance = 1
	var outcome: Dictionary = table.game.preview(&"slash", &"parry")
	assert_true(DeckDuelMatch.score_for(outcome, true) <= 0)
	var right: Dictionary = table.game.preview(&"kick", &"parry")
	assert_gt(DeckDuelMatch.score_for(right, true), 0)


## 整套流程：11 课依次走完，结束页选“开始单挑”后接正式单挑；引导不动主随机流，走完关掉开关。
func test_full_tutorial_then_real_duel() -> void:
	var policy: TutorialPolicy = TutorialPolicy.new([], fail_test)
	policy.guess_wrong = true
	var result: Array = await run_with(policy)
	var session: BattleSession = result[0]
	var service: CombatService = result[2]
	assert_false(service.deck_tutorial, "走完后不再自动出现")
	var toggles: Array[Dictionary] = events(session, &"combat.duel_tutorial")
	assert_eq(toggles.size(), 2)
	var opened: bool = toggles[0]["active"]
	var pack: String = toggles[0]["pack"]
	var closed: bool = toggles[1]["active"]
	assert_true(opened)
	assert_eq(pack, "old_sailor", "对手换成老水手")
	assert_false(closed)
	assert_eq(events(session, &"combat.duel_tutorial_done").size(), 1)
	var deals: Array[Dictionary] = events(session, &"combat.duel_deck_deal")
	assert_eq(deals.size(), 3, "理好的手牌、第 11 课重新发牌、正式单挑")
	var arranged: bool = deals[0]["arranged"]
	var redealt: bool = deals[1]["arranged"]
	assert_true(arranged)
	assert_false(redealt)
	var trace: Array[RngTraceEntry] = session.ctx.rng.main.trace()
	assert_eq(trace.size(), 1, "主随机流只有正式单挑取的一次种子")
	var lessons: Array[int] = []
	var kinds: Array[StringName] = []
	for spec: DeckDuelSpec in policy.specs:
		if spec.tutorial.is_empty():
			continue
		var lesson: int = spec.tutorial["lesson"]
		if not lesson in lessons:
			lessons.append(lesson)
		kinds.append(spec.tutorial["step"])
		var total: int = spec.tutorial["lessons"]
		assert_eq(total, 11)
		var text: String = spec.tutorial["text"]
		assert_false(text.begins_with("ui:"), "文案键都取到了字：%s" % text)
	assert_eq(lessons, [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11])
	assert_true(DeckDuelTutorial.WRONG in kinds, "第 8 课猜错讲一句")
	assert_eq(kinds[-1], DeckDuelTutorial.END)
	assert_true(DeckDuelTutorial.RESULT in kinds, "第 11 课打完弹胜负")
	var asks: Array[DeckDuelSpec] = []
	for spec: DeckDuelSpec in policy.specs:
		if not spec.tutorial.is_empty() and spec.tutorial["step"] == DeckDuelTutorial.ASK:
			asks.append(spec)
	var allow: Array = asks[0].tutorial["allow"]
	assert_eq(allow, ["slash"], "第 2 课只开放劈")
	assert_true(DeckDuelSide.FORWARD in asks[0].actions, "上前、后退照样摆出来（灰显）")
	var real: int = 0
	for spec: DeckDuelSpec in policy.specs:
		if spec.tutorial.is_empty():
			real += 1
	assert_gt(real, 0, "引导之后接着正式单挑")


## 跳过：当场结束引导、记作看过，直接进正式单挑。
func test_skip_goes_straight_to_duel() -> void:
	var policy: TutorialPolicy = TutorialPolicy.new([], fail_test)
	policy.skip_at = 3
	var result: Array = await run_with(policy)
	var session: BattleSession = result[0]
	var service: CombatService = result[2]
	assert_false(service.deck_tutorial)
	assert_eq(events(session, &"combat.duel_tutorial_done").size(), 1)
	var deals: Array[Dictionary] = events(session, &"combat.duel_deck_deal")
	assert_eq(deals.size(), 2, "理好的手牌、正式单挑")
	for spec: DeckDuelSpec in policy.specs:
		if not spec.tutorial.is_empty():
			var lesson: int = spec.tutorial["lesson"]
			assert_lte(lesson, 3)


## 再练一次：整套重来一遍。
func test_again_replays_once() -> void:
	var policy: TutorialPolicy = TutorialPolicy.new([], fail_test)
	policy.again = 1
	var result: Array = await run_with(policy)
	var session: BattleSession = result[0]
	var ends: int = 0
	for spec: DeckDuelSpec in policy.specs:
		if not spec.tutorial.is_empty() and spec.tutorial["step"] == DeckDuelTutorial.END:
			ends += 1
	assert_eq(ends, 2)
	assert_eq(events(session, &"combat.duel_deck_deal").size(), 5, "两遍各两次发牌，加正式单挑")
