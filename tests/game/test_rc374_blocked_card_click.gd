# 需求：只用鼠标能玩通（用户 10-26）；海战单挑卡第 14 帧   验收：无（RC-374 回归）
# 出处：RC16 海战决斗选“是”后没见说明卡就战败；人数门没过的说明卡点一下就收，点“是”时连点会把它点没。
# 用户 11-24 定：说明卡不再自动收起，要点一下（或确认键）才继续接舷；亮出 SETTLE_MSEC 之内的点击不算，免得连点吃掉。
extends GutTest


func _press() -> InputEventMouseButton:
	var press: InputEventMouseButton = InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	return press


func test_double_click_does_not_eat_blocked_card() -> void:
	var view: HdDuelChallengeView = HdDuelChallengeView.new()
	add_child_autofree(view)
	var card: DuelChallengeCard = DuelChallengeCard.new()
	card.kind = DuelChallengeCard.BLOCKED
	view._spec = card
	view.show()
	view._shown_msec = Time.get_ticks_msec()
	view._clicked(_press())
	assert_true(view.visible, "刚亮出就点，说明卡还在")
	assert_false(view.closable())
	view._shown_msec = Time.get_ticks_msec() - HdDuelChallengeView.SETTLE_MSEC
	assert_true(view.closable(), "看过一会儿后可以点掉")


func test_question_card_never_closes_by_click() -> void:
	var view: HdDuelChallengeView = HdDuelChallengeView.new()
	add_child_autofree(view)
	view._spec = DuelChallengeCard.new()
	view.show()
	view._shown_msec = Time.get_ticks_msec() - 5000
	assert_false(view.closable(), "问句卡要点按钮")


func test_blocked_card_waits_for_input() -> void:
	var view: HdDuelChallengeView = HdDuelChallengeView.new()
	add_child_autofree(view)
	var card: DuelChallengeCard = DuelChallengeCard.new()
	card.kind = DuelChallengeCard.BLOCKED
	view._spec = card
	view.show()
	view._shown_msec = Time.get_ticks_msec()
	await wait_seconds(2.0)
	assert_true(view.visible, "不点就一直等，不自动收起")
