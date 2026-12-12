# DEC-DUEL-CARDS 重做稿（docs/design/duel-cards.md，用户 2026-11-02 定 Q1–Q24）：暗牌交锋的卡表与内容表。
# 结构与将来的内容表一致：卡表 duel_card、加牌 duel_deck_adds、名器 duel_gear、主角 duel_hero_cards、
# BOSS duel_boss、性格 duel_personality；默认值取规格附表，测试与内容包可注入。代码不写死数量与 ID（R9）。
# 倍率一律千分比（‰），按“先乘后除、截断”运算。
class_name DuelClashCatalog
extends RefCounted

const ATTACK: StringName = &"attack"
const GUARD: StringName = &"guard"
const SKILL: StringName = &"skill"
## 不出牌。起手动作与“推演”都把它当一类（起手动作按守，推演单列）。
const PASS: StringName = &""

const AGGRESSIVE: StringName = &"aggressive"
const DEFENSIVE: StringName = &"defensive"
const BALANCED: StringName = &"balanced"
## 海盗首领不是具体人物，由海战判定（DuelSetup.pirate_leader）。
const PIRATE_LORD: StringName = &"pirate_lord"

## §2、§11.3、§11.4 卡表（杀戮尖塔数值 ×2）。字段：
## kind 类、cost 气、damage 每段伤害、hits 段数、move 攻招号（0 劈刺、1 横斩、2 力劈，对应武器系 1–3；-1 不吃同系）、
## block 格挡、riposte 化解反击、evade 闪躲、vulnerable 命中后破绽、weak_hit 命中后虚弱、
## weak / vulnerable_if_guard / strength 技巧效果、strength_round 本回合力量、draw 抽牌、
## block_keep 回合格挡留到下回合、block_double 格挡翻倍、thorns_round 本回合反受、from_block 按格挡出伤、
## reveal_round 先看后出、negate_now / negate_round 作废、swap 掉包、steal 偷牌、steal_hand 抢手牌、
## predict 推演、double_if_predicted 猜中翻倍、double_vs_guard 对守招翻倍、double_next 下一次交锋攻招两次、
## pierce_card 无视格挡、ult 奥义（每局一次，用后移出本局）。
const DEFAULT_CARDS: Dictionary = {
	&"thrust": {"kind": ATTACK, "cost": 1, "damage": 12, "hits": 1, "move": 0},
	&"slash": {"kind": ATTACK, "cost": 1, "damage": 6, "hits": 2, "move": 1},
	&"cleave": {"kind": ATTACK, "cost": 2, "damage": 18, "hits": 1, "move": 2, "vulnerable": 2},
	&"parry": {"kind": GUARD, "cost": 1, "block": 10, "riposte": 4},
	&"block": {"kind": GUARD, "cost": 1, "block": 7, "damage": 7, "hits": 1, "move": -1},
	&"dodge": {"kind": GUARD, "cost": 1, "evade": true},
	&"feint": {"kind": SKILL, "cost": 1, "weak": 2, "vulnerable_if_guard": 1},
	&"focus": {"kind": SKILL, "cost": 1, "strength": 2},
	# 主角专属卡（§11.3）。
	&"j_oath": {"kind": SKILL, "cost": 1, "damage": 8, "hits": 1, "move": -1, "strength": 1},
	&"j_cross": {"kind": ATTACK, "cost": 1, "damage": 10, "hits": 1, "move": -1, "block": 6},
	&"j_ult":
	{
		"kind": ATTACK,
		"cost": 2,
		"damage": 18,
		"hits": 1,
		"move": -1,
		"double_next": true,
		"ult": true
	},
	&"c_vendetta":
	{"kind": SKILL, "cost": 1, "damage": 6, "hits": 1, "move": 0, "strength_round": 2},
	&"c_flurry": {"kind": ATTACK, "cost": 1, "damage": 2, "hits": 3, "move": 0},
	&"c_ult": {"kind": ATTACK, "cost": 2, "damage": 3, "hits": 5, "move": 0, "ult": true},
	&"o_shield":
	{"kind": GUARD, "cost": 1, "block": 10, "block_keep": true, "damage": 6, "hits": 1, "move": -1},
	&"o_bash": {"kind": ATTACK, "cost": 1, "hits": 1, "move": -1, "from_block": true},
	&"o_ult":
	{
		"kind": GUARD,
		"cost": 2,
		"block_double": true,
		"thorns_round": 6,
		"damage": 10,
		"hits": 1,
		"move": -1,
		"ult": true
	},
	&"p_appraise":
	{"kind": SKILL, "cost": 1, "damage": 12, "hits": 1, "move": -1, "reveal_round": true},
	&"p_price":
	{"kind": ATTACK, "cost": 1, "damage": 9, "hits": 1, "move": 0, "double_vs_guard": true},
	&"p_ult":
	{
		"kind": SKILL,
		"cost": 2,
		"damage": 12,
		"hits": 1,
		"move": -1,
		"reveal_round": true,
		"negate_now": true,
		"ult": true
	},
	# 掉包：用户定 Q24 A，伤害 6、不退气。
	&"a_swap": {"kind": SKILL, "cost": 1, "damage": 6, "hits": 1, "move": -1, "swap": true},
	&"a_dagger":
	{"kind": ATTACK, "cost": 1, "damage": 14, "hits": 1, "move": -1, "pierce_card": true},
	&"a_ult": {"kind": SKILL, "cost": 2, "steal": true, "ult": true},
	&"e_predict": {"kind": SKILL, "cost": 1, "damage": 6, "hits": 1, "move": -1, "predict": true},
	&"e_measure":
	{"kind": ATTACK, "cost": 1, "damage": 10, "hits": 1, "move": -1, "double_if_predicted": true},
	&"e_ult":
	{
		"kind": SKILL,
		"cost": 2,
		"damage": 10,
		"hits": 1,
		"move": -1,
		"negate_round": true,
		"ult": true
	},
	# BOSS 专属卡（§11.4）。
	&"x_venom":
	{"kind": ATTACK, "cost": 1, "damage": 6, "hits": 1, "move": 1, "vulnerable": 1, "weak_hit": 1},
	&"x_shadow": {"kind": GUARD, "cost": 1, "evade": true, "double_next": true},
	&"m_brawl": {"kind": ATTACK, "cost": 1, "damage": 4, "hits": 2, "move": -1},
	&"r_storm": {"kind": ATTACK, "cost": 2, "damage": 5, "hits": 3, "move": 1},
	&"r_plunder": {"kind": SKILL, "cost": 1, "steal_hand": true, "draw": 1},
}

## §1、§4 数值参数。
const DEFAULT_PARAMS: Dictionary = {
	"max_hp": 200,
	"max_rounds": 20,
	"clashes": 3,
	"energy": 3,
	"hand_size": 5,
	# 力量 = 剑术 ÷ strength_div，取 0 到 strength_max；武器值 ÷ weapon_div 加在每段；护具值 ÷ armor_div 为回合格挡。
	"strength_div": 50,
	"strength_max": 2,
	"weapon_div": 10,
	"armor_div": 10,
	"family_bonus": 3,
	# 战斗等级每 deck_add_every 级加一张牌（Q18 B）；主角专属卡按 hero_unlock_levels 解锁。
	"deck_add_every": 15,
	"hero_unlock_levels": [10, 20, 30],
	"weak_permille": 750,
	"vulnerable_permille": 1500,
}

## §4 初始牌组。
const DEFAULT_BASE_DECK: Array[StringName] = [
	&"thrust",
	&"thrust",
	&"thrust",
	&"thrust",
	&"parry",
	&"parry",
	&"parry",
	&"parry",
	&"cleave",
	&"dodge",
]

## §4 加牌顺序（duel_deck_adds），按性格。
const DEFAULT_DECK_ADDS: Dictionary = {
	AGGRESSIVE: [&"slash", &"focus", &"feint", &"block"],
	DEFENSIVE: [&"block", &"feint", &"focus", &"slash"],
	BALANCED: [&"slash", &"block", &"focus", &"feint"],
}

## §5 名器（duel_gear，键为原版物品键）。slot、family、value 让原版不是武器的物品（破坏神宝剑）也能装备。
## 效果字段：round_block 回合格挡（取代护具折算）、block_persist 回合格挡不清零、hit_cap 每段掉血上限、
## attack_flat 每段加值、lifesteal 打中回血、energy_bonus / draw_bonus 多气多抽、pierce 无视格挡、
## attack_permille 攻击倍率、self_damage 回合开始自伤、on_hit_vulnerable 打中给破绽、
## card_damage_permille / card_cost / card_hits 按卡改伤害、费用、段数、deck_extra 牌组多加的牌。
const DEFAULT_GEAR: Dictionary = {
	&"original:item:75": {"slot": &"armor", "round_block": 20, "hit_cap": 5},
	&"original:item:78": {"slot": &"armor", "round_block": 12, "block_persist": true},
	&"original:item:76":
	{"slot": &"weapon", "family": 1, "value": 40, "attack_flat": 6, "lifesteal": 2},
	&"original:item:74":
	{"slot": &"weapon", "family": 0, "value": 40, "energy_bonus": 1, "draw_bonus": 1},
	&"original:item:96": {"slot": &"weapon", "family": 0, "value": 40, "pierce": true},
	&"original:item:73":
	{"slot": &"weapon", "family": 2, "value": 40, "attack_permille": 1500, "self_damage": 3},
	&"original:item:77": {"slot": &"weapon", "family": 2, "value": 30, "on_hit_vulnerable": 1},
	&"original:item:11":
	{
		"slot": &"weapon",
		"family": 3,
		"value": 30,
		"card_damage_permille": {&"cleave": 2000},
		"card_cost": {&"cleave": 1},
	},
	&"original:item:26":
	{
		"slot": &"weapon",
		"family": 3,
		"value": 25,
		"card_hits": {&"slash": 3},
		"deck_extra": [&"slash"],
	},
}

## §11.3 主角专属卡（duel_hero_cards，键为人物键）：cards 按 hero_unlock_levels 解锁；passive 并进效果；
## closeup 是打出奥义时的特写立绘键（美术 duel_ult.<closeup>，只给表现层用）。
const DEFAULT_HEROES: Dictionary = {
	&"original:person:0": {"cards": [&"j_oath", &"j_cross", &"j_ult"], "closeup": &"joao"},
	&"original:person:1": {"cards": [&"c_vendetta", &"c_flurry", &"c_ult"], "closeup": &"catalina"},
	&"original:person:2": {"cards": [&"o_shield", &"o_bash", &"o_ult"], "closeup": &"otto"},
	&"original:person:3":
	{
		"cards": [&"e_predict", &"e_measure", &"e_ult"],
		"passive": {"predict_refund": true},
		"closeup": &"ernst"
	},
	&"original:person:4": {"cards": [&"p_appraise", &"p_price", &"p_ult"], "closeup": &"pietro"},
	&"original:person:5": {"cards": [&"a_swap", &"a_dagger", &"a_ult"], "closeup": &"ali"},
}

## §11.4 特殊 BOSS（duel_boss，键为人物键或 PIRATE_LORD）：cards 加进牌组、gear 换上名器、passive 并进效果。
## 被动：execute_below / execute_permille 对手剩血低于 % 时攻击倍率；lucky 每回合第一次受伤减免；
## desperate_strength 剩血低于一半时力量加成（一次）。
const DEFAULT_BOSSES: Dictionary = {
	&"original:person:60":
	{
		"cards": [&"x_venom", &"x_shadow"],
		"personality": AGGRESSIVE,
		"passive": {"execute_below": 30, "execute_permille": 1250},
	},
	&"original:person:75": {"cards": [&"m_brawl"], "passive": {"lucky": 3}},
	PIRATE_LORD:
	{
		"cards": [&"r_storm", &"r_plunder"],
		"gear": [&"original:item:77"],
		"personality": AGGRESSIVE,
		"passive": {"desperate_strength": 2},
	},
}

## §6.1 性格（duel_personality，键为人物键）；未列出的按均衡。
const DEFAULT_PERSONALITY: Dictionary = {}

## §6.1 对手 AI 打分参数。分数以 1/100 分计；概率以 % 计。
const DEFAULT_AI: Dictionary = {
	"best_percent": 60,
	# 估计对方一刀用的卡。
	"probe_card": &"thrust",
	"attack_guess_percent": 60,
	"blocked_share_percent": 30,
	"guess_dodge_permille": 15,
	"lethal_bonus": 10000,
	"vulnerable_each": 300,
	"low_hp_percent": 40,
	"low_hp_defend_permille": 1600,
	"personality_permille": 1200,
	"repeat_permille": 700,
	"pass_value": 50,
	"evade_idle": 300,
	"feint_base": 500,
	"feint_per_strength": 400,
	"feint_strength_cap": 4,
	"strength_early": 6,
	"strength_each": 200,
	"draw_each": 400,
	"strength_round_each": 150,
	"reveal_each": 500,
	"negate_now_bonus": 200,
	"swap_permille": 600,
	"steal_permille": 1500,
	"steal_bonus": 400,
	"predict_permille": 600,
	"predict_bonus": 400,
	"negate_round_permille": 720,
	"block_keep_bonus": 500,
	"block_double_bonus": 400,
	"double_next_bonus": 1200,
	"steal_hand_bonus": 400,
	"extra_cost_penalty": 800,
}

var cards: Dictionary = DEFAULT_CARDS.duplicate(true)
var params: Dictionary = DEFAULT_PARAMS.duplicate(true)
var base_deck: Array[StringName] = DEFAULT_BASE_DECK.duplicate()
var deck_adds: Dictionary = DEFAULT_DECK_ADDS.duplicate(true)
var gear: Dictionary = DEFAULT_GEAR.duplicate(true)
var heroes: Dictionary = DEFAULT_HEROES.duplicate(true)
var bosses: Dictionary = DEFAULT_BOSSES.duplicate(true)
var personality: Dictionary = DEFAULT_PERSONALITY.duplicate(true)
var ai: Dictionary = DEFAULT_AI.duplicate(true)


static func standard() -> DuelClashCatalog:
	return DuelClashCatalog.new()


func card(id: StringName) -> Dictionary:
	return cards.get(id, {})


func int_param(key: String) -> int:
	var value: int = params[key]
	return value


func ai_param(key: String) -> int:
	var value: int = ai[key]
	return value


## 奥义卡（每局一次）。
func is_ult(id: StringName) -> bool:
	return card(id).get("ult", false) == true


## 奥义卡的特写立绘键：持有这张牌的主角的 closeup；不是奥义或没登记特写返回空。
func closeup_of(id: StringName) -> StringName:
	if not is_ult(id):
		return &""
	for key: Variant in heroes:
		var hero: Dictionary = heroes[key]
		var owned: Array = hero.get("cards", [])
		if owned.has(id):
			var closeup: StringName = hero.get("closeup", &"")
			return closeup
	return &""


## 牌的类别；不出牌返回 PASS。
func kind_of(id: StringName) -> StringName:
	if id == PASS:
		return PASS
	var kind: StringName = card(id).get("kind", PASS)
	return kind


## 起手动作的类别（§12.1）：永远与扣下的牌一致；不出牌也做“守”。
func tell_of(id: StringName) -> StringName:
	return GUARD if id == PASS else kind_of(id)


func personality_of(person_key: StringName) -> StringName:
	var boss: Dictionary = bosses.get(person_key, {})
	var value: StringName = personality.get(person_key, boss.get("personality", BALANCED))
	return value
