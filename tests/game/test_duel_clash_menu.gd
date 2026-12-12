# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 暗牌交锋的按钮菜单（共用件 DuelClashMenu，HD 单挑视图没挂面板时用它，应答也经它换算）：
# 手牌、过牌、推演四选一的选项与应答。C1 第二步从 test_classic_combat 挪来，改直接挂 CombatOverlay。
extends GutTest


func test_clash_menu_lists_hand_pass_and_predict_choices() -> void:
	var overlay: CombatOverlay = CombatOverlay.new()
	add_child_autofree(overlay)
	var spec: DuelClashSpec = DuelClashSpec.new()
	spec.hand = [&"thrust", &"slash", &"parry"]
	spec.playable = [true, false, true]
	spec.damage_first = [19, 9, 0]
	spec.hits = [1, 2, 0]
	spec.blocks = [0, 0, 6]
	spec.round_number = 3
	spec.energy = 2
	DuelClashMenu.fill(overlay, spec)
	var texts: Array[String] = []
	var disabled: Array[bool] = []
	for button: Button in overlay.buttons:
		texts.append(button.text)
		disabled.append(button.disabled)
	assert_eq(
		texts,
		(
			[
				"ui:duel.card.thrust.name 19",
				"ui:duel.card.slash.name 9×2",
				"ui:duel.card.parry.name ui:duel.state.block6",
				"ui:duel.button.pass",
			]
			as Array[String]
		)
	)
	assert_eq(disabled, [false, true, false, false] as Array[bool])
	assert_eq(overlay.status.text, "ui:duel.hud.round\u3000ui:duel.hud.energy 2")
	spec.asking = DuelClashSpec.ASK_PREDICT
	DuelClashMenu.fill(overlay, spec)
	texts.clear()
	for button: Button in overlay.buttons:
		texts.append(button.text)
	assert_eq(
		texts,
		(
			[
				"ui:duel.predict.attack",
				"ui:duel.predict.guard",
				"ui:duel.predict.skill",
				"ui:duel.predict.pass",
				"ui:common.cancel",
			]
			as Array[String]
		)
	)
	var play: DuelCommand = DuelClashMenu.answer(DuelClashSpec.PLAY, 2)
	assert_eq([play.action, play.value, play.cancelled], [DuelClashSpec.PLAY, 2, false])
	assert_true(DuelClashMenu.answer(&"cancel", 0).cancelled)
	assert_null(DuelClashMenu.answer(&"choice", 0))
