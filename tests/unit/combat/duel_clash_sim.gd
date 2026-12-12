# DEC-DUEL-CARDS 重做稿（用户 2026-11-02，杀戮尖塔式卡牌＋暗牌读心）的规则原型，只给 §8 表驱动模拟用。
# 规格确认后再按 core/ 分层正式实现；这里把规则、名器、对手 AI 写在一处，数值取规格附表。
# 规则全部整数；AI 打分用浮点，只影响出哪张牌。
class_name DuelClashSim
extends RefCounted

const ATTACK: StringName = &"attack"
const GUARD: StringName = &"guard"
const SKILL: StringName = &"skill"
const PASS: StringName = &""

## 卡表（杀戮尖塔数值 ×2）。move：攻招号，0 劈刺、1 横斩、2 力劈，与武器系 1、2、3 对应。
const CARDS: Dictionary = {
	&"thrust": {"kind": ATTACK, "cost": 1, "damage": 12, "hits": 1, "move": 0},
	&"slash": {"kind": ATTACK, "cost": 1, "damage": 6, "hits": 2, "move": 1},
	&"cleave": {"kind": ATTACK, "cost": 2, "damage": 18, "hits": 1, "move": 2, "vulnerable": 2},
	&"parry": {"kind": GUARD, "cost": 1, "block": 10, "riposte": 4},
	&"block": {"kind": GUARD, "cost": 1, "block": 7, "damage": 7, "hits": 1, "move": -1},
	&"dodge": {"kind": GUARD, "cost": 1, "evade": true},
	&"feint": {"kind": SKILL, "cost": 1, "weak": 2, "vulnerable_if_guard": 1},
	&"focus": {"kind": SKILL, "cost": 1, "strength": 2},
	# 专属绝招卡（宿敌、海盗首领各一张，同样暗出）。
	&"twin_cleave":
	{"kind": ATTACK, "cost": 2, "damage": 14, "hits": 2, "move": 2, "vulnerable": 1},
	&"blade_storm": {"kind": ATTACK, "cost": 2, "damage": 5, "hits": 3, "move": 1},
	# 主角专属卡（§12，战斗等级 10 / 20 / 30 解锁；奥义每局限 1 次，用后移出本局）。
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
	# 掉包：用户定 Q24 A，伤害 6。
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
	# BOSS 专属卡（§12.3）。
	&"x_venom":
	{"kind": ATTACK, "cost": 1, "damage": 6, "hits": 1, "move": 1, "vulnerable": 1, "weak_hit": 1},
	&"x_shadow": {"kind": GUARD, "cost": 1, "evade": true, "double_next": true},
	&"m_brawl": {"kind": ATTACK, "cost": 1, "damage": 4, "hits": 2, "move": -1},
	&"r_plunder": {"kind": SKILL, "cost": 1, "steal_hand": true, "draw": 1},
}

## 主角：[10 级, 20 级, 30 级] 解锁的专属卡（内容表 duel_hero_cards，键为人物键）。
const HEROES: Dictionary = {
	&"joao": [&"j_oath", &"j_cross", &"j_ult"],
	&"catalina": [&"c_vendetta", &"c_flurry", &"c_ult"],
	&"otto": [&"o_shield", &"o_bash", &"o_ult"],
	&"pietro": [&"p_appraise", &"p_price", &"p_ult"],
	&"alan": [&"a_swap", &"a_dagger", &"a_ult"],
	&"ernst": [&"e_predict", &"e_measure", &"e_ult"],
}
## 主角被动（内容表 duel_hero_cards，用户定 Q22 B）：恩斯特“推演有据”，推演猜中时回 1 气、抽 1 张。
const HERO_PASSIVES: Dictionary = {
	&"ernst": {"predict_refund": true},
}
## BOSS 被动（内容表 duel_boss，与名器同样并进 fx）。
const PASSIVES: Dictionary = {
	&"assassin": {"execute_below": 30, "execute_permille": 1250},
	&"matthew": {"lucky": 3},
	&"pirate_lord": {"desperate_strength": 2},
}

## 名器（内容表 duel_gear，键为原版物品键）；未列出的武器、护具按普通装备折算。
## 破坏神宝剑（original:item:96，类别 13）原版不是武器，靠这张表登记才能在单挑里装备。
const GEAR: Dictionary = {
	&"original:item:75": {"name": "圣骑士甲", "round_block": 20, "hit_cap": 5},
	&"original:item:78": {"name": "艾罗尔宝甲", "round_block": 12, "block_persist": true},
	&"original:item:76": {"name": "圣骑士剑", "attack_flat": 6, "lifesteal": 2},
	&"original:item:74": {"name": "神剑", "energy_bonus": 1, "draw_bonus": 1},
	&"original:item:96": {"name": "破坏神宝剑", "pierce": true},
	&"original:item:73": {"name": "村正妖刀", "attack_permille": 1500, "self_damage": 3},
	&"original:item:77": {"name": "魔刀", "on_hit_vulnerable": 1},
	&"original:item:11": {"name": "青龙偃月刀", "cleave_double": true},
	&"original:item:26": {"name": "白虎半月刀", "slash_hits": 3, "extra_slash": 1},
}

const MAX_HP: int = 100
const MAX_ROUNDS: int = 20
const CLASHES: int = 3
const ENERGY: int = 3
const HAND: int = 5
const RIPOSTE_DAMAGE: int = 4
const BASE_DECK: Array[StringName] = [
	&"thrust",
	&"thrust",
	&"thrust",
	&"thrust",
	&"parry",
	&"parry",
	&"parry",
	&"parry",
	&"cleave",
	&"dodge"
]
## 每 10 级换一张牌：[换进来的牌, 换掉的牌]，按性格排序；武器系对应的那张提到最前。
const SWAPS: Dictionary = {
	&"aggressive":
	[[&"slash", &"parry"], [&"focus", &"parry"], [&"feint", &"thrust"], [&"block", &"parry"]],
	&"defensive":
	[[&"block", &"thrust"], [&"feint", &"thrust"], [&"focus", &"thrust"], [&"slash", &"thrust"]],
	&"balanced":
	[[&"slash", &"thrust"], [&"block", &"parry"], [&"focus", &"thrust"], [&"feint", &"parry"]],
}
const FAMILY_CARD: Array[StringName] = [&"", &"thrust", &"slash", &"cleave"]
const FAMILY_SWAP: Array[StringName] = [&"", &"feint", &"slash", &"focus"]

## 玩家策略：AI（对手同款启发式加随机）、BEST（启发式取最高分，不加随机）、按 skill_percent 随手出。
const AI: StringName = &"ai"
const BEST: StringName = &"best"


class Fighter:
	extends RefCounted
	var label: String = ""
	var hp: int = MAX_HP
	var block: int = 0
	var strength: int = 0
	var weak: int = 0
	var vulnerable: int = 0
	var energy: int = 0
	var weapon: int = 0
	var family: int = 0
	var armor: int = 0
	var personality: StringName = &"balanced"
	var fx: Dictionary = {}
	var deck: Array[StringName] = []
	var draw: Array[StringName] = []
	var hand: Array[StringName] = []
	var discard: Array[StringName] = []
	var riposte: bool = false
	var evade: bool = false
	var last_round: Array[StringName] = [PASS, PASS, PASS]
	var this_round: Array[StringName] = [PASS, PASS, PASS]
	var policy: StringName = AI
	var skill_percent: int = 100
	var strength_temp: int = 0
	var keep_block: bool = false
	var thorns_round: int = 0
	var double_pending: bool = false
	var double_active: bool = false
	var reveal: bool = false
	var predict: bool = false
	## 恩斯特“推演”猜的类别（模拟里总猜攻）。
	var predict_kind: StringName = ATTACK
	var predicted_hit: bool = false
	var negate_round: bool = false
	var lucky_used: bool = false
	## 被恩斯特猜中：本次交锋的攻击伤害减半。
	var blunted: bool = false
	var desperate_done: bool = false
	## 看穿时已知的对手本次扣牌（&"?" 为不知道）。
	var known: StringName = &"?"
	var swordplay: int = 0
	var level: int = 0
	## 本次交锋的守招格挡（只在这次交锋有效）。
	var clash_block: int = 0
	## 起手动作：玩家读出对手起手动作的概率（%，动作永远是真的）；读出的类别（&"?" 为没读出）与信任度。
	var read_percent: int = 0
	var hint: StringName = &"?"
	var hint_trust: float = 0.0
	var priority: bool = false

	func int_fx(key: String) -> int:
		var value: int = fx.get(key, 0)
		return value

	func bool_fx(key: String) -> bool:
		var value: bool = fx.get(key, false)
		return value


## 一局的结果：winner 0 玩家胜、1 对手胜、-1 平局；rounds 打了几回合；余额按接口换算。
class Result:
	extends RefCounted
	var winner: int = -1
	var rounds: int = 0
	var player_hp: int = 0
	var opponent_hp: int = 0
	var balance: int = 100


## 模拟开关（只给 §8 扫描用）：血量上限；无视格挡是否也无视圣骑士甲的单击上限。
static var max_hp: int = MAX_HP
static var pierce_ignores_cap: bool = false
## 武器值、护具值的折算除数；同时清零时按剩血（负得少者）判胜；白虎半月刀把劈刺全换成横斩。
static var weapon_div: int = 5
static var armor_div: int = 5
static var simultaneous_tiebreak: bool = false
static var tiger_converts: bool = false
## 同系加成 3 只加在多段攻击的第一段。
static var family_once: bool = false
## 剑术折算力量的除数；圣骑士甲的单击上限只管单段攻击。
static var strength_div: int = 25
static var cap_single_only: bool = false
## 护具值 ÷ 除数加在每张给格挡的牌上（不再每回合自带）；武器值只加在多段攻击的第一段。
static var armor_per_card: bool = false
static var weapon_once: bool = false
## 用户 11-02 定稿的开关：每 N 级换一张牌、第一张换牌按武器系提前；先手权轮流；
## 守招格挡与化解反击只在出牌那次交锋有效；对手起手动作提示。
static var swap_every: int = 10
static var family_lead: bool = true
static var initiative: bool = false
static var clash_block: bool = false
static var tells: bool = false
## 用户 11-02 第二轮定稿：每 15 级加一张牌（不再换掉劈刺、化解）。
static var deck_add: bool = false

var rng: GameRng


func _init(seed: int) -> void:
	rng = GameRng.create_ext(seed)


## 人物：剑术、战斗等级、武器系、武器值、护具值、性格、名器键（可多件）、绝招卡。
static func fighter(
	swordplay: int,
	level: int,
	family: int,
	weapon: int,
	armor: int,
	personality: StringName = &"balanced",
	gear: Array[StringName] = [],
	signature: StringName = &"",
	extras: Array[StringName] = [],
	passive: StringName = &""
) -> Fighter:
	var result: Fighter = Fighter.new()
	result.swordplay = swordplay
	result.level = level
	result.strength = clampi(swordplay / strength_div, 0, 100 / strength_div)
	result.family = family
	result.weapon = weapon
	result.armor = armor
	result.personality = personality
	for key: StringName in gear:
		var entry: Dictionary = GEAR[key]
		for field: String in entry:
			result.fx[field] = entry[field]
	result.deck = deck_for(level, family, personality)
	if tiger_converts and result.int_fx("slash_hits") > 0:
		for index: int in result.deck.size():
			if result.deck[index] == &"thrust":
				result.deck[index] = &"slash"
	if signature != &"":
		result.deck.append(signature)
	result.deck.append_array(extras)
	if passive != &"":
		var traits: Dictionary = PASSIVES[passive]
		for field: String in traits:
			result.fx[field] = traits[field]
	for step: int in result.int_fx("extra_slash"):
		result.deck.append(&"slash")
	return result


## 主角在某战斗等级已解锁的专属卡。
static func hero_cards(hero: StringName, level: int) -> Array[StringName]:
	var result: Array[StringName] = []
	var cards: Array = HEROES[hero]
	for index: int in mini(level / 10, cards.size()):
		var id: StringName = cards[index]
		result.append(id)
	return result


static func deck_for(level: int, family: int, personality: StringName) -> Array[StringName]:
	var result: Array[StringName] = BASE_DECK.duplicate()
	var source: Array = SWAPS[personality]
	var order: Array = source.duplicate()
	var lead: StringName = (
		FAMILY_SWAP[family] if family_lead and family < FAMILY_SWAP.size() else &""
	)
	for index: int in order.size():
		var pair: Array = order[index]
		var card: StringName = pair[0]
		if card == lead:
			order.remove_at(index)
			order.push_front(pair)
			break
	for step: int in mini(level / swap_every, order.size()):
		var pair: Array = order[step]
		var incoming: StringName = pair[0]
		var outgoing: StringName = pair[1]
		if deck_add:
			result.append(incoming)
			continue
		var at: int = result.find(outgoing)
		if at < 0:
			at = result.find(&"thrust" if outgoing == &"parry" else &"parry")
		if at >= 0:
			result[at] = incoming
	return result


func play(player: Fighter, opponent: Fighter) -> Result:
	var sides: Array[Fighter] = [player, opponent]
	for side: Fighter in sides:
		side.hp = max_hp
		side.draw = side.deck.duplicate()
		_shuffle(side.draw)
	var result: Result = Result.new()
	# 先手权：开局剑术高的一方先拿（相同时玩家先），之后每回合轮流。
	var first: Fighter = player if player.swordplay >= opponent.swordplay else opponent
	var second: Fighter = opponent if first == player else player
	for round_number: int in range(1, MAX_ROUNDS + 1):
		result.rounds = round_number
		var lead: Fighter = first if round_number % 2 == 1 else second
		player.priority = lead == player
		opponent.priority = lead == opponent
		for side: Fighter in sides:
			_begin_round(side)
		if _over(player, opponent):
			break
		for clash: int in CLASHES:
			var picks: Array[StringName] = [PASS, PASS]
			# 看穿：先看对手扣下的牌再出。
			if player.reveal:
				picks[1] = _choose(opponent, player, clash, round_number)
				player.known = picks[1]
				picks[0] = _choose(player, opponent, clash, round_number)
				player.known = &"?"
			else:
				picks[1] = _choose(opponent, player, clash, round_number)
				_show_tell(player, opponent, picks[1])
				picks[0] = _choose(player, opponent, clash, round_number)
				player.hint = &"?"
			_resolve(player, opponent, picks[0], picks[1])
			player.this_round[clash] = picks[0]
			opponent.this_round[clash] = picks[1]
			if _over(player, opponent):
				break
		for side: Fighter in sides:
			_end_round(side)
		if _over(player, opponent):
			break
	result.player_hp = maxi(player.hp, 0)
	result.opponent_hp = maxi(opponent.hp, 0)
	if result.player_hp > 0 and result.opponent_hp <= 0:
		result.winner = 0
		result.balance = 200
	elif result.opponent_hp > 0 and result.player_hp <= 0:
		result.winner = 1
		result.balance = 0
	elif simultaneous_tiebreak and result.player_hp <= 0 and player.hp != opponent.hp:
		result.winner = 0 if player.hp > opponent.hp else 1
		result.balance = 200 if result.winner == 0 else 0
	else:
		result.balance = clampi(
			100 + (result.player_hp - result.opponent_hp) * 100 / max_hp, 1, 199
		)
	return result


## 起手动作：对手每次扣牌后都做与牌类别相符的细微动作，没有假动作，也没有任何提示文字。
## 模拟里玩家按 read_percent 读出，读出就当真；没读出等于没看到。
## 读出与否是玩家的观察力，不是游戏规则，所以用测试专用随机流。
func _show_tell(viewer: Fighter, _actor: Fighter, card: StringName) -> void:
	viewer.hint = &"?"
	if not tells:
		return
	if rng.roll(100, &"test.read") >= viewer.read_percent:
		return
	viewer.hint = kind_of(card)
	viewer.hint_trust = 1.0


## 起手提示按牌的类别：攻招、守招、技巧；不出牌算“守”（后撤观望）。
static func kind_of(card: StringName) -> StringName:
	if card == PASS:
		return GUARD
	var entry: Dictionary = CARDS[card]
	var kind: StringName = entry["kind"]
	return kind


static func _over(a: Fighter, b: Fighter) -> bool:
	return a.hp <= 0 or b.hp <= 0


func _shuffle(cards: Array[StringName]) -> void:
	for index: int in range(cards.size() - 1, 0, -1):
		var other: int = rng.roll(index + 1, &"duel.card.shuffle")
		var held: StringName = cards[index]
		cards[index] = cards[other]
		cards[other] = held


func _draw(side: Fighter, count: int) -> void:
	for step: int in count:
		if side.draw.is_empty():
			if side.discard.is_empty():
				return
			side.draw = side.discard.duplicate()
			side.discard.clear()
			_shuffle(side.draw)
		side.hand.append(side.draw.pop_back())


func _begin_round(side: Fighter) -> void:
	if side.keep_block:
		side.keep_block = false
	elif not side.bool_fx("block_persist"):
		side.block = 0
	var round_block: int = side.int_fx("round_block")
	if round_block > 0:
		side.block += round_block
	elif not armor_per_card:
		side.block += side.armor / armor_div
	side.energy = ENERGY + side.int_fx("energy_bonus")
	side.riposte = false
	side.strength_temp = 0
	side.thorns_round = 0
	side.reveal = false
	side.predicted_hit = false
	side.negate_round = false
	side.lucky_used = false
	side.hp -= side.int_fx("self_damage")
	_draw(side, HAND + side.int_fx("draw_bonus"))


func _end_round(side: Fighter) -> void:
	side.discard.append_array(side.hand)
	side.hand.clear()
	side.weak = maxi(side.weak - 1, 0)
	side.vulnerable = maxi(side.vulnerable - 1, 0)
	side.last_round = side.this_round.duplicate()
	side.this_round = [PASS, PASS, PASS]


static func cost_of(side: Fighter, id: StringName) -> int:
	if id == &"cleave" and side.bool_fx("cleave_double"):
		return 1
	var card: Dictionary = CARDS[id]
	var cost: int = card["cost"]
	return cost


static func hits_of(side: Fighter, id: StringName) -> int:
	var card: Dictionary = CARDS[id]
	var hits: int = card.get("hits", 0)
	if id == &"slash" and side.int_fx("slash_hits") > 0:
		hits = side.int_fx("slash_hits")
	return hits


## 单段伤害：(卡面 + 力量 + 武器值/5 + 同系 3 + 名器加值) × 名器倍率 × 虚弱 0.75 × 对方破绽 1.5，逐步截断。
static func hit_damage(
	attacker: Fighter,
	defender: Fighter,
	id: StringName,
	with_family: bool = true,
	foe_card: StringName = &""
) -> int:
	var card: Dictionary = CARDS[id]
	var base: int = card.get("damage", 0)
	if card.get("from_block", false):
		return attacker.block + attacker.clash_block
	if id == &"cleave" and attacker.bool_fx("cleave_double"):
		base *= 2
	var move: int = card.get("move", -1)
	var amount: int = (
		base
		+ attacker.strength
		+ attacker.strength_temp
		+ (attacker.weapon / weapon_div if with_family or not weapon_once else 0)
		+ attacker.int_fx("attack_flat")
	)
	if with_family and move >= 0 and attacker.family == move + 1:
		amount += 3
	var permille: int = attacker.int_fx("attack_permille")
	if permille > 0:
		amount = amount * permille / 1000
	var below: int = attacker.int_fx("execute_below")
	if below > 0 and defender.hp * 100 < below * max_hp:
		amount = amount * attacker.int_fx("execute_permille") / 1000
	if card.get("double_vs_guard", false) and foe_card != &"" and CARDS[foe_card]["kind"] == GUARD:
		amount *= 2
	if card.get("double_if_predicted", false) and attacker.predicted_hit:
		amount *= 2
	if attacker.blunted:
		amount /= 2
	if attacker.weak > 0:
		amount = amount * 750 / 1000
	if defender.vulnerable > 0:
		amount = amount * 1500 / 1000
	return maxi(amount, 0)


func _resolve(a: Fighter, b: Fighter, card_a: StringName, card_b: StringName) -> void:
	_pay(a, card_a)
	_pay(b, card_b)
	a.evade = false
	b.evade = false
	a.blunted = false
	b.blunted = false
	a.double_active = a.double_pending
	a.double_pending = false
	b.double_active = b.double_pending
	b.double_pending = false
	# 作废、掉包、偷牌、预判在亮牌后、技巧之前生效，双方都按原来扣下的牌判。
	var on_b: Array = _intercept(a, b, card_a, card_b)
	var on_a: Array = _intercept(b, a, card_b, card_a)
	var final_b: StringName = on_b[0]
	var final_a: StringName = on_a[0]
	var plays_a: Array[StringName] = []
	var plays_b: Array[StringName] = []
	for id: StringName in [final_a, on_b[1]]:
		if id != PASS:
			plays_a.append(id)
	for id: StringName in [final_b, on_a[1]]:
		if id != PASS:
			plays_b.append(id)
	# 技巧 → 守招 → 攻招。
	for id: StringName in plays_a:
		_skill(a, b, id, final_b)
	for id: StringName in plays_b:
		_skill(b, a, id, final_a)
	for id: StringName in plays_a:
		_guard(a, b, id, final_b)
	for id: StringName in plays_b:
		_guard(b, a, id, final_a)
	# 先手权：先手方的攻招先结算，这一下把对方打倒的话，对方这一招不生效。
	var lead: Fighter = b if initiative and b.priority else a
	var follow: Fighter = a if lead == b else b
	var lead_plays: Array[StringName] = plays_b if lead == b else plays_a
	var follow_plays: Array[StringName] = plays_a if lead == b else plays_b
	for id: StringName in lead_plays:
		_attack(lead, follow, id, final_a if lead == b else final_b)
	if not (initiative and follow.hp <= 0):
		for id: StringName in follow_plays:
			_attack(follow, lead, id, final_b if lead == b else final_a)
	if clash_block:
		for side: Fighter in [a, b]:
			side.clash_block = 0
			side.riposte = false
	for side: Fighter in [a, b]:
		var desperate: int = side.int_fx("desperate_strength")
		if desperate > 0 and not side.desperate_done and side.hp * 2 < max_hp:
			side.desperate_done = true
			side.strength += desperate


func _pay(me: Fighter, id: StringName) -> void:
	if id == PASS:
		return
	me.hand.erase(id)
	me.energy -= cost_of(me, id)
	var card: Dictionary = CARDS[id]
	if not card.get("ult", false):
		me.discard.append(id)


## me 对 foe 扣下的牌动手脚：返回 [foe 最终出的牌, me 偷来要结算的牌]。
func _intercept(me: Fighter, foe: Fighter, mine: StringName, theirs: StringName) -> Array:
	var card: Dictionary = CARDS[mine] if mine != PASS else {}
	var result: Array = [theirs, PASS]
	# 推演与作废、掉包各自生效（与 core 的 DuelClashRules 一致，§11.3）。
	if me.predict and theirs != PASS and kind_of(theirs) == me.predict_kind:
		me.predicted_hit = true
		foe.blunted = true
		if me.bool_fx("predict_refund"):
			me.energy += 1
			_draw(me, 1)
	if theirs == PASS:
		pass
	elif me.negate_round or card.get("negate_now", false):
		result[0] = PASS
	elif card.get("steal", false):
		result = [PASS, theirs]
	elif card.get("swap", false) and not foe.hand.is_empty():
		# 用户定 Q23 A：换下的牌留在弃牌堆、不退气；换上的牌从他手里随机取，不另付气。
		var pick: int = rng.roll(foe.hand.size(), &"duel.card.swap")
		var swapped: StringName = foe.hand[pick]
		foe.hand.remove_at(pick)
		foe.discard.append(swapped)
		result[0] = swapped
	me.predict = false
	return result


func _skill(me: Fighter, foe: Fighter, id: StringName, foe_id: StringName) -> void:
	var card: Dictionary = CARDS[id]
	var draw: int = card.get("draw", 0)
	_draw(me, draw)
	var temp: int = card.get("strength_round", 0)
	me.strength_temp += temp
	if card.get("reveal_round", false):
		me.reveal = true
	if card.get("predict", false):
		me.predict = true
	if card.get("negate_round", false):
		me.negate_round = true
	if card.get("double_next", false):
		me.double_pending = true
	if card.get("steal_hand", false) and not foe.hand.is_empty():
		var pick: int = rng.roll(foe.hand.size(), &"duel.card.plunder")
		me.hand.append(foe.hand[pick])
		foe.hand.remove_at(pick)
	if card["kind"] != SKILL:
		return
	var weak: int = card.get("weak", 0)
	foe.weak += weak
	if card.has("vulnerable_if_guard") and foe_id != PASS and CARDS[foe_id]["kind"] == GUARD:
		var extra: int = card["vulnerable_if_guard"]
		foe.vulnerable += extra
	var strength: int = card.get("strength", 0)
	me.strength += strength


func _guard(me: Fighter, foe: Fighter, id: StringName, foe_id: StringName) -> void:
	var card: Dictionary = CARDS[id]
	var block: int = card.get("block", 0)
	# §11.3 推演猜中：那一招的伤害与格挡都减半。
	if me.blunted:
		block /= 2
	if block > 0 and armor_per_card and me.int_fx("round_block") == 0:
		block += me.armor / armor_div
	if clash_block and not card.get("block_keep", false):
		me.clash_block += block
	else:
		me.block += block
	if card.get("block_keep", false):
		me.keep_block = true
	if card.get("block_double", false):
		me.block = (me.block + me.clash_block) * 2
		me.clash_block = 0
	var thorns: int = card.get("thorns_round", 0)
	me.thorns_round += thorns
	if card.has("riposte"):
		me.riposte = true
	if card.get("evade", false):
		me.evade = true
		if foe_id == PASS or hits_of(foe, foe_id) == 0:
			_draw(me, 1)


func _attack(me: Fighter, foe: Fighter, id: StringName, foe_id: StringName) -> void:
	# 双方攻招同时结算：先结算的一方即使把对方打倒，对方这一招照样落下（同时清零算平局）。
	if id == PASS:
		return
	var hits: int = hits_of(me, id)
	if hits == 0 or foe.evade:
		return
	if me.double_active:
		hits *= 2
	var card: Dictionary = CARDS[id]
	var pierce: bool = me.bool_fx("pierce") or card.get("pierce_card", false)
	var first: int = hit_damage(me, foe, id, true, foe_id)
	var rest: int = hit_damage(me, foe, id, not family_once, foe_id)
	for step: int in hits:
		var damage: int = first if step == 0 else rest
		if foe.int_fx("lucky") > 0 and not foe.lucky_used:
			foe.lucky_used = true
			damage = maxi(damage - foe.int_fx("lucky"), 0)
		var absorbed: int = 0
		if not pierce:
			var quick: int = mini(foe.clash_block, damage)
			foe.clash_block -= quick
			absorbed = quick + mini(foe.block, damage - quick)
			foe.block -= absorbed - quick
		var loss: int = damage - absorbed
		var cap: int = foe.int_fx("hit_cap")
		if cap > 0 and not (pierce and pierce_ignores_cap) and not (cap_single_only and hits > 1):
			loss = mini(loss, cap)
		foe.hp -= loss
		if absorbed > 0 and foe.int_fx("thorns") > 0:
			me.hp -= foe.int_fx("thorns")
		me.hp -= foe.thorns_round
		if loss == 0 and damage > 0 and foe.riposte:
			_counter(me, RIPOSTE_DAMAGE)
		if loss > 0:
			me.hp = mini(max_hp, me.hp + me.int_fx("lifesteal"))
			foe.vulnerable += me.int_fx("on_hit_vulnerable")
	var weak_hit: int = card.get("weak_hit", 0)
	foe.weak += weak_hit
	var vulnerable: int = card.get("vulnerable", 0)
	foe.vulnerable += vulnerable


## 反击：不吃力量与武器，照常先扣格挡。
static func _counter(target: Fighter, amount: int) -> void:
	var quick: int = mini(target.clash_block, amount)
	target.clash_block -= quick
	var absorbed: int = mini(target.block, amount - quick)
	target.block -= absorbed
	target.hp -= amount - quick - absorbed


## 出牌：返回本次交锋扣下的牌（PASS 为不出）。
func _choose(me: Fighter, foe: Fighter, clash: int, round_number: int) -> StringName:
	var options: Array[StringName] = [PASS]
	for id: StringName in me.hand:
		if cost_of(me, id) <= me.energy and not options.has(id):
			options.append(id)
	if options.size() == 1:
		return PASS
	if me.policy != AI and rng.roll(100, &"test.skill") >= me.skill_percent:
		return options[rng.roll(options.size(), &"test.random")]
	var scores: Array[float] = []
	var best: int = 0
	for index: int in options.size():
		var value: float = score(me, foe, options[index], clash, round_number)
		if me.policy == AI and options[index] != PASS and me.last_round[clash] == options[index]:
			value *= 0.7
		scores.append(value)
		if value > scores[best]:
			best = index
	if me.policy != AI or rng.roll(100, &"duel.ai") < 60:
		return options[best]
	# 其余 40%：按正分加权随机，避免每回合同一套。
	var total: float = 0.0
	for value: float in scores:
		total += maxf(value, 0.0)
	if total <= 0.0:
		return options[best]
	var pick: float = rng.roll(1000, &"duel.ai") / 1000.0 * total
	for index: int in options.size():
		pick -= maxf(scores[index], 0.0)
		if pick < 0.0:
			return options[index]
	return options[best]


## 启发式：预计造成的伤害、预计挡下的伤害、状态与成长的估值；血少多守，对方叠了力量就佯攻。
static func score(
	me: Fighter, foe: Fighter, id: StringName, clash: int, round_number: int
) -> float:
	if id == PASS:
		return 0.5 if me.energy <= CLASHES - clash - 1 else 0.0
	var card: Dictionary = CARDS[id]
	var kind: StringName = card["kind"]
	var clashes_left: int = CLASHES - clash
	# 对方本次出攻招的估计：有气、有手牌就有六成。
	var p_attack: float = 0.6 if foe.energy > 0 and not foe.hand.is_empty() else 0.0
	var foe_hit: float = float(hit_damage(foe, me, &"thrust"))
	var known: StringName = me.known
	if known == &"?" and me.hint != &"?":
		# 起手提示：按信任度估对方出攻招的概率。
		p_attack = me.hint_trust if me.hint == ATTACK else (1.0 - me.hint_trust) * 0.5
	if known != &"?":
		p_attack = 1.0 if known != PASS and hits_of(foe, known) > 0 else 0.0
		if p_attack > 0.0:
			foe_hit = float(hit_damage(foe, me, known) * hits_of(foe, known))
	var incoming: float = p_attack * foe_hit * clashes_left
	var need: float = maxf(incoming - me.block, 0.0)
	if clash_block:
		need = maxf(p_attack * foe_hit - me.block, 0.0)
	var defend: float = 1.0
	if me.hp * 100 < 40 * max_hp:
		defend = 1.6
	if me.personality == &"defensive":
		defend *= 1.2
	var offend: float = 1.2 if me.personality == &"aggressive" else 1.0
	var value: float = 0.0
	var hits: int = hits_of(me, id)
	if hits > 0:
		var guess: StringName = known if known != &"?" else &""
		var total: int = (
			hit_damage(me, foe, id, true, guess)
			+ hit_damage(me, foe, id, not family_once, guess) * (hits - 1)
		)
		if me.double_active:
			total *= 2
		var piercing: bool = me.bool_fx("pierce") or card.get("pierce_card", false)
		var through: float = float(total) if piercing else maxf(total - foe.block, 0.0)
		value += (through + 0.3 * (total - through)) * offend * (1.0 - 0.15 * p_attack)
		if through >= foe.hp:
			value += 100.0
		var vulnerable: int = card.get("vulnerable", 0)
		value += 3.0 * vulnerable
	var block: int = card.get("block", 0)
	# §11.3 推演猜中：那一招的伤害与格挡都减半。
	if me.blunted:
		block /= 2
	if block > 0 and armor_per_card:
		block += me.armor / armor_div
	if block > 0:
		value += minf(block, need) * defend
	if card.get("evade", false):
		value += p_attack * foe_hit * defend + (1.0 - p_attack) * 3.0
	if id == &"feint":
		value += 5.0 + 4.0 * minf(foe.strength, 4.0)
	var strength: int = card.get("strength", 0)
	value += strength * 2.0 * maxf(6.0 - round_number, 1.0)
	var later: float = float(clashes_left - 1)
	var draw: int = card.get("draw", 0)
	value += 4.0 * draw
	var temp: int = card.get("strength_round", 0)
	value += temp * 1.5 * later
	if card.get("reveal_round", false):
		value += 5.0 * later
	if card.get("negate_now", false):
		value += p_attack * foe_hit + 2.0
	if card.get("swap", false):
		value += p_attack * foe_hit * 0.6
	if card.get("steal", false):
		value += p_attack * foe_hit * 1.5 + 4.0
	if card.get("predict", false) and later > 0.0:
		value += 0.6 * foe_hit + 4.0
	if card.get("negate_round", false):
		value += later * 0.6 * foe_hit * 1.2
	if card.get("block_keep", false):
		value += 5.0
	if card.get("block_double", false):
		value += minf(float(me.block), need) * defend + 4.0
	var thorns: int = card.get("thorns_round", 0)
	value += thorns * p_attack * clashes_left
	if card.get("double_next", false) and later > 0.0:
		value += 12.0
	if card.get("steal_hand", false):
		value += 4.0
	return value - 8.0 * (cost_of(me, id) - 1)
