# 需求：DEC-DUEL-CARDS docs/design/duel-cards.md §1–§5、§11、§12   验收：无（RC-206 回归补测）
# 出处：RC-206（单挑改暗牌卡牌，规格 #936，规则 #958、#971，界面 #972，默认切暗牌 #997，起手暗示 #1011、#1026、#1038）。
# RC5 实测只验了奥托对马修，这里补：
# 1. 各牌种（8 张基础牌、18 张主角专属卡、5 张 BOSS 专属卡）都能经扣牌询问打出，类别、气、奥义标记与卡表一致；
# 2. 各牌种按规格卡表结算（期望值按规格手算，无属性加成的双方，不用被测代码算期望）；
# 3. 起手暗示：对手每次扣牌后先发起手动作再问玩家，类别永远与扣下的牌一致（不出做“守”）；
#    14 套单挑素材都有攻、守、技三段待机变体（56 帧、循环、架势帧 25），视图按类别换上、亮牌后换回待机；
# 4. 真实数据整场单挑打到分出胜负：若昂（30 级）对刺客（人物 60）、恩斯特（30 级）对海盗首领。
extends GutTest

## 规格 §2、§11.3、§11.4 卡表：牌 → [类, 气, 是否奥义]。
const SPEC_CARDS: Dictionary = {
	&"thrust": [&"attack", 1, false],
	&"slash": [&"attack", 1, false],
	&"cleave": [&"attack", 2, false],
	&"parry": [&"guard", 1, false],
	&"block": [&"guard", 1, false],
	&"dodge": [&"guard", 1, false],
	&"feint": [&"skill", 1, false],
	&"focus": [&"skill", 1, false],
	&"j_oath": [&"skill", 1, false],
	&"j_cross": [&"attack", 1, false],
	&"j_ult": [&"attack", 2, true],
	&"c_vendetta": [&"skill", 1, false],
	&"c_flurry": [&"attack", 1, false],
	&"c_ult": [&"attack", 2, true],
	&"o_shield": [&"guard", 1, false],
	&"o_bash": [&"attack", 1, false],
	&"o_ult": [&"guard", 2, true],
	&"p_appraise": [&"skill", 1, false],
	&"p_price": [&"attack", 1, false],
	&"p_ult": [&"skill", 2, true],
	&"a_swap": [&"skill", 1, false],
	&"a_dagger": [&"attack", 1, false],
	&"a_ult": [&"skill", 2, true],
	&"e_predict": [&"skill", 1, false],
	&"e_measure": [&"attack", 1, false],
	&"e_ult": [&"skill", 2, true],
	&"x_venom": [&"attack", 1, false],
	&"x_shadow": [&"guard", 1, false],
	&"m_brawl": [&"attack", 1, false],
	&"r_storm": [&"attack", 2, false],
	&"r_plunder": [&"skill", 1, false],
}

## 规格 §12.1：起手动作类别 → 待机变体；§12.4 的 14 套素材（8 个对手原型加六位主角）。
const TELL_VARIANTS: Dictionary = {
	&"attack": &"idle_attack", &"guard": &"idle_guard", &"skill": &"idle_skill"
}
const DUEL_ART_PREFIXES: Array[String] = [
	"original:person:0:duel",
	"original:person:1:duel",
	"original:person:2:duel",
	"original:person:3:duel",
	"original:person:4:duel",
	"original:person:5:duel",
	"hd2d:duel:rival_0",
	"hd2d:duel:rival_1",
	"hd2d:duel:rival_2",
	"hd2d:duel:rival_3",
	"hd2d:duel:rival_4",
	"hd2d:duel:rival_5",
	"hd2d:duel:rival_6",
	"hd2d:duel:pirate",
]
## §12.1 帧段：三段变体都是 56 帧循环，key_frame 为 25。
const TELL_FRAMES: int = 56
const TELL_KEY_FRAME: int = 25

const JOAO: int = 0
const ERNST: int = 3
const ASSASSIN: int = 60
const MATTHEW: int = 75

var catalog: DuelClashCatalog
var rng: GameRng
var _real: GameData


func before_each() -> void:
	catalog = DuelClashCatalog.standard()
	rng = GameRng.create_ext(20661)


# ---------------------------------------------------------------- 辅助


## 无属性加成的一方：剑术 0、武器 0、护具 0，满血、满气。
func _bare(hand: Array[StringName] = []) -> DuelClashSide:
	var side: DuelClashSide = DuelClashSide.new()
	side.hp = 200
	side.energy = 3
	side.hand = hand.duplicate()
	side.last_round = [&"", &"", &""]
	side.this_round = [&"", &"", &""]
	return side


func _resolve(
	a: DuelClashSide, b: DuelClashSide, card_a: StringName, card_b: StringName
) -> DuelClashRules.Clash:
	return DuelClashRules.resolve(catalog, a, b, card_a, card_b, rng)


func _effects(clash: DuelClashRules.Clash) -> Array[StringName]:
	var result: Array[StringName] = []
	for step: Dictionary in clash.steps:
		result.append(step["effect"])
	return result


func _hits(clash: DuelClashRules.Clash, actor: int) -> Array[int]:
	var result: Array[int] = []
	for step: Dictionary in clash.steps:
		if step["effect"] == &"hit" and step["actor"] == actor:
			var amount: int = step["amount"]
			result.append(amount)
	return result


func _events(events: EventBus, type: StringName) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for event: GameEvent in events.history():
		if event.type == type:
			result.append(event.data)
	return result


func _card_specs(policy: ClashDuelPolicy) -> Array[DuelClashSpec]:
	var result: Array[DuelClashSpec] = []
	for spec: DuelClashSpec in policy.specs:
		if spec.asking == DuelClashSpec.ASK_CARD:
			result.append(spec)
	return result


## 合成数据的剧情单挑（同 test_duel_clash_flow 的写法）：对手人物 1，规则为暗牌交锋。
func _synthetic_duel(policy: ClashDuelPolicy, deck_catalog: DuelClashCatalog) -> Array:
	var session: BattleSession = CombatFixture.session([], fail_test, policy)
	var service: CombatService = session.services.combat as CombatService
	service.duel_rules = CombatService.DUEL_CARDS
	service.duel_catalog = deck_catalog
	session.ctx.events.set_history_enabled(true)
	var setup: DuelSetup = DuelSetup.new()
	setup.opponent_id = 1
	var outcome: DuelOutcome = await service.run_duel(session.ctx, setup)
	return [session, outcome]


## 只有给定牌的卡表：双方基础牌组都是 deck，不加牌、没有 BOSS；玩家（人物 0）0 级起带 hero_cards。
func _only(deck: Array[StringName], hero_cards: Array[StringName] = []) -> DuelClashCatalog:
	var result: DuelClashCatalog = DuelClashCatalog.standard()
	result.base_deck = deck
	for key: StringName in result.deck_adds:
		result.deck_adds[key] = []
	result.heroes = {}
	result.bosses = {}
	if not hero_cards.is_empty():
		result.heroes[&"original:person:0"] = {"cards": hero_cards}
		result.params["hero_unlock_levels"] = [0, 0, 0]
	return result


func _real_data() -> GameData:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		pending("真实数据须设置 NEWKOUKAI2_DATA；缺数据不计为通过")
		return null
	if _real == null:
		_real = GameData.load_from(directory)
	assert_not_null(_real, "真实内容包能读入")
	return _real


## 真实数据新开局（主角 hero，战斗等级 level）的流程上下文。
func _real_ctx(data: GameData, hero: int, level: int, interaction: Interaction) -> FlowContext:
	var state: GameState = GameState.new_game(data, 0)
	# 同新游戏选人提交：主角换成 hero（new_game 的第二个参数不是主角）。
	state.player.hero_id = hero
	state.meta.hero = hero
	state.person(hero).battle_level = level
	var ctx: FlowContext = FlowContext.new(
		state, data, interaction, EventBus.new(), Services.for_state(state, data, EventBus.new())
	)
	ctx.events.set_history_enabled(true)
	return ctx


# ---------------------------------------------------------------- 1. 各牌种都能打出


## 每张牌单独放进玩家牌组（另 5 张化解，手牌 6 张即整副牌）：扣牌询问里能出，类别、气、奥义标记照卡表；
## 扣下后亮牌结算，结算明细里有这张牌（瞒天过海偷的是对手的牌，明细记对手那张，单独判）。
func test_every_card_kind_is_offered_and_played_through_flow() -> void:
	var parries: Array[StringName] = [&"parry", &"parry", &"parry", &"parry", &"parry"]
	for id: StringName in SPEC_CARDS:
		assert_false(catalog.card(id).is_empty(), "卡表有 %s" % id)
		var expected: Array = SPEC_CARDS[id]
		var deck_catalog: DuelClashCatalog = _only(parries, [id] as Array[StringName])
		deck_catalog.params["hand_size"] = 6
		deck_catalog.params["max_rounds"] = 1
		var policy: ClashDuelPolicy = ClashDuelPolicy.new(ClashDuelPolicy.PASS, fail_test)
		policy.catalog = deck_catalog
		policy.opening = [id]
		var session: BattleSession = (await _synthetic_duel(policy, deck_catalog))[0]
		var specs: Array[DuelClashSpec] = _card_specs(policy)
		assert_gt(specs.size(), 0, "%s：出现扣牌询问" % id)
		if specs.is_empty():
			continue
		var first: DuelClashSpec = specs[0]
		var at: int = first.hand.find(id)
		assert_gte(at, 0, "%s：起手 6 张里有它" % id)
		if at < 0:
			continue
		assert_true(first.playable[at], "%s：满气能出" % id)
		var kind: StringName = first.kinds[at]
		var cost: int = first.costs[at]
		var ult: bool = first.ults[at]
		var want_kind: StringName = expected[0]
		var want_cost: int = expected[1]
		var want_ult: bool = expected[2]
		assert_eq(kind, want_kind, "%s 的类别" % id)
		assert_eq(cost, want_cost, "%s 的气" % id)
		assert_eq(ult, want_ult, "%s 的奥义标记" % id)
		var clashes: Array[Dictionary] = _events(session.ctx.events, &"combat.duel_clash")
		assert_gt(clashes.size(), 0, "%s：有交锋" % id)
		if clashes.is_empty():
			continue
		var picked: Array = clashes[0]["picked"]
		var first_pick: StringName = picked[0]
		assert_eq(first_pick, id, "%s：第一次交锋扣下的就是它" % id)
		if id == &"a_ult":
			continue
		var steps: Array[Dictionary] = _events(session.ctx.events, &"combat.duel_clash_steps")
		var details: Array = steps[0]["steps"]
		var seen: bool = false
		for step: Dictionary in details:
			if step["actor"] == 0 and step["card"] == id:
				seen = true
		assert_true(seen, "%s：结算明细里有这张牌的效果 %s" % [id, details])


# ---------------------------------------------------------------- 2. 基础牌按卡表结算


## §2 劈刺 12、横斩 6×2、力劈 18 再给破绽 2（命中后才加，从下一次攻击起 ×1.5）。
func test_attack_cards_deal_table_damage() -> void:
	var b: DuelClashSide = _bare()
	_resolve(_bare([&"thrust"] as Array[StringName]), b, &"thrust", &"")
	assert_eq(b.hp, 188, "劈刺 12")
	b = _bare()
	var slashed: DuelClashRules.Clash = _resolve(
		_bare([&"slash"] as Array[StringName]), b, &"slash", &""
	)
	assert_eq(_hits(slashed, 0), [6, 6] as Array[int], "横斩 6 伤害 ×2 段")
	assert_eq(b.hp, 188)
	var a: DuelClashSide = _bare([&"cleave", &"thrust"] as Array[StringName])
	b = _bare()
	var cleaved: DuelClashRules.Clash = _resolve(a, b, &"cleave", &"")
	assert_eq(_hits(cleaved, 0), [18] as Array[int], "力劈本次不吃自己给的破绽")
	assert_eq([b.hp, b.vulnerable, a.energy], [182, 2, 1], "力劈 18、破绽 2、花 2 气")
	_resolve(a, b, &"thrust", &"")
	assert_eq(b.hp, 164, "破绽下一刀 12 × 1.5 = 18")


## §2 化解：本次交锋 10 格挡；一段攻击被完全挡住时反击 4；没完全挡住不反击；交锋结束格挡作废。
func test_parry_blocks_and_ripostes() -> void:
	var a: DuelClashSide = _bare([&"parry"] as Array[StringName])
	var b: DuelClashSide = _bare([&"slash"] as Array[StringName])
	_resolve(a, b, &"parry", &"slash")
	assert_eq([a.hp, b.hp], [198, 196], "第一段 6 全挡反击 4；第二段剩 4 格挡，掉 2")
	assert_eq(a.clash_block, 0, "交锋格挡用不完作废")
	a = _bare([&"parry"] as Array[StringName])
	b = _bare([&"thrust"] as Array[StringName])
	_resolve(a, b, &"parry", &"thrust")
	assert_eq([a.hp, b.hp], [198, 200], "劈刺 12 打穿 10 格挡，不反击")


## §2 力敌：本次交锋 7 格挡，再造成 7 伤害（攻招阶段）。
func test_block_card_guards_and_strikes() -> void:
	var a: DuelClashSide = _bare([&"block"] as Array[StringName])
	var b: DuelClashSide = _bare([&"thrust"] as Array[StringName])
	_resolve(a, b, &"block", &"thrust")
	assert_eq([a.hp, b.hp], [195, 193])
	assert_eq(a.clash_block, 0)


## §2 闪躲：对手的攻击整段落空；对手没出攻击就改抽 1 张。
func test_dodge_evades_or_draws() -> void:
	var a: DuelClashSide = _bare([&"dodge"] as Array[StringName])
	var b: DuelClashSide = _bare([&"cleave"] as Array[StringName])
	var clash: DuelClashRules.Clash = _resolve(a, b, &"dodge", &"cleave")
	assert_eq(a.hp, 200)
	assert_true(_effects(clash).has(&"miss"))
	assert_eq(a.vulnerable, 0, "落空不给破绽")
	a = _bare([&"dodge"] as Array[StringName])
	a.draw = [&"focus"]
	_resolve(a, _bare(), &"dodge", &"")
	assert_eq(a.hand, [&"focus"] as Array[StringName], "对手没攻击，改抽 1 张")


## §2 佯攻：对手虚弱 2（技巧阶段，本次攻招就 ×0.75）；对手出守招再加破绽 1。
func test_feint_weakens_and_exposes_guard() -> void:
	var a: DuelClashSide = _bare([&"feint"] as Array[StringName])
	var b: DuelClashSide = _bare([&"thrust"] as Array[StringName])
	_resolve(a, b, &"feint", &"thrust")
	assert_eq([b.weak, b.vulnerable], [2, 0], "对手出攻招不加破绽")
	assert_eq(a.hp, 191, "虚弱下劈刺 12 × 0.75 = 9")
	b = _bare([&"parry"] as Array[StringName])
	_resolve(_bare([&"feint"] as Array[StringName]), b, &"feint", &"parry")
	assert_eq([b.weak, b.vulnerable], [2, 1])


## §2 蓄势：力量 +2，整局有效（之后每段加 2）。
func test_focus_adds_strength_for_the_game() -> void:
	var a: DuelClashSide = _bare([&"focus", &"thrust"] as Array[StringName])
	var b: DuelClashSide = _bare()
	_resolve(a, b, &"focus", &"")
	assert_eq([a.strength, b.hp], [2, 200])
	DuelClashRules.end_round(catalog, a)
	a.hand = [&"thrust"]
	a.energy = 3
	_resolve(a, b, &"thrust", &"")
	assert_eq(b.hp, 186, "下回合劈刺 12 + 2")


# ---------------------------------------------------------------- 2. 主角专属卡


## 若昂：荣誉之誓 8 伤害、力量 +1（技巧阶段先加，本张即吃 +1，同 §3 佯攻破绽当场生效的顺序）；
## 十字斩 10 伤害再得 6 交锋格挡；祭司王之剑 18 伤害、下一次交锋攻招结算两次、用后移出本局。
func test_joao_cards() -> void:
	var a: DuelClashSide = _bare([&"j_oath"] as Array[StringName])
	var b: DuelClashSide = _bare()
	_resolve(a, b, &"j_oath", &"")
	assert_eq([a.strength, b.hp], [1, 191])
	a = _bare([&"j_cross"] as Array[StringName])
	b = _bare([&"thrust"] as Array[StringName])
	_resolve(a, b, &"j_cross", &"thrust")
	assert_eq([a.hp, b.hp], [194, 190], "劈刺 12 先扣 6 交锋格挡")
	a = _bare([&"j_ult", &"thrust"] as Array[StringName])
	b = _bare()
	_resolve(a, b, &"j_ult", &"")
	assert_eq([b.hp, a.energy], [182, 1])
	assert_eq(a.exhausted, [&"j_ult"] as Array[StringName], "奥义移出本局")
	assert_false(a.discard.has(&"j_ult"))
	var doubled: DuelClashRules.Clash = _resolve(a, b, &"thrust", &"")
	assert_eq(_hits(doubled, 0), [12, 12] as Array[int], "下一次交锋劈刺结算两次")
	assert_eq(b.hp, 158)


## 卡特琳娜：血债 6 伤害、本回合力量 +2（含本张）；连刺 2×3；准将遗剑 3×5（奥义）。
func test_catalina_cards() -> void:
	var a: DuelClashSide = _bare([&"c_vendetta", &"thrust"] as Array[StringName])
	var b: DuelClashSide = _bare()
	_resolve(a, b, &"c_vendetta", &"")
	assert_eq(b.hp, 192, "6 + 2")
	_resolve(a, b, &"thrust", &"")
	assert_eq(b.hp, 178, "本回合劈刺 12 + 2")
	DuelClashRules.end_round(catalog, a)
	DuelClashRules.begin_round(catalog, a, rng)
	assert_eq([a.strength, a.strength_temp], [0, 0], "回合结束力量回落")
	b = _bare()
	var flurry: DuelClashRules.Clash = _resolve(
		_bare([&"c_flurry"] as Array[StringName]), b, &"c_flurry", &""
	)
	assert_eq(_hits(flurry, 0), [2, 2, 2] as Array[int])
	assert_eq(b.hp, 194)
	a = _bare([&"c_ult"] as Array[StringName])
	b = _bare()
	var ult: DuelClashRules.Clash = _resolve(a, b, &"c_ult", &"")
	assert_eq(_hits(ult, 0), [3, 3, 3, 3, 3] as Array[int])
	assert_eq([b.hp, a.energy, a.exhausted.size()], [185, 1, 1])


## 奥托：骑士之盾 10 回合格挡留到下回合、6 伤害；盾击按当前两种格挡合计出伤；
## 王命不退：两种格挡合计翻倍转回合格挡、10 伤害、本回合对手每段攻击反受 6。
func test_otto_cards() -> void:
	var a: DuelClashSide = _bare([&"o_shield"] as Array[StringName])
	var b: DuelClashSide = _bare()
	_resolve(a, b, &"o_shield", &"")
	assert_eq([a.block, a.clash_block, b.hp], [10, 0, 194])
	DuelClashRules.end_round(catalog, a)
	DuelClashRules.begin_round(catalog, a, rng)
	assert_eq(a.block, 10, "骑士之盾的格挡留到下回合")
	a = _bare([&"o_shield"] as Array[StringName])
	b = _bare([&"thrust"] as Array[StringName])
	_resolve(a, b, &"o_shield", &"thrust")
	assert_eq([a.hp, a.block, b.hp], [198, 0, 194], "劈刺 12 先吃掉 10 格挡")
	a = _bare([&"o_bash"] as Array[StringName])
	a.block = 4
	b = _bare()
	_resolve(a, b, &"o_bash", &"")
	assert_eq(b.hp, 196, "盾击 = 当前格挡 4")
	a = _bare([&"o_ult"] as Array[StringName])
	a.block = 5
	a.priority = true
	b = _bare([&"slash"] as Array[StringName])
	var ult: DuelClashRules.Clash = _resolve(a, b, &"o_ult", &"slash")
	# 格挡 5 翻倍成 10；王命不退 10 伤害；横斩两段 6：第一段全挡、第二段掉 2，每段都反受 6。
	assert_eq([a.hp, b.hp], [198, 178])
	assert_eq(_effects(ult).count(&"thorns"), 2)
	assert_eq(a.energy, 1)
	assert_eq(a.exhausted, [&"o_ult"] as Array[StringName])


## 皮耶特：鉴定 12 伤害、本回合先看后出；估价 9、对手出守招 ×2；真伪立辨作废对手这次的牌、12 伤害、先看后出。
func test_pietro_cards() -> void:
	var a: DuelClashSide = _bare([&"p_appraise"] as Array[StringName])
	var b: DuelClashSide = _bare()
	_resolve(a, b, &"p_appraise", &"")
	assert_eq([b.hp, a.reveal], [188, true])
	b = _bare()
	_resolve(_bare([&"p_price"] as Array[StringName]), b, &"p_price", &"")
	assert_eq(b.hp, 191)
	a = _bare([&"p_price"] as Array[StringName])
	b = _bare([&"parry"] as Array[StringName])
	_resolve(a, b, &"p_price", &"parry")
	assert_eq([a.hp, b.hp], [200, 192], "对守招 18，打穿 10 格挡不反击")
	a = _bare([&"p_ult"] as Array[StringName])
	b = _bare([&"thrust"] as Array[StringName])
	var ult: DuelClashRules.Clash = _resolve(a, b, &"p_ult", &"thrust")
	assert_eq(ult.final[1], DuelClashCatalog.PASS, "对手这次的牌作废")
	assert_eq([a.hp, b.hp, b.energy], [200, 188, 2], "对手已付的气不退")
	assert_true(a.reveal)
	assert_eq(a.exhausted, [&"p_ult"] as Array[StringName])


## 阿兰：掉包 6 伤害，对手扣的牌换成他手里随机一张（不退气、换上的不另付气）；暗刃 14 无视格挡；
## 瞒天过海作废对手这次的牌，按自己的数值打出去。
func test_ali_cards() -> void:
	var a: DuelClashSide = _bare([&"a_swap"] as Array[StringName])
	var b: DuelClashSide = _bare([&"thrust", &"parry"] as Array[StringName])
	var swapped: DuelClashRules.Clash = _resolve(a, b, &"a_swap", &"thrust")
	assert_eq(swapped.final[1], &"parry", "手里只剩化解，换上化解")
	assert_eq(b.energy, 2, "换下的劈刺不退气，换上的化解不另付气")
	assert_true(b.discard.has(&"thrust") and b.discard.has(&"parry"))
	assert_eq([a.hp, b.hp], [196, 200], "掉包 6 被换上的化解全挡，反击 4")
	a = _bare([&"a_dagger"] as Array[StringName])
	b = _bare([&"parry"] as Array[StringName])
	_resolve(a, b, &"a_dagger", &"parry")
	assert_eq([a.hp, b.hp], [200, 186], "暗刃无视格挡")
	a = _bare([&"a_ult"] as Array[StringName])
	b = _bare([&"thrust"] as Array[StringName])
	var stolen: DuelClashRules.Clash = _resolve(a, b, &"a_ult", &"thrust")
	assert_eq([stolen.final[1], stolen.stolen[0]], [DuelClashCatalog.PASS, &"thrust"])
	assert_eq([a.hp, b.hp, a.energy], [200, 188, 1], "偷来的劈刺按自己的数值 12")
	assert_eq(a.exhausted, [&"a_ult"] as Array[StringName])


## 恩斯特：推演 6 伤害，猜下一次交锋的类别，猜中则那一招伤害与格挡减半；测算 10、本回合猜中过 ×2；
## 经纬 10 伤害，本回合剩下的交锋对手扣的牌全部作废（本次不作废）。
func test_ernst_cards() -> void:
	var a: DuelClashSide = _bare([&"e_predict", &"e_measure"] as Array[StringName])
	var b: DuelClashSide = _bare([&"thrust"] as Array[StringName])
	a.predict_kind = DuelClashCatalog.ATTACK
	_resolve(a, b, &"e_predict", &"")
	assert_eq(b.hp, 194)
	var judged: DuelClashRules.Clash = _resolve(a, b, &"", &"thrust")
	assert_true(judged.predicted[0], "猜攻、对手出劈刺：猜中")
	assert_eq(a.hp, 194, "劈刺 12 减半为 6")
	_resolve(a, b, &"e_measure", &"")
	assert_eq(b.hp, 174, "猜中过，测算 10 × 2")
	b = _bare()
	_resolve(_bare([&"e_measure"] as Array[StringName]), b, &"e_measure", &"")
	assert_eq(b.hp, 190, "没猜中过只有 10")
	a = _bare([&"e_ult"] as Array[StringName])
	b = _bare([&"thrust", &"thrust"] as Array[StringName])
	var first: DuelClashRules.Clash = _resolve(a, b, &"e_ult", &"thrust")
	assert_eq(first.final[1], &"thrust", "经纬只管本回合剩下的交锋")
	assert_eq([a.hp, b.hp], [188, 190])
	var later: DuelClashRules.Clash = _resolve(a, b, &"", &"thrust")
	assert_eq(later.final[1], DuelClashCatalog.PASS)
	assert_eq(a.hp, 188, "之后对手扣的劈刺作废")
	assert_eq(a.exhausted, [&"e_ult"] as Array[StringName])


# ---------------------------------------------------------------- 2. BOSS 专属卡


## 刺客：淬毒刃 6 伤害、破绽 1、虚弱 1；影步本次对手攻击落空、下一次交锋攻招结算两次。
## 马修：甲板乱斗 4×2。海盗首领：乱刃 5×3（2 气）；劫掠抽 1 张再从对手手牌抢 1 张。
func test_boss_cards() -> void:
	var b: DuelClashSide = _bare()
	_resolve(_bare([&"x_venom"] as Array[StringName]), b, &"x_venom", &"")
	assert_eq([b.hp, b.vulnerable, b.weak], [194, 1, 1])
	var a: DuelClashSide = _bare([&"x_shadow", &"thrust"] as Array[StringName])
	b = _bare([&"thrust"] as Array[StringName])
	_resolve(a, b, &"x_shadow", &"thrust")
	assert_eq(a.hp, 200, "影步：对手攻击落空")
	var doubled: DuelClashRules.Clash = _resolve(a, b, &"thrust", &"")
	assert_eq(_hits(doubled, 0), [12, 12] as Array[int])
	assert_eq(b.hp, 176)
	b = _bare()
	var brawl: DuelClashRules.Clash = _resolve(
		_bare([&"m_brawl"] as Array[StringName]), b, &"m_brawl", &""
	)
	assert_eq(_hits(brawl, 0), [4, 4] as Array[int])
	assert_eq(b.hp, 192)
	a = _bare([&"r_storm"] as Array[StringName])
	b = _bare()
	var storm: DuelClashRules.Clash = _resolve(a, b, &"r_storm", &"")
	assert_eq(_hits(storm, 0), [5, 5, 5] as Array[int])
	assert_eq([b.hp, a.energy], [185, 1])
	a = _bare([&"r_plunder"] as Array[StringName])
	a.draw = [&"focus"]
	b = _bare([&"parry"] as Array[StringName])
	_resolve(a, b, &"r_plunder", &"")
	# StringName 排序不按字母，改按内容比：抽到的“集中”和抢来的“招架”都在手里。
	assert_eq(a.hand.size(), 2, "抽 1 张再抢对手 1 张")
	assert_true(a.hand.has(&"focus") and a.hand.has(&"parry"), "抽 1 张再抢对手 1 张：%s" % [a.hand])
	assert_eq(b.hand.size(), 0)


# ---------------------------------------------------------------- 3. 起手暗示


## §12.1：起手动作永远与扣下的牌同类（不出做“守”），不消耗随机数；对手扣牌后先发起手动作，
## 再问玩家扣牌（询问带同一个类别），之后才亮牌结算。对手牌组含攻、守、技三类。
func test_opening_hint_precedes_ask_and_matches_card() -> void:
	assert_eq(catalog.tell_of(DuelClashCatalog.PASS), DuelClashCatalog.GUARD, "不出牌做“守”")
	for id: StringName in SPEC_CARDS:
		var expected: Array = SPEC_CARDS[id]
		var want_tell: StringName = expected[0]
		assert_eq(catalog.tell_of(id), want_tell, "%s 的起手动作" % id)
	var deck: Array[StringName] = [
		&"thrust", &"slash", &"cleave", &"parry", &"block", &"dodge", &"feint", &"focus"
	]
	var deck_catalog: DuelClashCatalog = _only(deck)
	deck_catalog.params["max_rounds"] = 8
	var policy: ClashDuelPolicy = ClashDuelPolicy.new(ClashDuelPolicy.FIRST, fail_test)
	policy.catalog = deck_catalog
	var session: BattleSession = (await _synthetic_duel(policy, deck_catalog))[0]
	var order: Array[GameEvent] = []
	for event: GameEvent in session.ctx.events.history():
		if event.type in [&"combat.duel_tell", &"combat.duel_clash"]:
			order.append(event)
	var specs: Array[DuelClashSpec] = _card_specs(policy)
	var kinds: Dictionary = {}
	var clash_count: int = 0
	var pending_tell: Dictionary = {}
	for event: GameEvent in order:
		if event.type == &"combat.duel_tell":
			assert_true(pending_tell.is_empty(), "每次交锋只做一次起手动作")
			pending_tell = event.data
			continue
		assert_false(pending_tell.is_empty(), "亮牌前先做起手动作")
		if pending_tell.is_empty():
			continue
		assert_eq(
			[pending_tell["round"], pending_tell["clash"]],
			[event.data["round"], event.data["clash"]]
		)
		var picked: Array = event.data["picked"]
		var opponent_card: StringName = picked[1]
		var expected: StringName = DuelClashCatalog.GUARD
		if opponent_card != DuelClashCatalog.PASS:
			var row: Array = SPEC_CARDS[opponent_card]
			expected = row[0]
		var kind: StringName = pending_tell["kind"]
		assert_eq(kind, expected, "对手扣 %s，起手动作 %s" % [opponent_card, kind])
		if clash_count < specs.size():
			assert_eq(specs[clash_count].tell, kind, "玩家扣牌时看到的就是这次的起手动作")
		kinds[kind] = true
		clash_count += 1
		pending_tell = {}
	assert_eq(clash_count, specs.size(), "每次交锋问一次玩家")
	assert_gt(clash_count, 3)
	assert_eq(kinds.size(), 3, "一场里攻、守、技三种起手动作都出现过：%s" % [kinds.keys()])


## §12.1、§12.4：14 套单挑素材都有攻、守、技三段待机变体，56 帧循环、架势帧 25；
## 视图收到起手动作按类别换上对应变体（演出速度 0 时停在架势帧），亮牌后换回普通待机。
func test_opening_hint_variants_for_all_duel_art() -> void:
	var resolver: ArtResolver = ArtResolver.new()
	var variants: Array[StringName] = []
	for kind: StringName in TELL_VARIANTS:
		variants.append(TELL_VARIANTS[kind])
	for prefix: String in DUEL_ART_PREFIXES:
		for variant: StringName in variants:
			var sequence: Dictionary = resolver.resolve_palette_frames(
				StringName(prefix + ":" + variant)
			)
			assert_false(sequence.is_empty(), "%s 有 %s" % [prefix, variant])
			if sequence.is_empty():
				continue
			var offsets: Array = sequence["offsets"]
			assert_eq(offsets.size(), TELL_FRAMES, "%s:%s 帧数" % [prefix, variant])
			var looped: bool = sequence.get("loop", false)
			var key_frame: int = sequence.get("key_frame", -1)
			assert_true(looped, "%s:%s 循环" % [prefix, variant])
			assert_eq(key_frame, TELL_KEY_FRAME, "%s:%s 架势帧" % [prefix, variant])
		var sprite: Hd2dIndexedSprite = Hd2dIndexedSprite.new()
		add_child_autofree(sprite)
		sprite.set_process(false)
		var idle: Array[StringName] = [&"idle"]
		if not sprite.load_sequences(resolver, prefix, idle, variants):
			fail_test("%s 读不进待机" % prefix)
			continue
		sprite.speed = 0.0
		var view: Hd2dDuelView = Hd2dDuelView.new()
		view.sprites[1] = sprite
		sprite.play(&"idle")
		for kind: StringName in TELL_VARIANTS:
			view.show_tell(kind)
			var want_state: StringName = TELL_VARIANTS[kind]
			assert_eq(sprite.state, want_state, "%s：%s 换上对应变体" % [prefix, kind])
			assert_eq(sprite.shown_frame(), TELL_KEY_FRAME, "%s：%s 停在架势帧" % [prefix, kind])
		view.show_tell(catalog.tell_of(DuelClashCatalog.PASS))
		assert_eq(sprite.state, &"idle_guard", "%s：对手不出牌也做守" % prefix)
		view.show_tell(&"")
		assert_eq(sprite.state, &"idle", "%s：亮牌后换回普通待机" % prefix)
		view.free()


# ---------------------------------------------------------------- 4. 真实数据整场单挑


## 整场单挑的通用核对：打到一方清零（不是打满 20 回合）；先手每回合轮流、开局剑术高者先拿；
## 每次交锋起手动作与对手扣的牌一致；血量按每次交锋的掉血连续；余额取端点。返回双方各自打出过的牌。
func _check_decided_duel(
	ctx: FlowContext, outcome: DuelOutcome, policy: ClashDuelPolicy, player_first: bool
) -> Array[Dictionary]:
	var rounds: Array[Dictionary] = _events(ctx.events, &"combat.duel_clash_round")
	var clashes: Array[Dictionary] = _events(ctx.events, &"combat.duel_clash")
	var tells: Array[Dictionary] = _events(ctx.events, &"combat.duel_tell")
	assert_gt(clashes.size(), 0)
	if clashes.is_empty():
		return [{}, {}]
	for index: int in rounds.size():
		var priority: bool = rounds[index]["player_priority"]
		assert_eq(priority, player_first == (index % 2 == 0), "第 %d 回合先手" % (index + 1))
	assert_eq(tells.size(), clashes.size(), "每次交锋一次起手动作")
	var played: Array[Dictionary] = [{}, {}]
	var hp: Array[int] = [200, 200]
	var round_at: int = 0
	for index: int in clashes.size():
		var clash: Dictionary = clashes[index]
		var round_number: int = clash["round"]
		if round_number != round_at:
			round_at = round_number
			var start: Dictionary = rounds[round_number - 1]
			var start_player: int = start["player_hp"]
			var start_opponent: int = start["opponent_hp"]
			hp = [start_player, start_opponent]
		var clash_number: int = clash["clash"]
		var lost: Array = clash["lost"]
		var player_lost: int = lost[0]
		var opponent_lost: int = lost[1]
		assert_eq(
			[clash["player_hp"], clash["opponent_hp"]],
			[hp[0] - player_lost, hp[1] - opponent_lost],
			"第 %d 回合第 %d 次交锋血量连续" % [round_number, clash_number + 1]
		)
		var now_player: int = clash["player_hp"]
		var now_opponent: int = clash["opponent_hp"]
		hp = [now_player, now_opponent]
		var picked: Array = clash["picked"]
		var opponent_card: StringName = picked[1]
		var tell_kind: StringName = tells[index]["kind"]
		assert_eq(tell_kind, catalog.tell_of(opponent_card), "起手动作与对手扣的牌一致")
		for side: int in 2:
			var card: StringName = picked[side]
			if card != DuelClashCatalog.PASS:
				played[side][card] = true
	var last: Dictionary = clashes[clashes.size() - 1]
	var player_hp: int = last["player_hp"]
	var opponent_hp: int = last["opponent_hp"]
	assert_true(
		(player_hp <= 0) != (opponent_hp <= 0), "一方清零分出胜负：%d / %d" % [player_hp, opponent_hp]
	)
	assert_lt(outcome.exchanges, 20, "不是打满 20 回合")
	assert_eq(outcome.balance, 200 if opponent_hp <= 0 else 0, "余额取端点")
	assert_eq(outcome.midpoint_success, opponent_hp <= 0)
	assert_eq(outcome.flow_result.kind, FlowResult.Kind.OK)
	var ended: Array[Dictionary] = _events(ctx.events, &"combat.duel_ended")
	assert_eq(ended.size(), 1)
	assert_eq(_card_specs(policy).size(), clashes.size(), "每次交锋问一次玩家")
	gut.p(
		(
			"单挑 %d 回合 %d 次交锋，玩家出过 %s，对手出过 %s"
			% [outcome.exchanges, clashes.size(), played[0].keys(), played[1].keys()]
		)
	)
	return played


## 若昂（30 级，三张专属卡全解锁）对刺客（人物 60，§11.4 淬毒刃、影步、索命）：剧情单挑打到分出胜负。
func test_real_joao_vs_assassin_is_decided() -> void:
	var data: GameData = _real_data()
	if data == null:
		return
	var probe: FlowContext = _real_ctx(data, JOAO, 30, ScriptedInteraction.new([], fail_test))
	var hero: Person = probe.state.person(JOAO)
	var assassin: Person = probe.state.person(ASSASSIN)
	assert_not_null(assassin, "真实数据有人物 60")
	if assassin == null:
		return
	var table: DuelClashFlow.Table = DuelClashFlow.open(
		BattleSession.new(probe, null),
		DuelSetup.new(),
		DuelEquipment.build(probe.state, data, hero, true),
		DuelEquipment.build(probe.state, data, assassin, false)
	)
	for id: StringName in [&"j_oath", &"j_cross", &"j_ult"]:
		assert_true(table.player.deck.has(id), "30 级若昂牌组有 %s" % id)
	for id: StringName in [&"x_venom", &"x_shadow"]:
		assert_true(table.opponent.deck.has(id), "刺客牌组有 %s" % id)
	assert_eq(table.opponent.int_fx("execute_below"), 30, "刺客被动：索命")
	assert_eq(table.opponent.personality, DuelClashCatalog.AGGRESSIVE)
	var policy: ClashDuelPolicy = ClashDuelPolicy.new(ClashDuelPolicy.FIRST, fail_test)
	policy.opening = [&"j_ult", &"j_cross", &"j_oath"]
	var ctx: FlowContext = _real_ctx(data, JOAO, 30, policy)
	var service: CombatService = ctx.services.combat as CombatService
	# 退役路径专测，随退役删（RC-475：默认已改为甲板读招，这里显式设暗牌交锋）。
	service.duel_rules = CombatService.DUEL_CARDS
	assert_eq(service.duel_rules, CombatService.DUEL_CARDS, "本用例跑在暗牌交锋上")
	var setup: DuelSetup = DuelSetup.new()
	setup.opponent_id = ASSASSIN
	var outcome: DuelOutcome = await service.run_duel(ctx, setup)
	# 规格 §1：开局剑术高的一方拿第 1 回合先手（相同时玩家先）；剑术取单挑实际用的值（含装备）。
	var player_first: bool = table.player.swordplay >= table.opponent.swordplay
	var played: Array[Dictionary] = _check_decided_duel(ctx, outcome, policy, player_first)
	assert_true(played[0].has(&"j_ult") or played[0].has(&"j_cross") or played[0].has(&"j_oath"))


## 恩斯特（30 级，推演有据）对海盗首领（§11.4 魔刀、乱刃、劫掠、亡命）：打到分出胜负，推演会问四选一。
func test_real_ernst_vs_pirate_lord_is_decided() -> void:
	var data: GameData = _real_data()
	if data == null:
		return
	var policy: ClashDuelPolicy = ClashDuelPolicy.new(ClashDuelPolicy.FIRST, fail_test)
	policy.opening = [&"e_ult", &"e_predict", &"e_measure"]
	var ctx: FlowContext = _real_ctx(data, ERNST, 30, policy)
	var rival: int = -1
	for person: Person in ctx.state.persons:
		if person.id > 5 and person.id not in [ASSASSIN, MATTHEW]:
			rival = person.id
			break
	assert_gte(rival, 0)
	var probe: FlowContext = _real_ctx(data, ERNST, 30, ScriptedInteraction.new([], fail_test))
	var pirate_setup: DuelSetup = DuelSetup.new()
	pirate_setup.pirate_leader = true
	var table: DuelClashFlow.Table = DuelClashFlow.open(
		BattleSession.new(probe, null),
		pirate_setup,
		DuelEquipment.build(probe.state, data, probe.state.person(ERNST), true),
		DuelEquipment.build(probe.state, data, probe.state.person(rival), false)
	)
	assert_true(table.player.bool_fx("predict_refund"), "恩斯特被动：推演有据")
	for id: StringName in [&"r_storm", &"r_plunder"]:
		assert_true(table.opponent.deck.has(id), "海盗首领牌组有 %s" % id)
	assert_eq(table.opponent.int_fx("on_hit_vulnerable"), 1, "海盗首领配魔刀")
	assert_eq(table.opponent.int_fx("desperate_strength"), 2, "海盗首领被动：亡命")
	var service: CombatService = ctx.services.combat as CombatService
	# 退役路径专测，随退役删（RC-475：默认已改为甲板读招，这里显式设暗牌交锋）。
	service.duel_rules = CombatService.DUEL_CARDS
	var setup: DuelSetup = DuelSetup.new()
	setup.opponent_id = rival
	setup.pirate_leader = true
	var outcome: DuelOutcome = await service.run_duel(ctx, setup)
	# 规格 §1：剑术取单挑实际用的值（含装备与海盗首领加成），不是人物表原值。
	var player_first: bool = table.player.swordplay >= table.opponent.swordplay
	var played: Array[Dictionary] = _check_decided_duel(ctx, outcome, policy, player_first)
	var asked: int = 0
	for spec: DuelClashSpec in policy.specs:
		if spec.asking == DuelClashSpec.ASK_PREDICT:
			asked += 1
	if played[0].has(&"e_predict"):
		assert_gt(asked, 0, "打出推演时问了四选一")
	else:
		gut.p("这一局没打出推演，推演结算由 test_ernst_cards 覆盖")
