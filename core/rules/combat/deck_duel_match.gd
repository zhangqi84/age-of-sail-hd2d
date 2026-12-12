# 甲板读招单挑的一局（docs/design/duel-deck.md §1–§4，照试玩原型 play()）：发牌、可选行动、
# 结算后的修正（特技、名器、属性）、推动换算、先手、气势、对峙与终局。余额按“玩家推向 200”记。
class_name DeckDuelMatch
extends RefCounted

var catalog: DeckDuelCatalog
var player: DeckDuelSide
var enemy: DeckDuelSide
var balance: int = 100
var distance: int = 3
## 已结算的交锋次数。
var exchange: int = 0
## 连续几次双方都没出牌（只走步）。
var idle_streak: int = 0
var player_mult: int = 100
var enemy_mult: int = 100
## 推动换算成余额后再乘的百分比（新手引导局减半，不改牌面点数）。
var push_percent: int = 100
## 每次交锋双方实际亮出的牌（换牌后），按次序：{player, enemy}，各为 {key, name, art}。牌表“已出”按它对齐。
var history: Array[Dictionary] = []


func _init(table: DeckDuelCatalog, player_side: DeckDuelSide, enemy_side: DeckDuelSide) -> void:
	catalog = table
	player = player_side
	enemy = enemy_side
	balance = catalog.param("start_balance", 100)
	distance = catalog.param("start_distance", 3)
	player_mult = rating_multiplier(player.rating(), enemy.rating())
	enemy_mult = rating_multiplier(enemy.rating(), player.rating())


## 属性倍率（百分比）：100 + 斜率 ×（己 − 彼）÷ 彼，裁到上下限。
func rating_multiplier(own: int, other: int) -> int:
	var base: int = maxi(other, 1)
	var value: int = 100 + catalog.param("rating_slope", 80) * (own - base) / base
	return clampi(value, catalog.param("rating_min", 52), catalog.param("rating_max", 166))


## 洗牌、交替发牌（玩家先），再给额外牌：等级牌、专属牌、名器多给的牌。返回洗好的整副牌顺序。
func deal(rng: GameRng) -> Array[StringName]:
	var cards: Array[StringName] = catalog.deck()
	for index: int in range(cards.size() - 1, 0, -1):
		var other: int = rng.roll(index + 1, &"duel.deck.shuffle")
		var held: StringName = cards[index]
		cards[index] = cards[other]
		cards[other] = held
	var size: int = catalog.param("hand_size", 10)
	for index: int in mini(cards.size(), size * 2):
		(player if index % 2 == 0 else enemy).hand.append(cards[index])
	for side: DeckDuelSide in [player, enemy]:
		_extras(side)
		sort_hand(side)
	return cards


func _extras(side: DeckDuelSide) -> void:
	var every: int = catalog.param("level_card_every", 15)
	if every > 0:
		for _index: int in side.battle_level / every:
			side.extras.append(catalog.level_card)
	if not side.unlocked(&"exclusive").is_empty():
		side.extras.append(DeckDuelSide.EXCLUSIVE)
	for item: StringName in side.gear_keys:
		var extra: Variant = catalog.gear_row(item).get("extra_cards")
		if extra is Array:
			var keys: Array = extra
			for key: Variant in keys:
				side.extras.append(StringName(str(key)))
	side.hand.append_array(side.extras)


func sort_hand(side: DeckDuelSide) -> void:
	var order: Array = catalog.hand_order
	side.hand.sort_custom(
		func(left: StringName, right: StringName) -> bool:
			return order.find(String(left)) < order.find(String(right))
	)


## 这一方现在能选的行动（去重的手牌、进步、能退时退步、气势满时绝招）。
func options(side: DeckDuelSide) -> Array[StringName]:
	var result: Array[StringName] = []
	for key: StringName in side.hand:
		if key in result or (side.no_parry and key == &"parry"):
			continue
		result.append(key)
	result.append(DeckDuelSide.FORWARD)
	if side.own_balance(balance, side == player) > catalog.param("rail_zone", 40):
		result.append(DeckDuelSide.BACK)
	if side.can_ultimate():
		result.append(DeckDuelSide.ULTIMATE)
	return result


## 算无遗策（奥义 auto）：换成手里克对方这一下的最佳牌，不消耗。
## 估值同分时（v3 设计细化，主导 11-12 定）：先出基础牌、留住专属牌，再出手里张数多的，
## 张数也相同按理牌顺序（hand_order）取前一张；全程确定，不取随机数。
func auto_pick(side: DeckDuelSide, other_key: StringName) -> StringName:
	var best: StringName = DeckDuelSide.FORWARD
	var best_rank: Array[int] = []
	for key: StringName in side.hand:
		var outcome: Dictionary = (
			DeckDuelRules.resolve(player, enemy, distance, key, other_key)
			if side == player
			else DeckDuelRules.resolve(player, enemy, distance, other_key, key)
		)
		var order: int = catalog.hand_order.find(String(key))
		var rank: Array[int] = [
			score_for(outcome, side == player),
			0 if key == DeckDuelSide.EXCLUSIVE else 1,
			side.hand.count(key),
			-(order if order >= 0 else catalog.hand_order.size()),
		]
		if best_rank.is_empty() or _ranks_above(rank, best_rank):
			best_rank = rank
			best = key
	return best


## 两组同长的整数排位逐项比（前项大者胜）。
static func _ranks_above(left: Array[int], right: Array[int]) -> bool:
	for index: int in left.size():
		if left[index] != right[index]:
			return left[index] > right[index]
	return false


## 不改状态地预演一次交锋（AI 与模拟估值用）：算无遗策先换成克对方这一手的最佳牌，命中再加 auto_push。
func preview(player_key: StringName, enemy_key: StringName) -> Dictionary:
	var keys: Array[StringName] = [player_key, enemy_key]
	var bonus: Array[int] = [0, 0]
	for index: int in 2:
		var side: DeckDuelSide = player if index == 0 else enemy
		var card_row: Dictionary = side.card(keys[index])
		if keys[index] == DeckDuelSide.ULTIMATE and DeckDuelSide.flag(card_row, "auto"):
			keys[index] = auto_pick(side, keys[1 - index])
			bonus[index] = DeckDuelCatalog.number(card_row, "auto_push", 0)
	var outcome: Dictionary = DeckDuelRules.resolve(player, enemy, distance, keys[0], keys[1])
	var to_enemy: int = outcome["to_enemy"]
	var to_player: int = outcome["to_player"]
	if bonus[0] > 0 and to_enemy > 0:
		outcome["to_enemy"] = to_enemy + bonus[0]
	if bonus[1] > 0 and to_player > 0:
		outcome["to_player"] = to_player + bonus[1]
	return outcome


## 一方看这次结算的得失（百分之一点）：推对方 − 被推，加先手 0.8。
static func score_for(outcome: Dictionary, is_player: bool) -> int:
	var to_enemy: int = outcome["to_enemy"]
	var to_player: int = outcome["to_player"]
	var adv_player: int = 1 if outcome["adv_player"] else 0
	var adv_enemy: int = 1 if outcome["adv_enemy"] else 0
	var value: int = (to_enemy - to_player) * 100 + 80 * (adv_player - adv_enemy)
	return value if is_player else -value


## 结算一次交锋并改状态。返回 resolve 的结果，另加 push_enemy / push_player（余额点数）、
## balance、exchange、player_action / enemy_action（选的行动）、
## player_shown / enemy_shown（算无遗策换牌前的奥义牌名）。
func play(player_key: StringName, enemy_key: StringName) -> Dictionary:
	var chosen: Array[StringName] = [player_key, enemy_key]
	var keys: Array[StringName] = [player_key, enemy_key]
	var effects: Array = []
	## 算无遗策换牌后命中多推的点数（内容表奥义的 auto_push）。
	var auto_push: Array[int] = [0, 0]
	## 换牌前亮出的奥义牌名（表现层先翻奥义牌面再换成实际出的牌）；没换牌为空。
	var shown: Array[String] = ["", ""]
	for index: int in 2:
		var side: DeckDuelSide = player if index == 0 else enemy
		var card_row: Dictionary = side.card(keys[index])
		if keys[index] == DeckDuelSide.ULTIMATE and DeckDuelSide.flag(card_row, "auto"):
			keys[index] = auto_pick(side, keys[1 - index])
			auto_push[index] = DeckDuelCatalog.number(card_row, "auto_push", 0)
			shown[index] = str(card_row.get("name", ""))
			effects.append(_secret(index, side, &"auto"))
	var outcome: Dictionary = DeckDuelRules.resolve(player, enemy, distance, keys[0], keys[1])
	var shown_rows: Array[Dictionary] = [outcome["player_card"], outcome["enemy_card"]]
	history.append(
		{
			"player": _shown_card(keys[0], shown_rows[0]),
			"enemy": _shown_card(keys[1], shown_rows[1])
		}
	)
	var resolved: Array = outcome["effects"]
	effects.append_array(resolved)
	var leads: Array[bool] = [player.advantage, enemy.advantage]
	for index: int in 2:
		var side: DeckDuelSide = player if index == 0 else enemy
		_spend(side, chosen[index], keys[index])
	distance = outcome["distance"]
	var to_player: int = outcome["to_player"]
	var to_enemy: int = outcome["to_enemy"]
	var units: Array[int] = [to_player, to_enemy]
	for index: int in 2:
		if auto_push[index] > 0 and units[1 - index] > 0:
			units[1 - index] += auto_push[index]
	for index: int in 2:
		var attacker: DeckDuelSide = player if index == 0 else enemy
		var defender: DeckDuelSide = enemy if index == 0 else player
		var card_row: Dictionary = outcome["player_card" if index == 0 else "enemy_card"]
		units[1 - index] = _modify(
			units[1 - index], attacker, defender, card_row, leads[index], index, effects
		)
	_advance(outcome, effects)
	var pushes: Array[int] = [_convert(units[1], player_mult), _convert(units[0], enemy_mult)]
	balance = clampi(balance + pushes[0] - pushes[1], 0, catalog.param("max_balance", 200))
	exchange += 1
	_standoff(keys, pushes[0] > 0 or pushes[1] > 0, effects)
	outcome.merge(
		{
			"push_enemy": pushes[0],
			"push_player": pushes[1],
			"balance": balance,
			"exchange": exchange,
			"player_action": player_key,
			"enemy_action": enemy_key,
			"player_shown": shown[0],
			"enemy_shown": shown[1],
			"effects": effects
		},
		true
	)
	return outcome


static func _shown_card(key: StringName, row: Dictionary) -> Dictionary:
	return {"key": key, "name": str(row.get("name", key)), "art": str(row.get("art", ""))}


func finished() -> bool:
	return result() != 2


## 1 玩家胜、-1 对手胜、0 平手、2 未结束。推到船舷当场分胜负；双方牌打完或打满上限时按余额偏向。
func result() -> int:
	var top: int = catalog.param("max_balance", 200)
	if balance >= top:
		return 1
	if balance <= 0:
		return -1
	var empty: bool = player.hand.is_empty() and enemy.hand.is_empty()
	if not empty and exchange < catalog.param("max_exchanges", 30):
		return 2
	var center: int = top / 2
	return 1 if balance > center else (-1 if balance < center else 0)


func _spend(side: DeckDuelSide, chosen: StringName, used: StringName) -> void:
	if chosen == DeckDuelSide.ULTIMATE:
		side.momentum = 0
		if not side.unlocked(&"secret").is_empty() and not side.secret_used:
			side.secret_used = true
			side.forget_cards()
		return
	var at: int = side.hand.find(used)
	if at >= 0:
		side.hand.remove_at(at)
		side.used.append(used)


## 推动修正，顺序同原型：先手刺加成、武器、绝招倍率、护具、魔刀代价、圣骑士甲封顶、艾罗尔宝甲减半。
func _modify(
	value: int,
	attacker: DeckDuelSide,
	defender: DeckDuelSide,
	card_row: Dictionary,
	led: bool,
	index: int,
	effects: Array
) -> int:
	if value <= 0:
		return value
	var who: String = "player" if index == 0 else "enemy"
	var target: String = "enemy" if index == 0 else "player"
	var attack: bool = DeckDuelRules.kind(card_row) == DeckDuelRules.ATTACK
	var bonus: int = attacker.skill_value("lead_stab_bonus")
	if bonus > 0 and led and DeckDuelSide.flag(card_row, "stab"):
		value += bonus
		effects.append(_tag(who, "skill", attacker.skill_name(), &"lead_stab_bonus"))
	if attack:
		value += attacker.weapon / maxi(catalog.param("weapon_divisor", 20), 1)
	var percent: int = attacker.gear_value("ultimate_percent", 100)
	if percent != 100 and DeckDuelSide.flag(card_row, "ultimate"):
		value = (value * percent + 50) / 100
		effects.append(
			_tag(who, "gear", attacker.gear_source("ultimate_percent"), &"ultimate_percent")
		)
	value = maxi(1, value - defender.armor / maxi(catalog.param("armor_divisor", 20), 1))
	if defender.gear_value("hit_extra") > 0:
		value += defender.gear_value("hit_extra")
		effects.append(_tag(target, "gear", defender.gear_source("hit_extra"), &"hit_extra"))
	var cap: int = defender.gear_value("hit_cap")
	if cap > 0 and value > cap:
		value = cap
		effects.append(_tag(target, "gear", defender.gear_source("hit_cap"), &"hit_cap"))
	var own: int = defender.own_balance(balance, defender == player)
	if defender.gear_value("rail_halve") > 0 and own <= catalog.param("rail_zone", 40):
		value = (value + 1) / 2
		effects.append(_tag(target, "gear", defender.gear_source("rail_halve"), &"rail_halve"))
	return value


## 先手、气势与命中后的奥义附加效果。
func _advance(outcome: Dictionary, effects: Array) -> void:
	var adv_player: bool = outcome["adv_player"]
	var adv_enemy: bool = outcome["adv_enemy"]
	var to_enemy: int = outcome["to_enemy"]
	var to_player: int = outcome["to_player"]
	var gains: Array[bool] = [adv_player, adv_enemy]
	var hits: Array[bool] = [to_enemy > 0, to_player > 0]
	var cap: int = catalog.param("momentum_cap", 3)
	player.no_parry = false
	enemy.no_parry = false
	for index: int in 2:
		var side: DeckDuelSide = player if index == 0 else enemy
		var other: DeckDuelSide = enemy if index == 0 else player
		side.advantage = gains[index]
		if gains[index]:
			var bonus: int = side.gear_value("momentum_bonus")
			side.momentum = mini(cap, side.momentum + 1 + bonus)
			if bonus > 0:
				effects.append(
					_tag(
						_name(index), "gear", side.gear_source("momentum_bonus"), &"momentum_bonus"
					)
				)
		var card_row: Dictionary = outcome["player_card" if index == 0 else "enemy_card"]
		if not hits[index]:
			continue
		if DeckDuelSide.flag(card_row, "momentum_back"):
			side.momentum = mini(cap, DeckDuelCatalog.number(card_row, "momentum_back"))
			effects.append(_secret(index, side, &"momentum_back"))
		if DeckDuelSide.flag(card_row, "reset_far"):
			distance = catalog.param("max_distance", 3)
			effects.append(_secret(index, side, &"reset_far"))
		if DeckDuelSide.flag(card_row, "no_parry_next"):
			other.no_parry = true
			effects.append(_secret(index, side, &"no_parry_next"))


## 推动点数换算成余额：× 每点余额 ×（1 + 0.1 × 已交锋次数）四舍五入，再乘属性倍率，单次封顶。
func _convert(units: int, mult: int) -> int:
	if units <= 0:
		return 0
	var step: int = catalog.param("escalate_tenths", 1)
	var scaled: int = (units * catalog.param("push_unit", 9) * (10 + step * exchange) + 5) / 10
	var value: int = mini(scaled * mult / 100, catalog.param("single_push_cap", 80))
	return maxi(1, value * push_percent / 100) if push_percent != 100 else value


## 对峙（§1，主导方案“连续两次双方都不出牌，各推 5 回中线，进步方得先手”）：
## standoff_trigger 0 = 双方都只走步，1 = 双方都没推到对方；连续 standoff_after 次触发。
## standoff_close 1 = 双方被逼回贴身（距离 1）；0 = 余额向中线回拉 standoff_pull。进步的一方拿先手。
func _standoff(keys: Array[StringName], pushed: bool, effects: Array) -> void:
	var moves: Array[StringName] = [DeckDuelSide.FORWARD, DeckDuelSide.BACK]
	var idle: bool = (
		not pushed
		if catalog.param("standoff_trigger", 1) == 1
		else keys[0] in moves and keys[1] in moves
	)
	if not idle:
		idle_streak = 0
		return
	idle_streak += 1
	var after: int = catalog.param("standoff_after", 0)
	if after <= 0 or idle_streak < after:
		return
	idle_streak = 0
	if catalog.param("standoff_close", 1) == 1:
		distance = 1
	else:
		var center: int = catalog.param("max_balance", 200) / 2
		var pull: int = catalog.param("standoff_pull", 5)
		if balance > center:
			balance -= mini(pull, balance - center)
		else:
			balance += mini(pull, center - balance)
	var forward: Array[bool] = [keys[0] == DeckDuelSide.FORWARD, keys[1] == DeckDuelSide.FORWARD]
	if forward[0] != forward[1]:
		player.advantage = forward[0]
		enemy.advantage = forward[1]
	effects.append({"side": "both", "source": "rule", "name": "", "effect": &"standoff"})


static func _name(index: int) -> String:
	return "player" if index == 0 else "enemy"


static func _tag(
	side: String, source: String, source_name: String, effect: StringName
) -> Dictionary:
	return {"side": side, "source": source, "name": source_name, "effect": effect}


static func _secret(index: int, side: DeckDuelSide, effect: StringName) -> Dictionary:
	return _tag(_name(index), "secret", str(side.unlocked(&"secret").get("name", "")), effect)
