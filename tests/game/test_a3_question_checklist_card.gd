# 验收：无（A3 ②b 纯问句卡与清单确认卡，定稿帧 14 与线 7 海上确认卡用，界面新增）
extends HdReleaseTest

var host: GameUi
var art: ArtResolver


func before_each() -> void:
	screen = Vector2i(1920, 1080)
	await super.before_each()
	GameInputActions.register()
	art = HdMenuLayout.art
	HdMenuLayout.art = ArtResolver.new()
	host = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")


func after_each() -> void:
	if host.active:
		host.release_for_quit()
	HdMenuLayout.art = art
	await get_tree().process_frame
	await super.after_each()


func _open(spec: ConfirmCardSpec, answer: Array) -> ConfirmCardView:
	var ui: GameUi = host
	var ask: Callable = func() -> void: answer.append(await ui.choose(spec))
	ask.call()
	await wait_process_frames(2)
	return ui.confirm_card


func test_question_card_puts_the_question_in_the_card_and_answers_yes() -> void:
	var spec: ConfirmCardSpec = ConfirmCardSpec.question(TextRef.ui("confirm.ask"))
	var answer: Array = []
	var view: ConfirmCardView = await _open(spec, answer)
	assert_true(view.visible)
	var question: Label = view.find_child("Question", true, false)
	assert_not_null(question, "问句写在卡里")
	assert_eq(question.text, host.label(TextRef.ui("confirm.ask")))
	assert_null(view.find_child("Note", true, false), "纯问句卡不带副行（用户 11-12：不写后果说明）")
	assert_null(view.find_child("Badge", true, false), "没给圆章就不留空位")
	assert_eq(question.horizontal_alignment, HORIZONTAL_ALIGNMENT_CENTER)
	assert_eq(get_viewport().gui_get_focus_owner(), view._yes, "纯问句默认选是")
	var footer: HBoxContainer = view._yes.get_parent()
	assert_eq(footer.alignment, BoxContainer.ALIGNMENT_CENTER, "两钮居中")
	for child: Node in footer.get_children():
		assert_true(child is Button, "按钮行不再重复问句")
	await RealInput.press(self, view._yes)
	await wait_process_frames(2)
	var choice: Choice = answer[0]
	assert_eq(choice.value, ConfirmCardSpec.YES)


func test_question_card_badge_from_art_id_and_no_button() -> void:
	var spec: ConfirmCardSpec = ConfirmCardSpec.question(
		TextRef.ui("confirm.ask"), &"commission.seal.story"
	)
	var answer: Array = []
	var view: ConfirmCardView = await _open(spec, answer)
	var badge: Control = view.find_child("Badge", true, false)
	assert_not_null(badge, "给了美术 id 就放图标")
	assert_true(badge is TextureRect, "物品图标不带圆框（A2 海上 17）")
	assert_true(view._seal.visible, "纯问句卡顶上挂红蜡封（A2 海上 14、17）")
	var question: Label = view.find_child("Question", true, false)
	assert_eq(question.horizontal_alignment, HORIZONTAL_ALIGNMENT_LEFT, "有圆章时问句靠左")
	await RealInput.press(self, view._no)
	await wait_process_frames(2)
	var choice: Choice = answer[0]
	assert_eq(choice.value, ConfirmCardSpec.NO)


func test_question_card_cancel_is_cancelled() -> void:
	var spec: ConfirmCardSpec = ConfirmCardSpec.question(TextRef.ui("confirm.ask"))
	var answer: Array = []
	await _open(spec, answer)
	host.cancel()
	await wait_process_frames(2)
	var choice: Choice = answer[0]
	assert_true(choice.cancelled, "取消与否同为不做")


func _rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	rows.append(ConfirmCardSpec.check(ConfirmCardSpec.MARK_FAIL, TextRef.ui("confirm.crew")))
	rows.append(ConfirmCardSpec.check(ConfirmCardSpec.MARK_OK, TextRef.ui("confirm.repair")))
	rows.append(ConfirmCardSpec.check(ConfirmCardSpec.MARK_NONE, TextRef.ui("confirm.ask")))
	return rows


func test_blocked_checklist_disables_yes_and_marks_failures_red() -> void:
	var spec: ConfirmCardSpec = ConfirmCardSpec.checklist(
		TextRef.ui("confirm.crew"), _rows(), TextRef.ui("confirm.ask"), true
	)
	var answer: Array = []
	var view: ConfirmCardView = await _open(spec, answer)
	assert_true(view.checklist_card())
	assert_not_null(view.find_child("ChecklistTitle", true, false))
	assert_not_null(view.find_child("ChecklistAsk", true, false), "问句居中写在清单下")
	var checks: Array[Node] = view.find_children("Check*", "HBoxContainer", true, false)
	assert_eq(checks.size(), 3)
	var fail: Label = checks[0].get_child(1)
	var ok: Label = checks[1].get_child(1)
	assert_eq(fail.get_theme_color(&"font_color"), ConfirmCardView.SHORT_INK, "红叉行红字")
	assert_eq(ok.get_theme_color(&"font_color"), ParchmentSkin.INK)
	var fail_icon: TextureRect = checks[0].get_child(0)
	var ok_icon: TextureRect = checks[1].get_child(0)
	# D5 勾叉：ui:hd2d.check.ok/fail 切图在时用自带颜色的图、不染色；未入库时退回单色线条
	# icon.check.* 按行染色（main 与 main＋本地美术两棵树都要过，主导 11-21 RC15）。
	if HdWidgets.has_cut(view._art, "check.fail"):
		assert_not_null(fail_icon.texture, "红叉用自带颜色的切图")
		assert_eq(fail_icon.modulate, Color.WHITE, "有切图不染色")
	else:
		assert_eq(fail_icon.modulate, ConfirmCardView.SHORT_INK, "无切图红叉染红")
	if HdWidgets.has_cut(view._art, "check.ok"):
		assert_not_null(ok_icon.texture, "对勾用自带颜色的切图")
		assert_eq(ok_icon.modulate, Color.WHITE, "有切图不染色")
	else:
		assert_eq(ok_icon.modulate, ConfirmCardView.CHECK_INK, "无切图对勾染绿")
	var none_icon: TextureRect = checks[2].get_child(0)
	assert_null(none_icon.texture, "后果列不带勾叉")
	assert_true(view._yes.disabled, "不能出航时“是”禁用")
	assert_eq(get_viewport().gui_get_focus_owner(), view._no, "焦点落在“否”")
	assert_true(view._seal.visible or HdMenuLayout.art == null, "清单卡顶上有火漆")
	await RealInput.press(self, view._no)
	await wait_process_frames(2)
	var choice: Choice = answer[0]
	assert_eq(choice.value, ConfirmCardSpec.NO)


func test_open_checklist_keeps_yes_enabled() -> void:
	var spec: ConfirmCardSpec = ConfirmCardSpec.checklist(
		TextRef.ui("confirm.crew"), _rows(), TextRef.ui("confirm.ask")
	)
	var answer: Array = []
	var view: ConfirmCardView = await _open(spec, answer)
	assert_false(view._yes.disabled)
	assert_eq(get_viewport().gui_get_focus_owner(), view._yes)
	await RealInput.press(self, view._yes)
	await wait_process_frames(2)
	var choice: Choice = answer[0]
	assert_eq(choice.value, ConfirmCardSpec.YES)


func test_checklist_with_amount_draws_total_row() -> void:
	# A3 船-11（定稿帧 22）：清单行下一道细线，左“收购价”，右大字金额。
	var spec: ConfirmCardSpec = ConfirmCardSpec.checklist(
		TextRef.ui("shipyard.sell.title", ["圣若昂号"]), _rows(), null
	)
	spec.caption = TextRef.ui("shipyard.sell.price")
	spec.amount = 4200
	var answer: Array = []
	var view: ConfirmCardView = await _open(spec, answer)
	var total: Node = view.find_child("ChecklistTotal", true, false)
	assert_not_null(total, "清单卡底部有金额行")
	var amount: Label = view.find_child("ChecklistAmount", true, false) as Label
	assert_not_null(amount)
	if amount != null:
		assert_true(amount.text.begins_with("4,200"), amount.text)
	var plain: ConfirmCardSpec = ConfirmCardSpec.checklist(
		TextRef.ui("confirm.crew"), _rows(), TextRef.ui("confirm.ask")
	)
	host.cancel()
	await wait_process_frames(2)
	view = await _open(plain, answer)
	assert_null(view.find_child("ChecklistTotal", true, false), "不带金额的清单卡（码-03）不画")


func test_deal_card_has_three_buttons_no_seal_and_dismiss_cancels() -> void:
	# A3 船-05（定稿帧 23）：子面板区议价卡，不挂火漆；“算了”作答取消。
	var spec: ConfirmCardSpec = ConfirmCardSpec.make_price(
		TextRef.ui("shipyard.deal.asking"), 18000, 24580
	)
	spec.layout = ConfirmCardSpec.LAYOUT_DEAL
	spec.title_text = "卡拉克帆船"
	spec.deal_sub = TextRef.ui("shipyard.deal.new", [30])
	spec.accept = TextRef.ui("shipyard.deal.accept")
	spec.haggle = TextRef.ui("shipyard.deal.haggle")
	spec.dismiss = TextRef.ui("shipyard.deal.dismiss")
	var answer: Array = []
	var view: ConfirmCardView = await _open(spec, answer)
	assert_true(view.deal_card())
	assert_false(view._seal.visible, "子面板区金额卡不加火漆")
	assert_not_null(view.find_child("DealAsking", true, false))
	assert_eq(view._yes.text, host.label(TextRef.ui("shipyard.deal.accept")))
	assert_eq(view._no.text, host.label(TextRef.ui("shipyard.deal.haggle")))
	var dismiss: Button = view.find_child("DealDismiss", true, false) as Button
	assert_not_null(dismiss)
	if dismiss == null:
		return
	await RealInput.press(self, dismiss)
	await wait_process_frames(2)
	assert_eq(answer.size(), 1)
	var choice: Choice = answer[0]
	assert_true(choice.cancelled, "算了＝取消")
