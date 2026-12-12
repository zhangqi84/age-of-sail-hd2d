# 需求：单挑甲板读招（用户 2026-11-09 定 v3）   验收：无（docs/design/duel-deck.md §1、§9 的流程用例）
# 甲板读招流程：规则开关、主随机流只取一次种子、发牌事件、取消重问、余额按边换算、看破与推演、动作映射。
extends GutTest


func duel(policy: DeckDuelPolicy, hero_stats: Vector2i, enemy_stats: Vector2i) -> Array:
	var session: BattleSession = CombatFixture.session([], fail_test, policy)
	var hero: Person = session.state.person(session.state.player.hero_id)
	hero.swordplay = hero_stats.x
	hero.battle_level = hero_stats.y
	var enemy: Person = session.state.person(1)
	enemy.swordplay = enemy_stats.x
	enemy.battle_level = enemy_stats.y
	var service: CombatService = session.services.combat as CombatService
	service.duel_rules = CombatService.DUEL_DECK
	session.ctx.events.set_history_enabled(true)
	session.ctx.rng.main.set_trace(true)
	var setup: DuelSetup = DuelSetup.new()
	setup.opponent_id = 1
	var outcome: DuelOutcome = await service.run_duel(session.ctx, setup)
	return [session, outcome]


func events(session: BattleSession, type: StringName) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for event: GameEvent in session.ctx.events.history():
		if event.type == type:
			result.append(event.data)
	return result


func test_strong_player_wins_and_main_rng_rolls_once() -> void:
	var policy: DeckDuelPolicy = DeckDuelPolicy.new([], fail_test)
	policy.cancel_first = true
	var result: Array = await duel(policy, Vector2i(100, 30), Vector2i(0, 0))
	var session: BattleSession = result[0]
	var outcome: DuelOutcome = result[1]
	assert_gt(outcome.balance, 100, "强者推得动")
	assert_eq(outcome.flow_result.kind, FlowResult.Kind.OK)
	assert_eq(outcome.result_code, 0, "剧情单挑不写海战结果")
	var trace: Array[RngTraceEntry] = session.ctx.rng.main.trace()
	assert_eq(trace.size(), 1, "单挑只从主随机流取一次种子")
	assert_eq(trace[0].tag, &"duel.deck.seed")
	var deals: Array[Dictionary] = events(session, &"combat.duel_deck_deal")
	assert_eq(deals.size(), 1)
	var enemy_count: int = deals[0]["enemy_count"]
	assert_eq(enemy_count, 10, "对手 10 张")
	var exchanges: Array[Dictionary] = events(session, &"combat.duel_deck_exchange")
	assert_eq(exchanges.size(), outcome.exchanges)
	assert_eq(policy.specs.size(), outcome.exchanges + 2, "第一次取消后再问一次，终局再确认一次")
	var last: DeckDuelSpec = policy.specs[-1]
	assert_eq(last.finished, 1 if outcome.balance > 100 else -1, "终局确认带胜负")
	assert_ne(last.end_reason, &"")
	var first: DeckDuelSpec = policy.specs[0]
	assert_eq(first.distance, 3, "开局两步之外")
	assert_eq(first.enemy_hand_count, 10)
	assert_eq(first.hand.size(), 10 + first.extras.size(), "发 10 张再加额外牌")
	assert_true(first.extras.count(&"thrust") >= 2, "30 级两张等级牌")
	assert_true(DeckDuelSide.FORWARD in first.actions)
	assert_eq(events(session, &"combat.duel_tell").size(), outcome.exchanges)


func test_player_on_side_one_mirrors_balance() -> void:
	var table: DeckDuelFlow.Table = DeckDuelFlow.Table.new()
	table.player_side = 1
	assert_eq(DeckDuelFlow.original_balance(table, 150), 50)
	table.player_side = 0
	assert_eq(DeckDuelFlow.original_balance(table, 150), 150)


func test_reveal_and_narrow_skills() -> void:
	var table: DeckDuelFlow.Table = _table(&"original:person:0", 10)
	var seen: Array[StringName] = DeckDuelFlow._use_skill(table, &"slash")
	assert_true(&"slash" in seen, "看破的范围里有真招")
	for key: StringName in seen:
		var kind: StringName = DeckDuelAi.category(table.game.enemy.card(key))
		assert_eq(kind, DeckDuelAi.TELL_ATTACK, "看破只亮真实类别（攻）")
	assert_eq(table.game.player.skill_uses, 0)
	assert_true(DeckDuelFlow._use_skill(table, &"slash").is_empty(), "次数用完")
	var ernst: DeckDuelFlow.Table = _table(&"original:person:3", 10)
	var narrowed: Array[StringName] = DeckDuelFlow._use_skill(ernst, &"heavy")
	assert_eq(narrowed.size(), 2, "推演缩到两种")
	assert_true(&"heavy" in narrowed, "真招必在其中")
	var spec: DeckDuelSpec = DeckDuelFlow.turn_spec(ernst, &"attack")
	assert_eq(spec.skill_active, &"narrow")
	assert_eq(spec.skill_uses, 0, "推演每局 1 次，已用掉")


func test_round_event_maps_cards_to_existing_moves() -> void:
	var table: DeckDuelFlow.Table = _table(&"", 10)
	var game: DeckDuelMatch = table.game
	game.distance = 1
	game.player.hand = [&"heavy"]
	game.enemy.hand = [&"parry"]
	var result: Dictionary = game.play(&"heavy", &"parry")
	var data: Dictionary = DeckDuelFlow._round_event(table, result, game.balance)
	var actions: Array = data["actions"]
	var attack: int = actions[0]
	var defense: int = actions[1]
	assert_eq(attack, 2, "重劈播力劈")
	assert_eq(defense, 0, "架播化解")
	var damage: int = data["damage"]
	assert_gt(damage, 0)
	var still: Dictionary = DeckDuelRules.resolve(game.player, game.enemy, 3, &"back", &"back")
	still.merge({"push_enemy": 0, "push_player": 0}, true)
	var idle: Dictionary = DeckDuelFlow._round_event(table, still, 100)
	var none: Array = idle["actions"]
	assert_true(none.is_empty(), "双方走步只刷新余额")


func _table(hero: StringName, level: int) -> DeckDuelFlow.Table:
	var table: DeckDuelFlow.Table = DeckDuelFlow.Table.new()
	table.catalog = DeckDuelCatalog.load_default()
	table.rng = GameRng.create_ext(7)
	var me: DeckDuelSide = DeckDuelSide.make(table.catalog, 60, level, 0, 0)
	if hero != &"":
		me.set_hero(hero)
	var foe: DeckDuelSide = DeckDuelSide.make(table.catalog, 60, level, 0, 0)
	table.game = DeckDuelMatch.new(table.catalog, me, foe)
	table.game.deal(table.rng)
	return table
