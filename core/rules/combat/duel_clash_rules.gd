# DEC-DUEL-CARDS 重做稿（docs/design/duel-cards.md §1–§5、§11）：暗牌交锋的纯规则。
# 一次交锋：付气 → 作废、掉包、偷牌、推演 → 技巧 → 守招 → 攻招（先手方先结算）→ 交锋格挡作废。
# 全部整数运算；随机只经传入的单挑随机流。
class_name DuelClashRules
extends RefCounted


## 一次交锋的结算记录（流程转成事件给表现层）。
class Clash:
	extends RefCounted
	## 双方扣下的牌与动过手脚后实际结算的牌（[0] 玩家方 a、[1] 对手方 b）。
	var picked: Array[StringName] = [DuelClashCatalog.PASS, DuelClashCatalog.PASS]
	var final: Array[StringName] = [DuelClashCatalog.PASS, DuelClashCatalog.PASS]
	## 偷来按自己数值打出的牌。
	var stolen: Array[StringName] = [DuelClashCatalog.PASS, DuelClashCatalog.PASS]
	## 推演是否猜中（按出推演的一方）。
	var predicted: Array[bool] = [false, false]
	## 本次交锋各自掉的血（含自伤、反击、反受）。
	var lost: Array[int] = [0, 0]
	## 结算时谁先出刀（0 为 a）。
	var lead: int = 0
	## §9.1 结算演出的逐条明细，按结算顺序：作废与掉包 → 技巧 → 守招 → 攻招 → 交锋格挡作废。
	var steps: Array[Dictionary] = []


## §4：按人物属性、名器、主角与 BOSS 表生成一方。gear_keys 为生效的名器键（普通对手传空，§6.2）。
static func build(
	catalog: DuelClashCatalog,
	fighter: DuelFighter,
	person_key: StringName,
	gear_keys: Array[StringName],
	boss_key: StringName = &""
) -> DuelClashSide:
	var side: DuelClashSide = DuelClashSide.new()
	side.person_key = person_key
	side.swordplay = fighter.swordplay
	side.level = fighter.battle_level
	side.family = fighter.family
	side.weapon = fighter.weapon
	side.armor = fighter.armor
	side.personality = catalog.personality_of(boss_key if boss_key != &"" else person_key)
	var div: int = catalog.int_param("strength_div")
	side.strength = clampi(
		IntOps.div_trunc(side.swordplay, div), 0, catalog.int_param("strength_max")
	)
	var boss: Dictionary = catalog.bosses.get(boss_key, {})
	var keys: Array[StringName] = gear_keys.duplicate()
	for key: StringName in boss.get("gear", []):
		keys.append(key)
	for key: StringName in keys:
		var entry: Dictionary = catalog.gear.get(key, {})
		if entry.is_empty():
			continue
		if entry.get("slot", &"") == &"weapon":
			side.family = entry.get("family", side.family)
			side.weapon = entry.get("value", side.weapon)
		side.merge_fx(entry)
	side.deck = deck_for(catalog, side.level, side.personality)
	var hero: Dictionary = catalog.heroes.get(person_key, {})
	if not hero.is_empty():
		side.deck.append_array(hero_cards(catalog, person_key, side.level))
		var hero_passive: Dictionary = hero.get("passive", {})
		side.merge_fx(hero_passive)
	for id: StringName in boss.get("cards", []):
		side.deck.append(id)
	var boss_passive: Dictionary = boss.get("passive", {})
	side.merge_fx(boss_passive)
	for id: StringName in side.fx.get("deck_extra", []):
		side.deck.append(id)
	return side


## §4：初始牌组，战斗等级每 deck_add_every 级按性格加一张（Q18 B 加牌，不换牌）。
static func deck_for(
	catalog: DuelClashCatalog, level: int, personality: StringName
) -> Array[StringName]:
	var result: Array[StringName] = catalog.base_deck.duplicate()
	var adds: Array = catalog.deck_adds.get(
		personality, catalog.deck_adds[DuelClashCatalog.BALANCED]
	)
	var count: int = IntOps.div_trunc(level, catalog.int_param("deck_add_every"))
	for index: int in mini(count, adds.size()):
		var id: StringName = adds[index]
		result.append(id)
	return result


## §11.3：主角在某战斗等级已解锁的专属卡。
static func hero_cards(
	catalog: DuelClashCatalog, person_key: StringName, level: int
) -> Array[StringName]:
	var result: Array[StringName] = []
	var hero: Dictionary = catalog.heroes.get(person_key, {})
	var cards: Array = hero.get("cards", [])
	var levels: Array = catalog.params["hero_unlock_levels"]
	for index: int in mini(cards.size(), levels.size()):
		var need: int = levels[index]
		if level >= need:
			var id: StringName = cards[index]
			result.append(id)
	return result


static func shuffle(cards: Array[StringName], rng: GameRng) -> void:
	for index: int in range(cards.size() - 1, 0, -1):
		var other: int = rng.roll(index + 1, &"duel.card.shuffle")
		var held: StringName = cards[index]
		cards[index] = cards[other]
		cards[other] = held


static func open(catalog: DuelClashCatalog, side: DuelClashSide, rng: GameRng) -> void:
	side.hp = catalog.int_param("max_hp")
	side.draw = side.deck.duplicate()
	shuffle(side.draw, rng)
	side.last_round = _passes(catalog)
	side.this_round = _passes(catalog)


static func _passes(catalog: DuelClashCatalog) -> Array[StringName]:
	var result: Array[StringName] = []
	result.resize(catalog.int_param("clashes"))
	result.fill(DuelClashCatalog.PASS)
	return result


static func draw_cards(side: DuelClashSide, count: int, rng: GameRng) -> void:
	for step: int in count:
		if side.draw.is_empty():
			if side.discard.is_empty():
				return
			side.draw = side.discard.duplicate()
			side.discard.clear()
			shuffle(side.draw, rng)
		side.hand.append(side.draw.pop_back())


## §1 回合开始：格挡清零（艾罗尔宝甲、骑士之盾除外）再加回合格挡，回满气，自伤，抽牌。
static func begin_round(catalog: DuelClashCatalog, side: DuelClashSide, rng: GameRng) -> void:
	if side.keep_block:
		side.keep_block = false
	elif not side.bool_fx("block_persist"):
		side.block = 0
	var round_block: int = side.int_fx("round_block")
	if round_block > 0:
		side.block += round_block
	else:
		side.block += IntOps.div_trunc(side.armor, catalog.int_param("armor_div"))
	side.energy = catalog.int_param("energy") + side.int_fx("energy_bonus")
	side.riposte = 0
	side.strength_temp = 0
	side.thorns_round = 0
	side.reveal = false
	side.predicted_hit = false
	side.negate_round = false
	side.lucky_used = false
	side.hp -= side.int_fx("self_damage")
	draw_cards(side, catalog.int_param("hand_size") + side.int_fx("draw_bonus"), rng)


## §1 回合结束：手牌进弃牌堆，破绽、虚弱各减 1 层。
static func end_round(catalog: DuelClashCatalog, side: DuelClashSide) -> void:
	side.discard.append_array(side.hand)
	side.hand.clear()
	side.weak = maxi(side.weak - 1, 0)
	side.vulnerable = maxi(side.vulnerable - 1, 0)
	side.last_round = side.this_round.duplicate()
	side.this_round = _passes(catalog)


static func cost_of(catalog: DuelClashCatalog, side: DuelClashSide, id: StringName) -> int:
	var costs: Dictionary = side.fx.get("card_cost", {})
	var cost: int = costs.get(id, catalog.card(id).get("cost", 0))
	return cost


static func hits_of(catalog: DuelClashCatalog, side: DuelClashSide, id: StringName) -> int:
	if id == DuelClashCatalog.PASS:
		return 0
	var counts: Dictionary = side.fx.get("card_hits", {})
	var hits: int = counts.get(id, catalog.card(id).get("hits", 0))
	return hits


## 手里这张牌现在能不能扣（气够）。
static func playable(catalog: DuelClashCatalog, side: DuelClashSide, id: StringName) -> bool:
	return not catalog.card(id).is_empty() and cost_of(catalog, side, id) <= side.energy


## §2 单段伤害 = (卡面 + 力量 + 武器值 ÷ 10 + 同系 3 + 名器加值) × 名器倍率 × 虚弱 × 对方破绽，逐步截断。
## first 为多段攻击的第一段（同系 +3 只加第一段，Q9）；foe_card 为对方本次实际出的牌。
static func hit_damage(
	catalog: DuelClashCatalog,
	attacker: DuelClashSide,
	defender: DuelClashSide,
	id: StringName,
	first: bool = true,
	foe_card: StringName = DuelClashCatalog.PASS
) -> int:
	var card: Dictionary = catalog.card(id)
	if card.get("from_block", false):
		return attacker.block + attacker.clash_block
	var base: int = card.get("damage", 0)
	var boosts: Dictionary = attacker.fx.get("card_damage_permille", {})
	var boost: int = boosts.get(id, 1000)
	base = IntOps.div_trunc(base * boost, 1000)
	var amount: int = (
		base
		+ attacker.strength
		+ attacker.strength_temp
		+ IntOps.div_trunc(attacker.weapon, catalog.int_param("weapon_div"))
		+ attacker.int_fx("attack_flat")
	)
	var move: int = card.get("move", -1)
	if first and move >= 0 and attacker.family == move + 1:
		amount += catalog.int_param("family_bonus")
	var permille: int = attacker.int_fx("attack_permille")
	if permille > 0:
		amount = IntOps.div_trunc(amount * permille, 1000)
	var below: int = attacker.int_fx("execute_below")
	if below > 0 and defender.hp * 100 < below * catalog.int_param("max_hp"):
		amount = IntOps.div_trunc(amount * attacker.int_fx("execute_permille"), 1000)
	if card.get("double_vs_guard", false) and catalog.kind_of(foe_card) == DuelClashCatalog.GUARD:
		amount *= 2
	if card.get("double_if_predicted", false) and attacker.predicted_hit:
		amount *= 2
	if attacker.blunted:
		amount = IntOps.div_trunc(amount, 2)
	if attacker.weak > 0:
		amount = IntOps.div_trunc(amount * catalog.int_param("weak_permille"), 1000)
	if defender.vulnerable > 0:
		amount = IntOps.div_trunc(amount * catalog.int_param("vulnerable_permille"), 1000)
	return maxi(amount, 0)


## 一次交锋。a 为玩家方、b 为对手方；card_a、card_b 为扣下的牌（PASS 为不出）。
static func resolve(
	catalog: DuelClashCatalog,
	a: DuelClashSide,
	b: DuelClashSide,
	card_a: StringName,
	card_b: StringName,
	rng: GameRng
) -> Clash:
	var clash: Clash = Clash.new()
	clash.picked = [card_a, card_b]
	a.index = 0
	b.index = 1
	var steps: Array[Dictionary] = clash.steps
	var hp_before: Array[int] = [a.hp, b.hp]
	_pay(catalog, a, card_a)
	_pay(catalog, b, card_b)
	for side: DuelClashSide in [a, b]:
		side.evade = false
		side.blunted = false
		side.double_active = side.double_pending
		side.double_pending = false
	# 作废、掉包、偷牌、推演在亮牌后、技巧之前生效，双方都按原来扣下的牌判。
	var on_b: Array = _intercept(catalog, a, b, card_a, card_b, rng, steps)
	var on_a: Array = _intercept(catalog, b, a, card_b, card_a, rng, steps)
	var final_a: StringName = on_a[0]
	var final_b: StringName = on_b[0]
	var stolen_a: StringName = on_b[1]
	var stolen_b: StringName = on_a[1]
	clash.final = [final_a, final_b]
	clash.stolen = [stolen_a, stolen_b]
	clash.predicted = [on_b[2], on_a[2]]
	var plays_a: Array[StringName] = _plays(final_a, stolen_a)
	var plays_b: Array[StringName] = _plays(final_b, stolen_b)
	for id: StringName in plays_a:
		_skill(catalog, a, b, id, final_b, rng, steps)
	for id: StringName in plays_b:
		_skill(catalog, b, a, id, final_a, rng, steps)
	for id: StringName in plays_a:
		_guard(catalog, a, b, id, final_b, rng, steps)
	for id: StringName in plays_b:
		_guard(catalog, b, a, id, final_a, rng, steps)
	# §1 先手权：先手方的攻招先结算，这一下把对方打倒的话，对方这一招不生效。
	var lead_b: bool = b.priority
	clash.lead = 1 if lead_b else 0
	var lead: DuelClashSide = b if lead_b else a
	var follow: DuelClashSide = a if lead_b else b
	for id: StringName in plays_b if lead_b else plays_a:
		_attack(catalog, lead, follow, id, final_a if lead_b else final_b, steps)
	if follow.hp > 0:
		for id: StringName in plays_a if lead_b else plays_b:
			_attack(catalog, follow, lead, id, final_b if lead_b else final_a, steps)
	for side: DuelClashSide in [a, b]:
		if side.clash_block > 0:
			var left: int = side.clash_block
			side.clash_block = 0
			_step(steps, &"end", side.index, &"", &"clash_block_void", side, left)
		side.riposte = 0
		var desperate: int = side.int_fx("desperate_strength")
		if (
			desperate > 0
			and not side.desperate_done
			and side.hp > 0
			and side.hp * 2 < catalog.int_param("max_hp")
		):
			side.desperate_done = true
			side.strength += desperate
			_step(steps, &"end", side.index, &"", &"strength", side, desperate)
	clash.lost = [hp_before[0] - a.hp, hp_before[1] - b.hp]
	return clash


## 记一条结算明细（§9.1）；目标的血量与两种格挡取这一步之后的值。
static func _step(
	steps: Array[Dictionary],
	phase: StringName,
	actor: int,
	card: StringName,
	effect: StringName,
	target: DuelClashSide,
	amount: int = 0,
	extra: Dictionary = {}
) -> void:
	var step: Dictionary = {
		"phase": phase,
		"actor": actor,
		"card": card,
		"effect": effect,
		"target": target.index,
		"amount": amount,
		"hp": target.hp,
		"block": target.block,
		"clash_block": target.clash_block,
	}
	step.merge(extra, true)
	steps.append(step)


static func _plays(own: StringName, stolen: StringName) -> Array[StringName]:
	var result: Array[StringName] = []
	for id: StringName in [own, stolen]:
		if id != DuelClashCatalog.PASS:
			result.append(id)
	return result


static func _pay(catalog: DuelClashCatalog, me: DuelClashSide, id: StringName) -> void:
	if id == DuelClashCatalog.PASS:
		return
	me.hand.erase(id)
	me.energy -= cost_of(catalog, me, id)
	if catalog.card(id).get("ult", false):
		me.exhausted.append(id)
	else:
		me.discard.append(id)


## me 对 foe 扣下的牌动手脚：返回 [foe 最终出的牌, me 偷来要结算的牌, me 的推演是否猜中]。对手已付的气一律不退。
static func _intercept(
	catalog: DuelClashCatalog,
	me: DuelClashSide,
	foe: DuelClashSide,
	mine: StringName,
	theirs: StringName,
	rng: GameRng,
	steps: Array[Dictionary]
) -> Array:
	var card: Dictionary = catalog.card(mine)
	var result: Array = [theirs, DuelClashCatalog.PASS, false]
	# 推演猜的是上一次交锋之后的这一次；不论是否被作废、掉包，都按原来扣下的牌判。
	if me.predict:
		me.predict = false
		if catalog.kind_of(theirs) == me.predict_kind:
			result[2] = true
			me.predicted_hit = true
			foe.blunted = true
			_step(steps, &"intercept", me.index, theirs, &"predict_hit", foe)
			if me.bool_fx("predict_refund"):
				me.energy += 1
				draw_cards(me, 1, rng)
				_step(steps, &"intercept", me.index, &"", &"draw", me, 1)
		else:
			_step(steps, &"intercept", me.index, theirs, &"predict_miss", foe)
	if theirs == DuelClashCatalog.PASS:
		return result
	if me.negate_round or card.get("negate_now", false):
		result[0] = DuelClashCatalog.PASS
		_step(steps, &"intercept", me.index, theirs, &"negate", foe)
	elif card.get("steal", false):
		result[0] = DuelClashCatalog.PASS
		result[1] = theirs
		_step(steps, &"intercept", me.index, theirs, &"steal", foe)
	elif card.get("swap", false) and not foe.hand.is_empty():
		# Q23 A：换下的牌留在弃牌堆、不退气；换上的牌从他手里随机取，不另付气。
		var pick: int = rng.roll(foe.hand.size(), &"duel.card.swap")
		var swapped: StringName = foe.hand[pick]
		foe.hand.remove_at(pick)
		foe.discard.append(swapped)
		result[0] = swapped
		_step(steps, &"intercept", me.index, swapped, &"swap", foe, 0, {"replaced": theirs})
	return result


static func _skill(
	catalog: DuelClashCatalog,
	me: DuelClashSide,
	foe: DuelClashSide,
	id: StringName,
	foe_id: StringName,
	rng: GameRng,
	steps: Array[Dictionary]
) -> void:
	var card: Dictionary = catalog.card(id)
	var draw: int = card.get("draw", 0)
	if draw > 0:
		draw_cards(me, draw, rng)
		_step(steps, &"skill", me.index, id, &"draw", me, draw)
	var temp: int = card.get("strength_round", 0)
	if temp > 0:
		me.strength_temp += temp
		_step(steps, &"skill", me.index, id, &"strength", me, temp)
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
		_step(steps, &"skill", me.index, id, &"plunder", foe, 1)
	if card["kind"] != DuelClashCatalog.SKILL:
		return
	var weak: int = card.get("weak", 0)
	if weak > 0:
		foe.weak += weak
		_step(steps, &"skill", me.index, id, &"weak", foe, weak)
	var extra: int = card.get("vulnerable_if_guard", 0)
	if extra > 0 and catalog.kind_of(foe_id) == DuelClashCatalog.GUARD:
		foe.vulnerable += extra
		_step(steps, &"skill", me.index, id, &"vulnerable", foe, extra)
	var strength: int = card.get("strength", 0)
	if strength > 0:
		me.strength += strength
		_step(steps, &"skill", me.index, id, &"strength", me, strength)


static func _guard(
	catalog: DuelClashCatalog,
	me: DuelClashSide,
	foe: DuelClashSide,
	id: StringName,
	foe_id: StringName,
	rng: GameRng,
	steps: Array[Dictionary]
) -> void:
	var card: Dictionary = catalog.card(id)
	var block: int = card.get("block", 0)
	# §11.3 推演猜中：那一招的伤害与格挡减半。
	if me.blunted:
		block = IntOps.div_trunc(block, 2)
	if card.get("block_keep", false):
		me.block += block
		me.keep_block = true
	else:
		me.clash_block += block
	if card.get("block_double", false):
		me.block = (me.block + me.clash_block) * 2
		me.clash_block = 0
	if block > 0 or card.get("block_double", false):
		_step(steps, &"guard", me.index, id, &"block", me, block)
	var thorns: int = card.get("thorns_round", 0)
	me.thorns_round += thorns
	var riposte: int = card.get("riposte", 0)
	me.riposte += riposte
	if card.get("evade", false):
		me.evade = true
		_step(steps, &"guard", me.index, id, &"evade", me)
		if hits_of(catalog, foe, foe_id) == 0:
			draw_cards(me, 1, rng)
			_step(steps, &"guard", me.index, id, &"draw", me, 1)


static func _attack(
	catalog: DuelClashCatalog,
	me: DuelClashSide,
	foe: DuelClashSide,
	id: StringName,
	foe_id: StringName,
	steps: Array[Dictionary]
) -> void:
	var hits: int = hits_of(catalog, me, id)
	if hits == 0:
		return
	if foe.evade:
		_step(steps, &"attack", me.index, id, &"miss", foe)
		return
	if me.double_active:
		hits *= 2
	var card: Dictionary = catalog.card(id)
	var pierce: bool = me.bool_fx("pierce") or card.get("pierce_card", false)
	var first: int = hit_damage(catalog, me, foe, id, true, foe_id)
	var rest: int = hit_damage(catalog, me, foe, id, false, foe_id)
	var max_hp: int = catalog.int_param("max_hp")
	for step: int in hits:
		var damage: int = first if step == 0 else rest
		if foe.int_fx("lucky") > 0 and not foe.lucky_used:
			foe.lucky_used = true
			damage = maxi(damage - foe.int_fx("lucky"), 0)
		var quick: int = 0
		var held: int = 0
		if not pierce:
			quick = mini(foe.clash_block, damage)
			foe.clash_block -= quick
			held = mini(foe.block, damage - quick)
			foe.block -= held
		var absorbed: int = quick + held
		var loss: int = damage - absorbed
		# 圣骑士甲：每段最多掉 cap 血，对谁都管（Q3 A）。
		var cap: int = foe.int_fx("hit_cap")
		if cap > 0:
			loss = mini(loss, cap)
		foe.hp -= loss
		var hit: Dictionary = {"clash_absorbed": quick, "round_absorbed": held, "lost": loss}
		_step(steps, &"attack", me.index, id, &"hit", foe, damage, hit)
		if foe.thorns_round > 0:
			me.hp -= foe.thorns_round
			var thorned: Dictionary = {"lost": foe.thorns_round}
			_step(steps, &"attack", foe.index, id, &"thorns", me, foe.thorns_round, thorned)
		if loss == 0 and damage > 0 and foe.riposte > 0:
			var countered: Dictionary = counter(me, foe.riposte)
			_step(steps, &"attack", foe.index, id, &"riposte", me, foe.riposte, countered)
		if loss > 0:
			var healed: int = mini(max_hp, me.hp + me.int_fx("lifesteal")) - me.hp
			if healed > 0:
				me.hp += healed
				_step(steps, &"attack", me.index, id, &"lifesteal", me, healed)
			var marked: int = me.int_fx("on_hit_vulnerable")
			if marked > 0:
				foe.vulnerable += marked
				_step(steps, &"attack", me.index, id, &"vulnerable", foe, marked)
	var weak_hit: int = card.get("weak_hit", 0)
	if weak_hit > 0:
		foe.weak += weak_hit
		_step(steps, &"attack", me.index, id, &"weak", foe, weak_hit)
	var vulnerable: int = card.get("vulnerable", 0)
	if vulnerable > 0:
		foe.vulnerable += vulnerable
		_step(steps, &"attack", me.index, id, &"vulnerable", foe, vulnerable)


## 化解反击：不吃力量与武器，照常先扣格挡。返回各格挡吸收量与实际掉血。
static func counter(target: DuelClashSide, amount: int) -> Dictionary:
	var quick: int = mini(target.clash_block, amount)
	target.clash_block -= quick
	var held: int = mini(target.block, amount - quick)
	target.block -= held
	var loss: int = amount - quick - held
	target.hp -= loss
	return {"clash_absorbed": quick, "round_absorbed": held, "lost": loss}
