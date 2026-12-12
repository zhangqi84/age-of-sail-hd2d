# 甲板读招单挑的对手出招（docs/design/duel-deck.md §7，照试玩原型 aiPick()）：
# 对每个可选行动，按玩家各种出法的平均得失打分，加性格权重，再按指数权重随机抽选；起手动作约七成准。
class_name DeckDuelAi
extends RefCounted

## 起手动作三类。
const TELL_ATTACK: StringName = &"attack"
const TELL_GUARD: StringName = &"guard"
const TELL_MOVE: StringName = &"move"
const TELLS: Array[StringName] = [TELL_ATTACK, TELL_GUARD, TELL_MOVE]
## 打分（百分之一点）加成：攻击 0.25、绝招 1（原型同值）。
const ATTACK_BONUS: int = 25
const ULTIMATE_BONUS: int = 100
## 玩家走步在平均里的权重（原型 0.6）。
const MOVE_WEIGHT: int = 60
## 狡诈“留牌”：前几次交锋出牌扣分，之后加分。
const HOLD_UNTIL: int = 6
## exp(0.13 × i) × 1000，i 从 -80 到 80（打分每 10 为一格，对应原型的 exp(1.3 × 得失)）。
const EXP_TABLE: Array[int] = [
	1,
	1,
	1,
	1,
	1,
	1,
	1,
	1,
	1,
	1,
	1,
	1,
	1,
	1,
	1,
	1,
	1,
	1,
	1,
	1,
	1,
	1,
	1,
	1,
	1,
	1,
	1,
	1,
	1,
	1,
	2,
	2,
	2,
	2,
	3,
	3,
	3,
	4,
	4,
	5,
	6,
	6,
	7,
	8,
	9,
	11,
	12,
	14,
	16,
	18,
	20,
	23,
	26,
	30,
	34,
	39,
	44,
	50,
	57,
	65,
	74,
	85,
	96,
	110,
	125,
	142,
	162,
	185,
	210,
	239,
	273,
	310,
	353,
	403,
	458,
	522,
	595,
	677,
	771,
	878,
	1000,
	1139,
	1297,
	1477,
	1682,
	1916,
	2181,
	2484,
	2829,
	3222,
	3669,
	4179,
	4759,
	5419,
	6172,
	7029,
	8004,
	9116,
	10381,
	11822,
	13464,
	15333,
	17462,
	19886,
	22646,
	25790,
	29371,
	33448,
	38092,
	43380,
	49402,
	56261,
	64072,
	72966,
	83096,
	94632,
	107770,
	122732,
	139770,
	159174,
	181272,
	206438,
	235097,
	267736,
	304905,
	347234,
	395440,
	450339,
	512859,
	584058,
	665142,
	757482,
	862642,
	982401,
	1118787,
	1274106,
	1450988,
	1652426,
	1881830,
	2143081,
	2440602,
	2779427,
	3165290,
	3604722,
	4105160,
	4675073,
	5324106,
	6063242,
	6904993,
	7863602,
	8955293,
	10198542,
	11614389,
	13226795,
	15063050,
	17154229,
	19535723,
	22247835,
	25336466,
	28853887,
	32859626
]


## 一方（is_player 为玩家一方时供模拟用）对每个可选行动的打分（百分之一点），对方各出法按 _weight 加权平均（手牌按张数，走步 0.6）。
## 用 DeckDuelMatch.preview 预演，算无遗策这类自动换牌的奥义按换牌后的结果估值。
static func scores(game: DeckDuelMatch, side: DeckDuelSide) -> Dictionary:
	var is_player: bool = side == game.player
	var other: DeckDuelSide = game.enemy if is_player else game.player
	var mine: Array[StringName] = game.options(side)
	var theirs: Array[StringName] = []
	for key: StringName in game.options(other):
		if not DeckDuelSide.flag(other.card(key), "auto"):
			theirs.append(key)
	var persona: Dictionary = game.catalog.persona(side.persona)
	var result: Dictionary = {}
	for key: StringName in mine:
		var total: int = 0
		var weight: int = 0
		for answer: StringName in theirs:
			var w: int = _weight(other, answer)
			var outcome: Dictionary = (
				game.preview(key, answer) if is_player else game.preview(answer, key)
			)
			total += w * DeckDuelMatch.score_for(outcome, is_player)
			weight += w
		var value: int = total / maxi(weight, 1)
		value += _bonus(side.card(key), key, game, persona)
		result[key] = value
	return result


## 对方某个行动的权重：走步 MOVE_WEIGHT；手牌按张数各 100（只有 1 张的专属牌不再和 5 张劈等权）；绝招 100。
static func _weight(other: DeckDuelSide, answer: StringName) -> int:
	if DeckDuelRules.kind(other.card(answer)) == DeckDuelRules.MOVE:
		return MOVE_WEIGHT
	return 100 * maxi(other.hand.count(answer), 1)


## 按打分抽一个行动（原型的指数权重随机）。
static func choose(game: DeckDuelMatch, side: DeckDuelSide, rng: GameRng) -> StringName:
	var table: Dictionary = scores(game, side)
	var keys: Array[StringName] = []
	var weights: Array[int] = []
	var total: int = 0
	for key: StringName in table:
		var value: int = table[key]
		var at: int = clampi((value + (5 if value >= 0 else -5)) / 10, -80, 80) + 80
		keys.append(key)
		weights.append(EXP_TABLE[at])
		total += EXP_TABLE[at]
	var roll: int = rng.roll(maxi(total, 1), &"duel.deck.ai")
	for index: int in keys.size():
		roll -= weights[index]
		if roll < 0:
			return keys[index]
	return keys[-1] if not keys.is_empty() else DeckDuelSide.FORWARD


## 起手动作：按真招的类别，accuracy% 亮真，否则在另两类里随机亮一个。
static func tell(card_row: Dictionary, accuracy: int, rng: GameRng) -> StringName:
	var truth: StringName = category(card_row)
	if rng.roll(100, &"duel.deck.tell") < accuracy:
		return truth
	var others: Array[StringName] = []
	for item: StringName in TELLS:
		if item != truth:
			others.append(item)
	return others[rng.roll(others.size(), &"duel.deck.tell_other")]


## 看破（方案 §5：起手动作显示真招）：对手这一手真实类别（攻、守、步）下他所有可出的行动。
static func same_category(
	game: DeckDuelMatch, side: DeckDuelSide, key: StringName
) -> Array[StringName]:
	var truth: StringName = category(side.card(key))
	var result: Array[StringName] = []
	for option: StringName in game.options(side):
		if category(side.card(option)) == truth:
			result.append(option)
	return result


static func category(card_row: Dictionary) -> StringName:
	match DeckDuelRules.kind(card_row):
		DeckDuelRules.ATTACK:
			return TELL_ATTACK
		DeckDuelRules.MOVE:
			return TELL_MOVE
	return TELL_GUARD


static func _bonus(
	card_row: Dictionary, key: StringName, game: DeckDuelMatch, persona: Dictionary
) -> int:
	var exchange: int = game.exchange
	var kind: String = DeckDuelRules.kind(card_row)
	var value: int = 0
	if kind == DeckDuelRules.ATTACK:
		value += ATTACK_BONUS + DeckDuelCatalog.number(persona, "attack", 0)
	elif kind == DeckDuelRules.MOVE:
		value += DeckDuelCatalog.number(persona, "move", 0)
	else:
		value += DeckDuelCatalog.number(persona, "guard", 0)
	# 绝招加分只在够得着时给（原型无此条件，会在两步之外白放绝招）。
	if key == DeckDuelSide.ULTIMATE and DeckDuelCatalog.number(card_row, "reach") >= game.distance:
		value += ULTIMATE_BONUS
	var hold: int = DeckDuelCatalog.number(persona, "hold", 0)
	if hold != 0 and kind != DeckDuelRules.MOVE and key != DeckDuelSide.ULTIMATE:
		value += -hold if exchange < HOLD_UNTIL else hold
	return value
