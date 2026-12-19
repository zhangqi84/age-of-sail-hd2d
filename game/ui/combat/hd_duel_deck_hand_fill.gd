# 需求：单挑甲板读招（用户 2026-11-09 定 v3）
# 牌桌手牌的组装：同名叠成一张标 ×N（按内容表 hand_order），够不着的灰显；进步、退步、奥义、特技做成圆钮。
# 从 HdDuelDeckBoard 拆出（RC-096 时文件超 1000 行），逻辑不变。
class_name HdDuelDeckHandFill
extends RefCounted


## 返回 [手牌 Array[HdDuelDeckCard], 圆钮 Array[HdDuelDeckRound]]；stuck 为背靠船舷（后退钮灰显）。
static func build(
	spec: DeckDuelSpec, catalog: DeckDuelCatalog, tutorial: HdDuelDeckTutorial, stuck: bool
) -> Array:
	var counts: Dictionary[StringName, int] = {}
	var order: Array[StringName] = []
	for key: StringName in spec.hand:
		if not counts.has(key):
			order.append(key)
		counts[key] = counts.get(key, 0) + 1
	# 专属牌排在最右（B 方案 12b、13b）。
	if DeckDuelSide.EXCLUSIVE in order:
		order.erase(DeckDuelSide.EXCLUSIVE)
		order.append(DeckDuelSide.EXCLUSIVE)
	var cards: Array[HdDuelDeckCard] = []
	var attack_count: int = 0
	var far_attacks: int = 0
	for key: StringName in order:
		var row: Dictionary = spec.cards.get(key, catalog.card(key))
		var card: HdDuelDeckCard = HdDuelDeckCard.new()
		card.key = key
		card.action = spec.actions.find(key)
		card.locked = card.action < 0 or not tutorial.allows(key)
		card.lock_dim = tutorial.lock_dim()
		card.far = HdDuelDeckDetail.is_far(row, spec.distance)
		if DeckDuelRules.kind(row) == DeckDuelRules.ATTACK:
			attack_count += 1
			if card.far:
				far_attacks += 1
		card.special = key == DeckDuelSide.EXCLUSIVE or DeckDuelSide.flag(row, "boosted")
		card.dress(key, row, catalog)
		var note: String = catalog.say("ui", "unreachable") if card.far else ""
		card.show_face(
			str(row.get("name", key)), HdDuelDeckDetail.stats(catalog, row), counts[key], note
		)
		cards.append(card)
	var suggest_forward: bool = (
		spec.distance > 1 and attack_count > 0 and far_attacks == attack_count
	)
	var discs: Array[HdDuelDeckRound] = []
	for index: int in spec.actions.size():
		var key: StringName = spec.actions[index]
		if counts.has(key):
			continue
		var row: Dictionary = spec.cards.get(key, {})
		# 奥义钮只写“奥义”，奥义名看详情卡（B 方案 13b）。
		var label: String = str(row.get("name", key))
		if key == DeckDuelSide.ULTIMATE:
			label = catalog.say("ui", "ultimate_short")
		var disc: HdDuelDeckRound = HdDuelDeckRound.new(label, 22.0)
		disc.action = index
		disc.locked = not tutorial.allows(key)
		disc.ultimate = key == DeckDuelSide.ULTIMATE
		disc.suggest = suggest_forward and key == DeckDuelSide.FORWARD
		disc.set_meta(&"spot", key)
		discs.append(disc)
	if stuck:
		# 背靠船舷：后退钮保留、灰显，悬停写原因（B 方案 12b）。
		var back: HdDuelDeckRound = HdDuelDeckRound.new(catalog.card_name(DeckDuelSide.BACK), 22.0)
		back.locked = true
		back.set_meta(&"spot", DeckDuelSide.BACK)
		discs.append(back)
	if spec.skill_active != &"" and spec.skill_uses > 0 and spec.revealed.is_empty():
		var skill: HdDuelDeckRound = HdDuelDeckRound.new(spec.skill_name, 22.0)
		skill.set_meta(&"spot", &"skill")
		discs.append(skill)
	return [cards, discs]
