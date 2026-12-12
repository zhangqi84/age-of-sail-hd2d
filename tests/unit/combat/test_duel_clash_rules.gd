# 需求：DEC-DUEL-CARDS docs/design/duel-cards.md §1–§6、§11   验收：无（重做稿尚未编验收族）
# 暗牌交锋的纯规则：牌组与加牌、专属卡解锁、名器与 BOSS、单段伤害、交锋结算顺序、先手权、
# 两种格挡、化解反击、闪躲、佯攻、作废、掉包（Q24 A：6 伤害、不退气）、偷牌、推演、奥义移出、对手 AI。
extends GutTest

var catalog: DuelClashCatalog
var rng: GameRng


func before_each() -> void:
	catalog = DuelClashCatalog.standard()
	rng = GameRng.create_ext(12345)


## 无属性加成的一方：剑术 0、武器 0、护具 0，满血、满气。
func _bare(hand: Array[StringName] = []) -> DuelClashSide:
	var side: DuelClashSide = DuelClashSide.new()
	side.hp = 200
	side.energy = 3
	side.hand = hand.duplicate()
	side.last_round = [&"", &"", &""]
	side.this_round = [&"", &"", &""]
	return side


func _fighter(swordplay: int, level: int, family: int = 0, weapon: int = 0) -> DuelFighter:
	var result: DuelFighter = DuelFighter.new()
	result.swordplay = swordplay
	result.battle_level = level
	result.family = family
	result.weapon = weapon
	return result


func _gear(key: StringName) -> Dictionary:
	var entry: Dictionary = catalog.gear[key]
	return entry


func _count(cards: Array[StringName], id: StringName) -> int:
	return cards.count(id)


func test_deck_adds_one_card_every_15_levels_by_personality() -> void:
	var base: Array[StringName] = DuelClashRules.deck_for(catalog, 14, DuelClashCatalog.BALANCED)
	assert_eq(base.size(), 10)
	assert_eq(
		[
			_count(base, &"thrust"),
			_count(base, &"parry"),
			_count(base, &"cleave"),
			_count(base, &"dodge")
		],
		[4, 4, 1, 1]
	)
	var fifteen: Array[StringName] = DuelClashRules.deck_for(catalog, 15, DuelClashCatalog.BALANCED)
	assert_eq(fifteen.size(), 11)
	assert_eq(fifteen[10], &"slash")
	assert_eq(_count(fifteen, &"thrust"), 4, "加牌不换掉劈刺（Q18 B）")
	var thirty: Array[StringName] = DuelClashRules.deck_for(catalog, 30, DuelClashCatalog.DEFENSIVE)
	assert_eq(thirty.slice(10), [&"block", &"feint"] as Array[StringName])
	var many: Array[StringName] = DuelClashRules.deck_for(catalog, 99, DuelClashCatalog.AGGRESSIVE)
	assert_eq(
		many.slice(10), [&"slash", &"focus", &"feint", &"block"] as Array[StringName], "加到加牌表用完为止"
	)


func test_hero_cards_unlock_at_10_20_30() -> void:
	var key: StringName = &"original:person:1"
	assert_eq(DuelClashRules.hero_cards(catalog, key, 9), [] as Array[StringName])
	assert_eq(DuelClashRules.hero_cards(catalog, key, 10), [&"c_vendetta"] as Array[StringName])
	assert_eq(DuelClashRules.hero_cards(catalog, key, 29).size(), 2)
	assert_eq(
		DuelClashRules.hero_cards(catalog, key, 30),
		[&"c_vendetta", &"c_flurry", &"c_ult"] as Array[StringName]
	)
	assert_eq(DuelClashRules.hero_cards(catalog, &"original:person:99", 30).size(), 0)


func test_build_strength_gear_hero_and_boss() -> void:
	var none: Array[StringName] = []
	assert_eq(DuelClashRules.build(catalog, _fighter(100, 0), &"x", none).strength, 2)
	assert_eq(DuelClashRules.build(catalog, _fighter(49, 0), &"x", none).strength, 0)
	assert_eq(DuelClashRules.build(catalog, _fighter(75, 0), &"x", none).strength, 1)
	# 恩斯特 10 级：带推演与“推演有据”被动。
	var ernst: DuelClashSide = DuelClashRules.build(
		catalog, _fighter(53, 10), &"original:person:3", none
	)
	assert_eq(ernst.deck.size(), 11)
	assert_true(ernst.deck.has(&"e_predict"))
	assert_true(ernst.bool_fx("predict_refund"))
	# 白虎半月刀：横斩 3 段、牌组多一张横斩；破坏神宝剑登记为无系 40 的武器。
	var tiger: DuelClashSide = DuelClashRules.build(
		catalog, _fighter(50, 0, 3, 25), &"x", [&"original:item:26"] as Array[StringName]
	)
	assert_eq(_count(tiger.deck, &"slash"), 1)
	assert_eq(DuelClashRules.hits_of(catalog, tiger, &"slash"), 3)
	var ruin: DuelClashSide = DuelClashRules.build(
		catalog, _fighter(50, 0, 2, 10), &"x", [&"original:item:96"] as Array[StringName]
	)
	assert_eq([ruin.family, ruin.weapon], [0, 40])
	assert_true(ruin.bool_fx("pierce"))
	# 海盗首领：乱刃、劫掠、魔刀（横斩系 30）、亡命，好攻。
	var pirate: DuelClashSide = DuelClashRules.build(
		catalog, _fighter(85, 22), &"original:person:7", none, DuelClashCatalog.PIRATE_LORD
	)
	assert_true(pirate.deck.has(&"r_storm") and pirate.deck.has(&"r_plunder"))
	assert_eq([pirate.family, pirate.weapon], [2, 30])
	assert_eq(pirate.int_fx("on_hit_vulnerable"), 1)
	assert_eq(pirate.int_fx("desperate_strength"), 2)
	assert_eq(pirate.personality, DuelClashCatalog.AGGRESSIVE)
	assert_eq(pirate.deck.slice(10, 11), [&"slash"] as Array[StringName], "好攻加牌顺序")


func test_hit_damage_formula() -> void:
	var a: DuelClashSide = _bare()
	var b: DuelClashSide = _bare()
	a.strength = 2
	a.weapon = 20
	a.family = 1
	# 劈刺：12 + 力量 2 + 武器 20÷10 + 同系 3。
	assert_eq(DuelClashRules.hit_damage(catalog, a, b, &"thrust"), 19)
	# 横斩：同系 +3 只加第一段（Q9）。
	a.family = 2
	assert_eq(DuelClashRules.hit_damage(catalog, a, b, &"slash", true), 13)
	assert_eq(DuelClashRules.hit_damage(catalog, a, b, &"slash", false), 10)
	a.weak = 1
	assert_eq(DuelClashRules.hit_damage(catalog, a, b, &"thrust"), 12, "16 × 0.75")
	b.vulnerable = 1
	assert_eq(DuelClashRules.hit_damage(catalog, a, b, &"thrust"), 18, "16 × 0.75 × 1.5")
	var blade: DuelClashSide = _bare()
	blade.merge_fx(_gear(&"original:item:73"))
	assert_eq(DuelClashRules.hit_damage(catalog, blade, _bare(), &"thrust"), 18, "村正 ×1.5")
	var dragon: DuelClashSide = _bare()
	dragon.merge_fx(_gear(&"original:item:11"))
	assert_eq(DuelClashRules.hit_damage(catalog, dragon, _bare(), &"cleave"), 36)
	assert_eq(DuelClashRules.cost_of(catalog, dragon, &"cleave"), 1)


func test_parry_blocks_this_clash_and_ripostes_fully_blocked_hits() -> void:
	var a: DuelClashSide = _bare([&"slash"] as Array[StringName])
	var b: DuelClashSide = _bare([&"parry"] as Array[StringName])
	var clash: DuelClashRules.Clash = DuelClashRules.resolve(catalog, a, b, &"slash", &"parry", rng)
	# 第一段 6 全挡 → 反击 4；第二段 6 只剩 4 格挡 → 掉 2。
	assert_eq(b.hp, 198)
	assert_eq(a.hp, 196)
	assert_eq(clash.lost, [4, 2] as Array[int])
	assert_eq(b.clash_block, 0, "交锋格挡用完作废")
	assert_eq([a.energy, b.energy], [2, 2])
	assert_eq(a.discard, [&"slash"] as Array[StringName])


func test_round_block_persists_across_clashes_clash_block_does_not() -> void:
	var a: DuelClashSide = _bare([&"thrust", &"thrust"] as Array[StringName])
	var b: DuelClashSide = _bare([&"parry"] as Array[StringName])
	b.armor = 50
	b.draw = [&"parry"]
	DuelClashRules.begin_round(catalog, b, rng)
	assert_eq(b.block, 5, "护具 50 ÷ 10")
	DuelClashRules.resolve(catalog, a, b, &"thrust", &"parry", rng)
	assert_eq(b.hp, 200, "先扣交锋格挡 10，再扣回合格挡 2")
	assert_eq(b.block, 3)
	DuelClashRules.resolve(catalog, a, b, &"thrust", &"", rng)
	assert_eq(b.hp, 191)
	assert_eq(b.block, 0)


func test_dodge_evades_or_draws() -> void:
	var a: DuelClashSide = _bare([&"cleave"] as Array[StringName])
	var b: DuelClashSide = _bare([&"dodge"] as Array[StringName])
	DuelClashRules.resolve(catalog, a, b, &"cleave", &"dodge", rng)
	assert_eq(b.hp, 200)
	assert_eq(b.vulnerable, 0, "落空的力劈不给破绽")
	var c: DuelClashSide = _bare([&"dodge"] as Array[StringName])
	c.draw = [&"focus"]
	DuelClashRules.resolve(catalog, _bare(), c, &"", &"dodge", rng)
	assert_eq(c.hand, [&"focus"] as Array[StringName], "对手没出攻击就抽 1 张")


func test_priority_lead_knockout_cancels_follow_attack() -> void:
	var a: DuelClashSide = _bare([&"thrust"] as Array[StringName])
	var b: DuelClashSide = _bare([&"thrust"] as Array[StringName])
	a.hp = 10
	b.priority = true
	var clash: DuelClashRules.Clash = DuelClashRules.resolve(
		catalog, a, b, &"thrust", &"thrust", rng
	)
	assert_eq(clash.lead, 1)
	assert_eq(a.hp, -2)
	assert_eq(b.hp, 200, "先手方一击打倒对方，对方这一招不生效")
	# 没打倒时双方照常换血。
	var c: DuelClashSide = _bare([&"thrust"] as Array[StringName])
	var d: DuelClashSide = _bare([&"thrust"] as Array[StringName])
	c.priority = true
	DuelClashRules.resolve(catalog, c, d, &"thrust", &"thrust", rng)
	assert_eq([c.hp, d.hp], [188, 188])


func test_feint_weakens_and_exposes_guard() -> void:
	var a: DuelClashSide = _bare([&"feint"] as Array[StringName])
	var b: DuelClashSide = _bare([&"parry"] as Array[StringName])
	DuelClashRules.resolve(catalog, a, b, &"feint", &"parry", rng)
	assert_eq([b.weak, b.vulnerable], [2, 1])
	var c: DuelClashSide = _bare([&"feint"] as Array[StringName])
	var d: DuelClashSide = _bare([&"thrust"] as Array[StringName])
	DuelClashRules.resolve(catalog, c, d, &"feint", &"thrust", rng)
	assert_eq([d.weak, d.vulnerable], [2, 0])
	assert_eq(c.hp, 191, "佯攻在技巧阶段结算，当场让这一刀只剩 12 × 0.75")


func test_holy_armor_caps_every_hit_even_piercing() -> void:
	var a: DuelClashSide = _bare([&"cleave"] as Array[StringName])
	a.merge_fx(_gear(&"original:item:96"))
	var b: DuelClashSide = _bare()
	b.merge_fx(_gear(&"original:item:75"))
	b.block = 20
	DuelClashRules.resolve(catalog, a, b, &"cleave", &"", rng)
	assert_eq(b.hp, 195)
	assert_eq(b.block, 20, "无视格挡：格挡不被消耗")


func test_swap_deals_6_keeps_paid_energy_and_draws_replacement_from_hand() -> void:
	var a: DuelClashSide = _bare([&"a_swap"] as Array[StringName])
	var b: DuelClashSide = _bare([&"cleave", &"focus"] as Array[StringName])
	var clash: DuelClashRules.Clash = DuelClashRules.resolve(
		catalog, a, b, &"a_swap", &"cleave", rng
	)
	assert_eq(clash.picked[1], &"cleave")
	assert_eq(clash.final[1], &"focus", "换成他手里随机一张")
	assert_eq(b.energy, 1, "换下的力劈已付的 2 气不退，换上的不另付气")
	assert_eq(b.hand, [] as Array[StringName])
	assert_eq(b.discard, [&"cleave", &"focus"] as Array[StringName])
	assert_eq(b.strength, 2, "换上的蓄势照常结算")
	assert_eq(b.hp, 194, "掉包 6 伤害（Q24 A）")
	assert_eq(a.hp, 200)


func test_predict_hit_halves_and_refunds_for_ernst() -> void:
	var a: DuelClashSide = _bare([&"e_predict", &"thrust"] as Array[StringName])
	var ernst: Dictionary = catalog.heroes[&"original:person:3"]
	var passive: Dictionary = ernst["passive"]
	a.merge_fx(passive)
	a.draw = [&"parry"]
	a.predict_kind = DuelClashCatalog.ATTACK
	var b: DuelClashSide = _bare([&"focus", &"thrust"] as Array[StringName])
	DuelClashRules.resolve(catalog, a, b, &"e_predict", &"focus", rng)
	assert_true(a.predict)
	assert_eq(a.energy, 2)
	var clash: DuelClashRules.Clash = DuelClashRules.resolve(catalog, a, b, &"", &"thrust", rng)
	assert_eq(clash.predicted, [true, false] as Array[bool])
	assert_true(a.predicted_hit)
	assert_false(a.predict)
	assert_eq(a.energy, 3, "推演有据：猜中回 1 气")
	assert_true(a.hand.has(&"parry"), "推演有据：猜中抽 1 张")
	# 对手力量 2：(12 + 2) ÷ 2。
	assert_eq(a.hp, 193)
	# 猜错不触发。
	var c: DuelClashSide = _bare()
	c.predict = true
	c.predict_kind = DuelClashCatalog.GUARD
	var d: DuelClashSide = _bare([&"thrust"] as Array[StringName])
	var miss: DuelClashRules.Clash = DuelClashRules.resolve(catalog, c, d, &"", &"thrust", rng)
	assert_eq(miss.predicted, [false, false] as Array[bool])
	assert_eq(c.hp, 188)


func test_predict_pass_guess_counts() -> void:
	var a: DuelClashSide = _bare()
	a.predict = true
	a.predict_kind = DuelClashCatalog.PASS
	var clash: DuelClashRules.Clash = DuelClashRules.resolve(catalog, a, _bare(), &"", &"", rng)
	assert_eq(clash.predicted[0], true, "推演可以猜“不出”")


func test_negate_steal_and_ultimate_leaves_the_game() -> void:
	var a: DuelClashSide = _bare([&"e_ult", &"thrust"] as Array[StringName])
	var b: DuelClashSide = _bare([&"focus", &"thrust"] as Array[StringName])
	DuelClashRules.resolve(catalog, a, b, &"e_ult", &"focus", rng)
	assert_eq(b.strength, 2, "经纬管本回合剩下的交锋，本次不作废")
	assert_eq(b.hp, 190)
	assert_eq(a.exhausted, [&"e_ult"] as Array[StringName])
	assert_false(a.discard.has(&"e_ult"), "奥义不进弃牌堆")
	var later: DuelClashRules.Clash = DuelClashRules.resolve(catalog, a, b, &"", &"thrust", rng)
	assert_eq(later.final[1], &"", "之后对手扣下的牌作废")
	assert_eq(a.hp, 200)
	assert_eq(b.energy, 1, "作废不退气")
	# 瞒天过海：对手的力劈作废，按自己的数值打回去。
	var c: DuelClashSide = _bare([&"a_ult"] as Array[StringName])
	var d: DuelClashSide = _bare([&"cleave"] as Array[StringName])
	var stolen: DuelClashRules.Clash = DuelClashRules.resolve(
		catalog, c, d, &"a_ult", &"cleave", rng
	)
	assert_eq(stolen.stolen, [&"cleave", &""] as Array[StringName])
	assert_eq([c.hp, d.hp], [200, 182])
	assert_eq(d.vulnerable, 2)


func test_pietro_appraise_reveals_rest_of_round() -> void:
	var a: DuelClashSide = _bare([&"p_appraise"] as Array[StringName])
	DuelClashRules.resolve(catalog, a, _bare(), &"p_appraise", &"", rng)
	assert_true(a.reveal)
	a.draw = []
	DuelClashRules.begin_round(catalog, a, rng)
	assert_false(a.reveal, "只管本回合")


func test_ai_takes_lethal_and_scores_with_integers() -> void:
	catalog.ai["best_percent"] = 100
	var me: DuelClashSide = _bare([&"parry", &"focus", &"thrust"] as Array[StringName])
	var foe: DuelClashSide = _bare([&"thrust"] as Array[StringName])
	foe.hp = 10
	assert_eq(DuelClashAi.choose(catalog, me, foe, 0, 1, rng), &"thrust")
	assert_gt(DuelClashAi.score(catalog, me, foe, &"thrust", 0, 1), 10000, "能打死对方 +100 分")
	# 没气不出；气不够撑满剩余交锋时“不出”有 0.5 分。
	me.energy = 0
	assert_eq(DuelClashAi.choose(catalog, me, foe, 0, 1, rng), &"")
	assert_eq(DuelClashAi.score(catalog, me, foe, &"", 1, 1), 50)


func test_ai_reads_revealed_card() -> void:
	catalog.ai["best_percent"] = 100
	var me: DuelClashSide = _bare([&"parry", &"dodge"] as Array[StringName])
	var foe: DuelClashSide = _bare([&"cleave"] as Array[StringName])
	foe.energy = 3
	# 看到对方出力劈（18）：闪躲整段落空，比化解挡 10 更值。
	assert_eq(DuelClashAi.choose(catalog, me, foe, 0, 1, rng, true, &"cleave"), &"dodge")
	# 看到对方不出：守招都不值，闪躲改成抽牌也只 3 分，仍比化解高。
	assert_eq(DuelClashAi.choose(catalog, me, foe, 0, 1, rng, true, &""), &"dodge")


## §9.1 结算演出：逐条明细按“作废与掉包 → 技巧 → 守招 → 攻招 → 交锋格挡作废”排，带格挡吸收量与实际掉血。
func test_clash_steps_follow_resolution_order() -> void:
	var a: DuelClashSide = _bare([&"slash"] as Array[StringName])
	var b: DuelClashSide = _bare([&"parry"] as Array[StringName])
	var clash: DuelClashRules.Clash = DuelClashRules.resolve(catalog, a, b, &"slash", &"parry", rng)
	var effects: Array[StringName] = []
	for step: Dictionary in clash.steps:
		effects.append(step["effect"])
	assert_eq(effects, [&"block", &"hit", &"riposte", &"hit"] as Array[StringName])
	var guard: Dictionary = clash.steps[0]
	assert_eq(
		[guard["phase"], guard["actor"], guard["target"], guard["amount"]], [&"guard", 1, 1, 10]
	)
	var first: Dictionary = clash.steps[1]
	assert_eq(
		[first["actor"], first["target"], first["amount"], first["clash_absorbed"], first["lost"]],
		[0, 1, 6, 6, 0]
	)
	var riposte: Dictionary = clash.steps[2]
	assert_eq([riposte["actor"], riposte["target"], riposte["lost"], riposte["hp"]], [1, 0, 4, 196])
	var second: Dictionary = clash.steps[3]
	assert_eq([second["clash_absorbed"], second["lost"], second["hp"]], [4, 2, 198])
	# 落空、掉包、佯攻、交锋格挡作废。
	var c: DuelClashSide = _bare([&"a_swap"] as Array[StringName])
	var d: DuelClashSide = _bare([&"cleave", &"dodge"] as Array[StringName])
	var swapped: DuelClashRules.Clash = DuelClashRules.resolve(
		catalog, c, d, &"a_swap", &"cleave", rng
	)
	var kinds: Array[StringName] = []
	for step: Dictionary in swapped.steps:
		kinds.append(step["effect"])
	assert_eq(kinds, [&"swap", &"evade", &"miss"] as Array[StringName], "换上闪躲，掉包的 6 伤害落空")
	var swap_step: Dictionary = swapped.steps[0]
	assert_eq([swap_step["card"], swap_step["replaced"]], [&"dodge", &"cleave"])
	var e: DuelClashSide = _bare([&"feint"] as Array[StringName])
	var f: DuelClashSide = _bare([&"parry"] as Array[StringName])
	var feinted: DuelClashRules.Clash = DuelClashRules.resolve(
		catalog, e, f, &"feint", &"parry", rng
	)
	var order: Array[StringName] = []
	for step: Dictionary in feinted.steps:
		order.append(step["effect"])
	assert_eq(
		order,
		[&"weak", &"vulnerable", &"block", &"clash_block_void"] as Array[StringName],
		"化解没被打，交锋结束时铜盾作废"
	)
