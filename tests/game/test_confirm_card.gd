# 验收：无（账册清单确认卡，用户 2026-11-04 选方向 A，界面新增）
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


func _loss(default_rows: int) -> ConfirmCardSpec:
	var items: Array[Array] = []
	for index: int in default_rows:
		items.append(["crew", TextRef.ui("confirm.crew"), TextRef.ui("confirm.people", [5])])
	return ConfirmCardSpec.make_loss("测试船", items)


func test_loss_card_defaults_to_no_and_swaps_the_gold_button() -> void:
	var ui: GameUi = host
	var spec: ConfirmCardSpec = _loss(6)
	var answer: Array = []
	var ask: Callable = func() -> void: answer.append(await ui.choose(spec))
	ask.call()
	await wait_process_frames(2)
	var view: ConfirmCardView = ui.confirm_card
	assert_true(view.visible)
	assert_eq(get_viewport().gui_get_focus_owner(), view._no, "不可逆操作默认选否")
	assert_gt(view._no.custom_minimum_size.x, view._yes.custom_minimum_size.x, "选中项是大金钮")
	view._yes.grab_focus()
	await wait_process_frames(1)
	assert_gt(view._yes.custom_minimum_size.x, view._no.custom_minimum_size.x, "金钮跟着焦点")
	await RealInput.press(self, view._yes)
	await wait_process_frames(2)
	assert_eq(answer.size(), 1)
	var choice: Choice = answer[0]
	assert_eq(choice.value, ConfirmCardSpec.YES)
	assert_false(view.visible)


func test_price_card_defaults_to_yes_and_cancels_as_before() -> void:
	var ui: GameUi = host
	var spec: ConfirmCardSpec = ConfirmCardSpec.make_price(
		TextRef.ui("confirm.repair"), 260, 500000
	)
	var answer: Array = []
	var ask: Callable = func() -> void: answer.append(await ui.choose(spec))
	ask.call()
	await wait_process_frames(2)
	assert_eq(get_viewport().gui_get_focus_owner(), ui.confirm_card._yes, "报价默认选是")
	ui.cancel()
	await wait_process_frames(2)
	var choice: Choice = answer[0]
	assert_true(choice.cancelled, "取消语义不变")


func test_notice_card_has_a_single_button() -> void:
	var ui: GameUi = host
	var spec: ConfirmCardSpec = ConfirmCardSpec.make_notice(
		TextRef.ui("confirm.crew"), TextRef.ui("confirm.repair"), 1, TextRef.ui("confirm.crew")
	)
	var ask: Callable = func() -> void: await ui.choose(spec)
	ask.call()
	await wait_process_frames(2)
	assert_false(is_instance_valid(ui.confirm_card._no))
	assert_true(ui.confirm_card.owns_hints())
	assert_false(str(ui.confirm_card._hints.items()).contains("选择"))
	await RealInput.press(self, ui.confirm_card._yes)
	await wait_process_frames(2)


## A3 通-04（定稿帧 04）：金额卡一行标题带金额，下一行付后现金，顶上红蜡封，两钮居中。
func test_amount_card_layout() -> void:
	var ui: GameUi = host
	var spec: ConfirmCardSpec = ConfirmCardSpec.make_price(TextRef.ui("confirm.tax"), 20000, 24580)
	var ask: Callable = func() -> void: await ui.choose(spec)
	ask.call()
	await wait_process_frames(3)
	var view: ConfirmCardView = ui.confirm_card
	assert_true(view.amount_card())
	assert_false(view.short_of_money())
	var title: Label = view.find_child("AmountTitle", true, false) as Label
	var after: Label = view.find_child("AmountAfter", true, false) as Label
	assert_not_null(title)
	assert_not_null(after)
	if title != null and after != null:
		assert_true(title.text.contains("20,000"), title.text)
		assert_eq(
			after.text,
			ui.label(TextRef.ui("confirm.after_pay", [DisplayFormat.purse(4580)])),
			"付后现金"
		)
	assert_true(view._seal.visible, "红蜡封")
	var seal: Rect2 = view._seal.get_global_rect()
	var card: Rect2 = view._panel.get_global_rect()
	assert_almost_eq(seal.get_center().x, card.get_center().x, 1.0, "蜡封居中")
	assert_true(seal.position.y < card.position.y, "蜡封压在卡片上沿")
	assert_false(view._yes.disabled)
	assert_eq(get_viewport().gui_get_focus_owner(), view._yes)
	ui.cancel()
	await wait_process_frames(2)


## 钱不够：“是”禁用、焦点落在“否”、挂“金币不够”纸签；按确认不作答。
func test_amount_card_short_of_money() -> void:
	var ui: GameUi = host
	var spec: ConfirmCardSpec = ConfirmCardSpec.make_price(TextRef.ui("confirm.tax"), 20000, 4580)
	var answer: Array = []
	var ask: Callable = func() -> void: answer.append(await ui.choose(spec))
	ask.call()
	await wait_process_frames(3)
	var view: ConfirmCardView = ui.confirm_card
	assert_true(view.short_of_money())
	assert_true(view._yes.disabled, "是禁用")
	assert_eq(get_viewport().gui_get_focus_owner(), view._no, "焦点在否")
	assert_not_null(view.find_child("HdTag", true, false), "金币不够纸签")
	var after: Label = view.find_child("AmountAfter", true, false) as Label
	if after != null:
		assert_eq(after.text, ui.label(TextRef.ui("confirm.funds", [DisplayFormat.purse(4580)])))
	await RealInput.press(self, view._no)
	await wait_process_frames(2)
	assert_eq(answer.size(), 1)
	var choice: Choice = answer[0]
	assert_eq(choice.value, ConfirmCardSpec.NO)


## 主导 11-20：居中确认卡在场的标志（港内压暗街景、收起城里门牌提示与指引签都看它）。
func test_centered_open_follows_card() -> void:
	var ui: GameUi = host
	var spec: ConfirmCardSpec = ConfirmCardSpec.question(TextRef.ui("confirm.ask"))
	var ask: Callable = func() -> void: await ui.choose(spec)
	ask.call()
	await wait_process_frames(2)
	assert_true(ConfirmCardView.centered_open, "卡在场")
	await RealInput.press(self, ui.confirm_card._yes)
	await wait_process_frames(2)
	assert_false(ConfirmCardView.centered_open, "卡收起")


## A2 城市对账②（主导 11-20）：只读委托卡，羊皮纸委托书居中，只有“关闭”，不挂外框火漆。
func test_commission_card_is_read_only_with_close() -> void:
	var ui: GameUi = host
	var rows: Array[Array] = [[TextRef.ui("task.label.port"), TextRef.ui("task.value.days", [5])]]
	var spec: ConfirmCardSpec = ConfirmCardSpec.commission(
		3, TextRef.ui("story.task_offer", [3]), rows, null
	)
	var answer: Array = []
	var ask: Callable = func() -> void: answer.append(await ui.choose(spec))
	ask.call()
	await wait_process_frames(2)
	var view: ConfirmCardView = ui.confirm_card
	assert_true(view.visible)
	assert_true(view.commission_card())
	assert_false(is_instance_valid(view._no), "只读卡没有“否”")
	assert_eq(view._yes.text, ui.label(TextRef.ui("task.card.close")))
	var card: Control = view.find_child("CommissionCard", true, false) as Control
	assert_not_null(card, "画的是委托书")
	assert_gt(card.custom_minimum_size.x, 0.0)
	assert_false(view._seal.visible, "委托书自带火漆，外框不挂")
	await RealInput.press(self, view._yes)
	await wait_process_frames(2)
	assert_eq(answer.size(), 1)
	assert_false(view.visible)


func test_facility_notice_owns_close_hints() -> void:
	host.facility_view.open_facility(HdMenuLayout.art, &"market", 0, "港口", "交易所", "", 1)
	var spec: ConfirmCardSpec = ConfirmCardSpec.make_notice(
		TextRef.ui("confirm.crew"), TextRef.ui("confirm.repair"), 1, null
	)
	var ask: Callable = func() -> void: await host.choose(spec)
	ask.call()
	await wait_process_frames(2)
	assert_true(host.confirm_card.owns_hints())
	assert_true(FacilityChrome.hints(host).is_empty())
	var hints: HdKeyHints = host.confirm_card._hints
	assert_true(hints.is_visible_in_tree())
	hints.set_device(&"keyboard")
	assert_string_contains(str(hints.items()), "收起")
	assert_string_contains(str(hints.items()), "返回")
	assert_false(str(hints.items()).contains("选择"))
	await RealInput.press(self, host.confirm_card._yes)
