# 需求：REQ-M13-PRESENT   验收：无（RC-367 外海开船掉帧）
# 开船时玩家舰队的屏幕框逐帧在动：菜单、对白框不在场时只记值不重排，打开时位置与逐次重排时一致。
extends GutTest


func test_gate_skips_hidden_and_small_moves() -> void:
	var panel: Control = Control.new()
	add_child_autofree(panel)
	panel.hide()
	var base: Rect2 = Rect2(400, 100, 32, 32)
	assert_false(AvoidRectGate.due(panel, base), "不在场只记值")
	assert_false(AvoidRectGate.due(panel, Rect2(500, 100, 32, 32)))
	panel.show()
	assert_false(AvoidRectGate.due(panel, Rect2(502, 100, 32, 32)), "差两像素不重排")
	assert_false(AvoidRectGate.due(panel, Rect2(503, 100, 32, 32)), "与排版用的框比，不累计漂移")
	assert_true(AvoidRectGate.due(panel, Rect2(505, 100, 32, 32)))
	assert_true(AvoidRectGate.due(panel, Rect2()), "框没了要重排")
	assert_true(AvoidRectGate.due(panel, Rect2(0, 0, 2, 2)), "框出现要重排")


func test_confirm_opens_at_same_place_as_relayout_every_move() -> void:
	var quiet: GameUi = _host()
	var eager: GameUi = _host()
	for step: int in 12:
		var ship: Rect2 = Rect2(Vector2(340 + step * 9.3, 90.0 + step * 2.7), Vector2(48, 40))
		quiet.set_avoid_rect(ship)
		eager.avoid_rect = ship
		eager._layout()
	_confirm(quiet)
	_confirm(eager)
	await wait_process_frames(3)
	assert_true(quiet._panel.visible)
	assert_eq(quiet._panel.get_rect(), eager._panel.get_rect())


func test_text_box_opens_at_same_place_as_relayout_every_move() -> void:
	var quiet: GameTextBox = _box()
	var eager: GameTextBox = _box()
	var view: Vector2 = get_viewport().get_visible_rect().size
	for step: int in 12:
		var ship: Rect2 = Rect2(
			view * Vector2(0.4, 0.6) + Vector2(step * 9.3, step), Vector2(48, 40)
		)
		quiet.set_avoid_rect(ship)
		eager.avoid_rect = ship
		eager._layout()
	_say(quiet)
	_say(eager)
	await wait_process_frames(3)
	assert_true(quiet._panel.visible)
	assert_eq(quiet._panel.get_rect(), eager._panel.get_rect())
	var far: Rect2 = Rect2(quiet._panel.get_rect().get_center(), Vector2(60, 50))
	quiet.set_avoid_rect(far)
	eager.avoid_rect = far
	eager._layout()
	await wait_process_frames(2)
	assert_eq(quiet._panel.get_rect(), eager._panel.get_rect(), "在场时船挪远照常重排")


func _host() -> GameUi:
	var host: GameUi = GameUi.new()
	host.text_service = TextService.new()
	add_child_autofree(host)
	return host


func _box() -> GameTextBox:
	var box: GameTextBox = GameTextBox.new()
	add_child_autofree(box)
	box.set_process(false)
	return box


func _confirm(host: GameUi) -> void:
	await host.confirm(TextRef.ui("synthetic.confirm"))


func _say(box: GameTextBox) -> void:
	var text: FormattedText = FormattedText.new()
	text.text = "合成海上提示"
	await box.present(text)
