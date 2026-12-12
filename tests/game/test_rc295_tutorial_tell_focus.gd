# 需求：单挑新手引导第 8 课“看动作猜招”（新手引导分镜-甲板读招.md）   验收：无（RC-295 回归）
# 出处：RC8 实测提示写“他横刀了，试试踹。”，高亮抬起的却是“刺”、“踹”仍压暗。
# 这一步不限出牌（allow 为空），手牌默认焦点落到第一张；改为点名“踹”并让焦点停在它上面。
extends GutTest


func _hint_step() -> Dictionary:
	var script: Dictionary = DeckDuelTutorial.load_script()
	for lesson: Variant in script["lessons"]:
		var lesson_dict: Dictionary = lesson
		for step: Variant in lesson_dict["steps"]:
			var step_dict: Dictionary = step
			if step_dict.get("bubble", "") == "ui:duel.tutorial.tell.hint":
				return step_dict
	return {}


func test_hint_step_points_at_kick() -> void:
	var step: Dictionary = _hint_step()
	assert_false(step.is_empty(), "找得到第 8 课提示那一步")
	var tutorial: HdDuelDeckTutorial = HdDuelDeckTutorial.new()
	tutorial.info = step
	assert_eq(tutorial.focus_key(), &"kick", "提示说踹，高亮与焦点也指向踹")
	tutorial.info = {"target": ["tell"]}
	assert_eq(tutorial.focus_key(), &"", "没点名牌时不改焦点")
	tutorial.free()


func test_hand_focus_prefers_named_card() -> void:
	var hand: HdDuelDeckHand = HdDuelDeckHand.new()
	add_child_autofree(hand)
	for key: StringName in [&"thrust", &"slash", &"kick"]:
		var card: HdDuelDeckCard = HdDuelDeckCard.new()
		card.key = key
		card.action = 0
		hand.items.append(card)
		hand.add_child(card)
	hand.focus_first(&"kick")
	assert_eq(hand.hover, 2, "焦点停在点名的踹")
	hand.focus_first()
	assert_eq(hand.hover, 0, "没点名时照旧停第一张")
