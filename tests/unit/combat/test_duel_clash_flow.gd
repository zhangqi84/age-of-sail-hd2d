# 需求：DEC-DUEL-CARDS docs/design/duel-cards.md §1、§7、§11、§12   验收：无（重做稿尚未编验收族）
# 暗牌交锋流程：规则开关、主随机流只取一次种子、起手动作永远与扣牌一致、扣牌询问与取消、
# 皮耶特先看后出、恩斯特推演四选一、打满 20 回合算平局、血量与余额换算、BOSS 与名器配置。
extends GutTest


func duel(
	policy: ClashDuelPolicy,
	catalog: DuelClashCatalog = null,
	hero_stats: Vector2i = Vector2i(50, 10),
	enemy_stats: Vector2i = Vector2i(50, 10)
) -> Array:
	var session: BattleSession = CombatFixture.session([], fail_test, policy)
	var hero: Person = session.state.person(session.state.player.hero_id)
	hero.swordplay = hero_stats.x
	hero.battle_level = hero_stats.y
	var enemy: Person = session.state.person(1)
	enemy.swordplay = enemy_stats.x
	enemy.battle_level = enemy_stats.y
	var service: CombatService = session.services.combat as CombatService
	service.duel_rules = CombatService.DUEL_CARDS
	service.duel_catalog = catalog
	session.ctx.events.set_history_enabled(true)
	session.ctx.rng.main.set_trace(true)
	var setup: DuelSetup = DuelSetup.new()
	setup.opponent_id = 1
	var outcome: DuelOutcome = await service.run_duel(session.ctx, setup)
	return [session, outcome]


## 只有给定牌的卡表：双方牌组都是 deck，不加牌、没有专属卡与 BOSS。
func only(deck: Array[StringName], hero_cards: Array[StringName] = []) -> DuelClashCatalog:
	var catalog: DuelClashCatalog = DuelClashCatalog.standard()
	catalog.base_deck = deck
	for key: StringName in catalog.deck_adds:
		catalog.deck_adds[key] = []
	catalog.heroes = {}
	catalog.bosses = {}
	if not hero_cards.is_empty():
		catalog.heroes[&"original:person:0"] = {"cards": hero_cards}
		catalog.params["hero_unlock_levels"] = [0, 0, 0]
	return catalog


func events(session: BattleSession, type: StringName) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for event: GameEvent in session.ctx.events.history():
		if event.type == type:
			result.append(event.data)
	return result


func card_specs(policy: ClashDuelPolicy) -> Array[DuelClashSpec]:
	var result: Array[DuelClashSpec] = []
	for spec: DuelClashSpec in policy.specs:
		if spec.asking == DuelClashSpec.ASK_CARD:
			result.append(spec)
	return result


## 退役路径专测，随退役删（RC-475：默认已改为甲板读招，暗牌交锋只能显式设置）。
func test_cards_and_classic_stay_switchable() -> void:
	var service: CombatService = CombatService.new()
	service.duel_rules = CombatService.DUEL_CARDS
	assert_eq(service.duel_rules, CombatService.DUEL_CARDS)
	service.duel_rules = CombatService.DUEL_CLASSIC
	assert_eq(service.duel_rules, CombatService.DUEL_CLASSIC)


func test_strong_player_wins_and_main_rng_rolls_once() -> void:
	var policy: ClashDuelPolicy = ClashDuelPolicy.new(ClashDuelPolicy.ATTACK, fail_test)
	var result: Array = await duel(policy, null, Vector2i(100, 30), Vector2i(0, 0))
	var session: BattleSession = result[0]
	var outcome: DuelOutcome = result[1]
	assert_eq(outcome.balance, 200)
	assert_true(outcome.midpoint_success)
	assert_eq(outcome.result_code, 0, "剧情单挑不写海战结果")
	assert_eq(outcome.flow_result.kind, FlowResult.Kind.OK)
	assert_between(outcome.exchanges, 1, 20)
	var trace: Array[RngTraceEntry] = session.ctx.rng.main.trace()
	assert_eq(trace.size(), 1, "单挑只从主随机流取一次种子")
	assert_eq(trace[0].tag, &"duel.card.seed")
	var clashes: Array[Dictionary] = events(session, &"combat.duel_clash")
	assert_gt(clashes.size(), 0)
	var steps: Array[Dictionary] = events(session, &"combat.duel_clash_steps")
	assert_eq(steps.size(), clashes.size(), "每次交锋先发一份逐条明细")
	var details: Array = steps[0]["steps"]
	assert_false(details.is_empty())
	assert_eq(events(session, &"combat.duel_round").size(), clashes.size())
	assert_eq(events(session, &"combat.duel_clash_round").size(), outcome.exchanges)
	var ended: Array[Dictionary] = events(session, &"combat.duel_ended")
	var ended_balance: int = ended[0]["balance"]
	assert_eq(ended_balance, 200)


func test_passive_weak_player_loses() -> void:
	var policy: ClashDuelPolicy = ClashDuelPolicy.new(ClashDuelPolicy.PASS, fail_test)
	var result: Array = await duel(policy, null, Vector2i(0, 0), Vector2i(100, 30))
	var outcome: DuelOutcome = result[1]
	assert_eq(outcome.balance, 0)
	assert_false(outcome.midpoint_success)


func test_same_seed_replays_identically() -> void:
	var first: ClashDuelPolicy = ClashDuelPolicy.new(ClashDuelPolicy.FIRST, fail_test)
	var second: ClashDuelPolicy = ClashDuelPolicy.new(ClashDuelPolicy.FIRST, fail_test)
	var a: Array = await duel(first)
	var b: Array = await duel(second)
	var outcome_a: DuelOutcome = a[1]
	var outcome_b: DuelOutcome = b[1]
	assert_eq(outcome_a.balance, outcome_b.balance)
	assert_eq(outcome_a.exchanges, outcome_b.exchanges)
	assert_eq(first.specs.size(), second.specs.size())
	for index: int in first.specs.size():
		assert_eq(first.specs[index].hand, second.specs[index].hand)
		assert_eq(first.specs[index].tell, second.specs[index].tell)


## §12：起手动作永远与对手扣下的牌一致（不出牌做“守”），每次交锋一段，在玩家扣牌之前。
func test_tell_always_matches_opponent_card() -> void:
	var policy: ClashDuelPolicy = ClashDuelPolicy.new(ClashDuelPolicy.FIRST, fail_test)
	var session: BattleSession = (await duel(policy))[0]
	var catalog: DuelClashCatalog = DuelClashCatalog.standard()
	var tells: Array[Dictionary] = events(session, &"combat.duel_tell")
	var clashes: Array[Dictionary] = events(session, &"combat.duel_clash")
	assert_eq(tells.size(), clashes.size())
	var kinds: Dictionary = {}
	for index: int in clashes.size():
		var picked: Array = clashes[index]["picked"]
		var opponent_card: StringName = picked[1]
		var kind: StringName = tells[index]["kind"]
		var tell_clash: int = tells[index]["clash"]
		var clash: int = clashes[index]["clash"]
		assert_eq(kind, catalog.tell_of(opponent_card))
		assert_eq(tell_clash, clash)
		kinds[kind] = true
	assert_gt(kinds.size(), 1, "对局里出现不止一类起手动作")
	var specs: Array[DuelClashSpec] = card_specs(policy)
	for index: int in specs.size():
		var told: StringName = tells[index]["kind"]
		assert_eq(specs[index].tell, told, "询问里带的是本次交锋的起手动作")
		assert_false(specs[index].revealed)


func test_round_cap_is_draw_and_spec_shape() -> void:
	var guard: Array[StringName] = [&"parry", &"parry", &"parry", &"parry", &"parry"]
	var policy: ClashDuelPolicy = ClashDuelPolicy.new(ClashDuelPolicy.PASS, fail_test)
	var result: Array = await duel(policy, only(guard))
	var session: BattleSession = result[0]
	var outcome: DuelOutcome = result[1]
	# 打满 20 回合双方都没清零：平局，结果码 0；血量相同余额 100。
	assert_eq(outcome.exchanges, 20)
	assert_eq(outcome.balance, 100)
	assert_false(outcome.midpoint_success)
	assert_eq(outcome.result_code, 0)
	assert_eq(events(session, &"combat.duel_clash").size(), 60)
	var specs: Array[DuelClashSpec] = card_specs(policy)
	assert_eq(specs.size(), 60)
	assert_eq(specs[0].hand.size(), 5)
	assert_eq(specs[0].energy, 3)
	assert_eq(specs[0].max_rounds, 20)
	assert_eq([specs[0].player_hp, specs[0].opponent_hp, specs[0].max_hp], [200, 200, 200])
	assert_eq([specs[0].clash, specs[1].clash, specs[2].clash, specs[3].clash], [0, 1, 2, 0])
	# 先手每回合轮流；剑术相同时玩家先拿。
	assert_eq([specs[0].player_priority, specs[3].player_priority], [true, false])
	assert_eq(specs[0].opponent_hand_count, 5)
	assert_eq(specs[0].kinds[0], DuelClashCatalog.GUARD)
	assert_eq([specs[0].costs[0], specs[0].blocks[0], specs[0].hits[0]], [1, 10, 0])


func test_cancel_asks_again_without_change() -> void:
	var policy: ClashDuelPolicy = ClashDuelPolicy.new(ClashDuelPolicy.PASS, fail_test)
	policy.cancel_first = true
	await duel(policy, only([&"parry", &"parry", &"parry", &"parry", &"parry"]))
	assert_eq([policy.specs[0].round_number, policy.specs[0].clash], [1, 0])
	assert_eq([policy.specs[1].round_number, policy.specs[1].clash], [1, 0])
	assert_eq(policy.specs[1].hand, policy.specs[0].hand)
	assert_eq(policy.specs[1].tell, policy.specs[0].tell, "取消不让对手重新扣牌")


## §11.3 皮耶特“鉴定”：本回合剩下的交锋先看对手扣下的牌再出。
func test_appraise_reveals_opponent_card() -> void:
	var deck: Array[StringName] = [&"thrust", &"parry", &"thrust", &"parry", &"focus"]
	var catalog: DuelClashCatalog = only(deck, [&"p_appraise"] as Array[StringName])
	catalog.params["hand_size"] = 6
	var policy: ClashDuelPolicy = ClashDuelPolicy.new(ClashDuelPolicy.FIRST, fail_test)
	policy.opening = [&"p_appraise"]
	var session: BattleSession = (await duel(policy, catalog))[0]
	var clashes: Array[Dictionary] = events(session, &"combat.duel_clash")
	var specs: Array[DuelClashSpec] = card_specs(policy)
	var seen: int = 0
	for index: int in specs.size():
		if not specs[index].revealed:
			continue
		seen += 1
		var picked: Array = clashes[index]["picked"]
		var opponent_card: StringName = picked[1]
		assert_eq(specs[index].revealed_card, opponent_card, "看到的就是对手扣下的牌")
		var earlier: Array = clashes[index - 1]["picked"]
		var earlier_card: StringName = earlier[0]
		var after_appraise: bool = earlier_card == &"p_appraise" or specs[index - 1].revealed
		assert_true(after_appraise, "鉴定之后才看得到")
	assert_gt(seen, 0)


## §11.3 恩斯特“推演”：打出时问四选一，取消退回扣牌；下一次交锋按原来扣下的牌判猜中。
func test_predict_asks_kind_and_judges_next_clash() -> void:
	var deck: Array[StringName] = [&"thrust", &"parry", &"thrust", &"parry"]
	var catalog: DuelClashCatalog = only(deck, [&"e_predict"] as Array[StringName])
	var policy: ClashDuelPolicy = ClashDuelPolicy.new(ClashDuelPolicy.FIRST, fail_test)
	policy.opening = [&"e_predict"]
	policy.predict_answer = -1
	var session: BattleSession = (await duel(policy, catalog))[0]
	var asked: Array[DuelClashSpec] = []
	for index: int in policy.specs.size():
		var spec: DuelClashSpec = policy.specs[index]
		if spec.asking == DuelClashSpec.ASK_PREDICT:
			asked.append(spec)
			assert_eq(spec.predict_card, &"e_predict")
			assert_eq(policy.specs[index - 1].asking, DuelClashSpec.ASK_CARD)
	assert_gt(asked.size(), 1, "第一次取消后退回扣牌再问")
	var clashes: Array[Dictionary] = events(session, &"combat.duel_clash")
	var judged: int = 0
	for index: int in range(1, clashes.size()):
		var before: Array = clashes[index - 1]["picked"]
		if before[0] != &"e_predict" or clashes[index]["round"] != clashes[index - 1]["round"]:
			continue
		var picked: Array = clashes[index]["picked"]
		var opponent_card: StringName = picked[1]
		var hit: bool = catalog.kind_of(opponent_card) == DuelClashCatalog.ATTACK
		var predicted: Array = clashes[index]["predicted"]
		var judged_hit: bool = predicted[0]
		assert_eq(judged_hit, hit)
		judged += 1
	assert_gt(judged, 0)


func table(player_side: int = 0) -> DuelClashFlow.Table:
	var result: DuelClashFlow.Table = DuelClashFlow.Table.new()
	result.catalog = DuelClashCatalog.standard()
	result.player_side = player_side
	result.player = DuelClashSide.new()
	result.opponent = DuelClashSide.new()
	return result


func test_hp_maps_to_balance_both_sides() -> void:
	var t: DuelClashFlow.Table = table()
	DuelClashFlow.open_hp(t, 100)
	assert_eq([t.player.hp, t.opponent.hp], [200, 200])
	t.opponent.hp = 140
	assert_eq(DuelClashFlow.balance_of(t), 130)
	t.player.hp = 110
	assert_eq(DuelClashFlow.balance_of(t), 85)
	t.opponent.hp = 2
	assert_eq(DuelClashFlow.balance_of(t), 154)
	t.player.hp = 200
	t.opponent.hp = 1
	assert_eq(DuelClashFlow.balance_of(t), 199, "对手剩 1 点血时余额裁到 199")
	t.opponent.hp = -5
	assert_eq(DuelClashFlow.balance_of(t), 200)
	t.player.hp = 0
	assert_eq(DuelClashFlow.balance_of(t), 100, "同时清零算平局")
	t.player.hp = -3
	t.opponent.hp = 50
	assert_eq(DuelClashFlow.balance_of(t), 0)
	# 玩家在边 1（mode 0）时余额方向反过来。
	var mirrored: DuelClashFlow.Table = table(1)
	DuelClashFlow.open_hp(mirrored, 100)
	mirrored.opponent.hp = 140
	assert_eq(DuelClashFlow.balance_of(mirrored), 70)
	mirrored.opponent.hp = 0
	assert_eq(DuelClashFlow.balance_of(mirrored), 0)


func test_resumed_balance_restores_hp() -> void:
	var resumed: DuelClashFlow.Table = table()
	DuelClashFlow.open_hp(resumed, 140)
	assert_eq([resumed.player.hp, resumed.opponent.hp], [200, 120])
	DuelClashFlow.open_hp(resumed, 70)
	assert_eq([resumed.player.hp, resumed.opponent.hp], [140, 200])
	var flipped: DuelClashFlow.Table = table(1)
	DuelClashFlow.open_hp(flipped, 70)
	assert_eq([flipped.player.hp, flipped.opponent.hp], [200, 140])


## §6.2、§11.4：普通对手的名器只按数值；人物 60 是刺客、海盗首领按海战判定配魔刀；玩家名器生效。
func test_open_configures_bosses_and_player_gear() -> void:
	var policy: ClashDuelPolicy = ClashDuelPolicy.new(ClashDuelPolicy.PASS, fail_test)
	var session: BattleSession = CombatFixture.session([], fail_test, policy)
	var player: DuelFighter = DuelFighter.new()
	player.person_id = 0
	player.item_keys = [&"original:item:75"]
	var rival: DuelFighter = DuelFighter.new()
	rival.person_id = 60
	rival.battle_level = 16
	rival.item_keys = [&"original:item:11"]
	var setup: DuelSetup = DuelSetup.new()
	var t: DuelClashFlow.Table = DuelClashFlow.open(session, setup, player, rival)
	assert_eq(t.player.int_fx("hit_cap"), 5, "玩家穿圣骑士甲")
	assert_true(t.opponent.deck.has(&"x_venom") and t.opponent.deck.has(&"x_shadow"))
	assert_eq(t.opponent.int_fx("execute_below"), 30)
	assert_false(t.opponent.fx.has("card_damage_permille"), "普通装备表里的青龙偃月刀只算数值")
	assert_eq([t.player.hp, t.opponent.hp], [200, 200])
	assert_eq(t.player.draw.size(), t.player.deck.size())
	var pirate_setup: DuelSetup = DuelSetup.new()
	pirate_setup.pirate_leader = true
	var common: DuelFighter = DuelFighter.new()
	common.person_id = 9
	var lord: DuelClashFlow.Table = DuelClashFlow.open(session, pirate_setup, player, common)
	assert_true(lord.opponent.deck.has(&"r_storm"))
	assert_eq(lord.opponent.int_fx("on_hit_vulnerable"), 1, "海盗首领配魔刀")
	assert_eq(lord.opponent.weapon, 30)


## 奥义特写：卡表按主角登记 closeup，询问给出奥义标记，结算明细带双方特写键与亮出的牌。
func test_ult_reports_closeup_key_and_flags_hand() -> void:
	var standard: DuelClashCatalog = DuelClashCatalog.standard()
	assert_eq(standard.closeup_of(&"j_ult"), &"joao")
	assert_eq(standard.closeup_of(&"e_ult"), &"ernst")
	assert_eq(standard.closeup_of(&"j_cross"), &"", "不是奥义没有特写")
	assert_eq(standard.closeup_of(&"x_venom"), &"")
	var catalog: DuelClashCatalog = only([&"thrust", &"thrust", &"parry", &"parry"], [&"j_ult"])
	catalog.heroes[&"original:person:0"]["closeup"] = &"joao"
	var policy: ClashDuelPolicy = ClashDuelPolicy.new(ClashDuelPolicy.ATTACK, fail_test)
	policy.catalog = catalog
	policy.opening = [&"j_ult"]
	var result: Array = await duel(policy, catalog)
	var session: BattleSession = result[0]
	var flagged: bool = false
	for spec: DuelClashSpec in card_specs(policy):
		assert_eq(spec.ults.size(), spec.hand.size())
		var at: int = spec.hand.find(&"j_ult")
		if at >= 0:
			flagged = spec.ults[at]
	assert_true(flagged, "手里的奥义卡标成奥义")
	var ults: Array[Dictionary] = []
	for steps: Dictionary in events(session, &"combat.duel_clash_steps"):
		var finals: Array = steps["final"]
		var closeups: Array = steps["closeups"]
		assert_eq(closeups.size(), 2)
		if finals[0] == &"j_ult":
			assert_eq(closeups, [&"joao", &""])
			ults.append(steps)
	assert_eq(ults.size(), 1, "奥义每局只打出一次，只放一次特写")
