# DEC-DUEL-CARDS 重做稿 §6.1：对手出牌。给每张能出的牌（含不出）打分，best_percent 取最高分，其余按正分加权随机。
# 分数以 1/100 分计、概率以 % 计，全部整数（P3）；随机只经单挑随机流 duel.ai。
# 对手不读玩家的起手动作（玩家不做）；只有“先看后出”时按看到的牌打分。
class_name DuelClashAi
extends RefCounted


## 返回本次交锋扣下的牌（PASS 为不出）。knows 为真时 known 是对方已扣下的牌。
static func choose(
	catalog: DuelClashCatalog,
	me: DuelClashSide,
	foe: DuelClashSide,
	clash: int,
	round_number: int,
	rng: GameRng,
	knows: bool = false,
	known: StringName = DuelClashCatalog.PASS
) -> StringName:
	var options: Array[StringName] = [DuelClashCatalog.PASS]
	for id: StringName in me.hand:
		if DuelClashRules.playable(catalog, me, id) and not options.has(id):
			options.append(id)
	if options.size() == 1:
		return DuelClashCatalog.PASS
	var scores: Array[int] = []
	var best: int = 0
	for index: int in options.size():
		var id: StringName = options[index]
		var value: int = score(catalog, me, foe, id, clash, round_number, knows, known)
		if id != DuelClashCatalog.PASS and clash < me.last_round.size():
			if me.last_round[clash] == id:
				value = IntOps.div_trunc(value * catalog.ai_param("repeat_permille"), 1000)
		scores.append(value)
		if value > scores[best]:
			best = index
	if rng.roll(100, &"duel.ai") < catalog.ai_param("best_percent"):
		return options[best]
	var total: int = 0
	for value: int in scores:
		total += maxi(value, 0)
	if total <= 0:
		return options[best]
	var pick: int = rng.roll(total, &"duel.ai")
	for index: int in options.size():
		pick -= maxi(scores[index], 0)
		if pick < 0:
			return options[index]
	return options[best]


## §6.1 打分：预计造成的伤害、预计挡下的伤害、状态与成长的估值；血少多守，对方叠了力量就佯攻。
static func score(
	catalog: DuelClashCatalog,
	me: DuelClashSide,
	foe: DuelClashSide,
	id: StringName,
	clash: int,
	round_number: int,
	knows: bool = false,
	known: StringName = DuelClashCatalog.PASS
) -> int:
	var clashes_left: int = catalog.int_param("clashes") - clash
	if id == DuelClashCatalog.PASS:
		return catalog.ai_param("pass_value") if me.energy <= clashes_left - 1 else 0
	var card: Dictionary = catalog.card(id)
	var probe: StringName = catalog.ai["probe_card"]
	# 对方本次出攻招的估计（%）：有气、有手牌就按 attack_guess_percent。
	var p_attack: int = (
		catalog.ai_param("attack_guess_percent")
		if foe.energy > 0 and not foe.hand.is_empty()
		else 0
	)
	var foe_hit: int = DuelClashRules.hit_damage(catalog, foe, me, probe)
	if knows:
		var known_hits: int = DuelClashRules.hits_of(catalog, foe, known)
		p_attack = 100 if known_hits > 0 else 0
		if known_hits > 0:
			foe_hit = DuelClashRules.hit_damage(catalog, foe, me, known) * known_hits
	# expected：本次交锋预计挨的伤害（1/100 分）。
	var expected: int = p_attack * foe_hit
	var need: int = maxi(expected - me.block * 100, 0)
	var defend: int = 1000
	if me.hp * 100 < catalog.ai_param("low_hp_percent") * catalog.int_param("max_hp"):
		defend = catalog.ai_param("low_hp_defend_permille")
	if me.personality == DuelClashCatalog.DEFENSIVE:
		defend = IntOps.div_trunc(defend * catalog.ai_param("personality_permille"), 1000)
	var offend: int = 1000
	if me.personality == DuelClashCatalog.AGGRESSIVE:
		offend = catalog.ai_param("personality_permille")
	var later: int = clashes_left - 1
	var value: int = 0
	var hits: int = DuelClashRules.hits_of(catalog, me, id)
	if hits > 0:
		var guess: StringName = known if knows else DuelClashCatalog.PASS
		var total: int = (
			DuelClashRules.hit_damage(catalog, me, foe, id, true, guess)
			+ DuelClashRules.hit_damage(catalog, me, foe, id, false, guess) * (hits - 1)
		)
		if me.double_active:
			total *= 2
		var piercing: bool = me.bool_fx("pierce") or card.get("pierce_card", false)
		var through: int = total if piercing else maxi(total - foe.block, 0)
		var dealt: int = (
			through * 100 + (total - through) * catalog.ai_param("blocked_share_percent")
		)
		dealt = IntOps.div_trunc(dealt * offend, 1000)
		# 防闪躲：对方可能出攻招时同样可能闪，按 guess_dodge_permille × 出攻概率折掉。
		var dodge: int = IntOps.div_trunc(catalog.ai_param("guess_dodge_permille") * p_attack, 10)
		value += IntOps.div_trunc(dealt * (1000 - dodge), 1000)
		if through >= foe.hp:
			value += catalog.ai_param("lethal_bonus")
		var vulnerable: int = card.get("vulnerable", 0)
		value += catalog.ai_param("vulnerable_each") * vulnerable
	var block: int = card.get("block", 0)
	if block > 0:
		value += IntOps.div_trunc(mini(block * 100, need) * defend, 1000)
	if card.get("evade", false):
		value += IntOps.div_trunc(expected * defend, 1000)
		value += IntOps.div_trunc((100 - p_attack) * catalog.ai_param("evade_idle"), 100)
	var weak: int = card.get("weak", 0)
	if weak > 0:
		value += (
			catalog.ai_param("feint_base")
			+ (
				catalog.ai_param("feint_per_strength")
				* mini(foe.strength, catalog.ai_param("feint_strength_cap"))
			)
		)
	var strength: int = card.get("strength", 0)
	value += (
		strength
		* catalog.ai_param("strength_each")
		* maxi(catalog.ai_param("strength_early") - round_number, 1)
	)
	var draw: int = card.get("draw", 0)
	value += catalog.ai_param("draw_each") * draw
	var temp: int = card.get("strength_round", 0)
	value += temp * catalog.ai_param("strength_round_each") * later
	if card.get("reveal_round", false):
		value += catalog.ai_param("reveal_each") * later
	if card.get("negate_now", false):
		value += expected + catalog.ai_param("negate_now_bonus")
	if card.get("swap", false):
		value += IntOps.div_trunc(expected * catalog.ai_param("swap_permille"), 1000)
	if card.get("steal", false):
		value += (
			IntOps.div_trunc(expected * catalog.ai_param("steal_permille"), 1000)
			+ catalog.ai_param("steal_bonus")
		)
	if card.get("predict", false) and later > 0:
		value += (
			IntOps.div_trunc(foe_hit * 100 * catalog.ai_param("predict_permille"), 1000)
			+ catalog.ai_param("predict_bonus")
		)
	if card.get("negate_round", false):
		value += IntOps.div_trunc(
			later * foe_hit * 100 * catalog.ai_param("negate_round_permille"), 1000
		)
	if card.get("block_keep", false):
		value += catalog.ai_param("block_keep_bonus")
	if card.get("block_double", false):
		value += (
			IntOps.div_trunc(mini(me.block * 100, need) * defend, 1000)
			+ catalog.ai_param("block_double_bonus")
		)
	var thorns: int = card.get("thorns_round", 0)
	value += thorns * p_attack * clashes_left
	if card.get("double_next", false) and later > 0:
		value += catalog.ai_param("double_next_bonus")
	if card.get("steal_hand", false):
		value += catalog.ai_param("steal_hand_bonus")
	# 多花的气本可多出一张牌。
	var extra: int = DuelClashRules.cost_of(catalog, me, id) - 1
	return value - catalog.ai_param("extra_cost_penalty") * extra
