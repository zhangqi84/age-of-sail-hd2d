# 验收：无（排查 RC-405 时发现的防御修复：确认卡重建时丢点击；不是 RC-405 现场的成因）
# 机制：鼠标按下与松开之间收到界面倍率通知（UiScale.announce），卡片重建换掉按钮实例，pressed 不发。
# 修后：倍率没变只重新摆位、不换按钮；倍率变了而按钮正按着，等松开再重建。议价卡与普通问句卡都测。
extends HdReleaseTest

var host: GameUi
var art: ArtResolver


func before_each() -> void:
	screen = Vector2i(1280, 720)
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


func _deal() -> ConfirmCardSpec:
	var spec: ConfirmCardSpec = ConfirmCardSpec.make_price(
		TextRef.ui("shipyard.deal.asking"), 1400, 15554
	)
	spec.layout = ConfirmCardSpec.LAYOUT_DEAL
	spec.title_text = "轻型三角帆船"
	spec.deal_sub = TextRef.ui("shipyard.deal.new", [30])
	spec.accept = TextRef.ui("shipyard.deal.accept")
	spec.haggle = TextRef.ui("shipyard.deal.haggle")
	spec.dismiss = TextRef.ui("shipyard.deal.dismiss")
	return spec


func _question() -> ConfirmCardSpec:
	return ConfirmCardSpec.question(TextRef.ui("common.confirm"))


## 按下 → （可选）announce（percent 非 0 时先改倍率）→ 松开；返回是否作答、按钮实例是否换了。
func _click_with_rebuild(spec: ConfirmCardSpec, rebuild: bool, percent: int = 0) -> Dictionary:
	var answer: Array = []
	var ui: GameUi = host
	var ask: Callable = func() -> void: answer.append(await ui.choose(spec))
	ask.call()
	await wait_process_frames(3)
	var view: ConfirmCardView = host.confirm_card
	var yes: Button = view._yes
	var viewport: Viewport = yes.get_viewport()
	var at: Vector2 = yes.get_global_rect().get_center()
	await RealInput.move(get_tree(), viewport, at)
	var down: InputEventMouseButton = InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.button_mask = MOUSE_BUTTON_MASK_LEFT
	down.position = at
	down.global_position = at
	viewport.push_input(down)
	await get_tree().process_frame
	if rebuild:
		if percent > 0:
			UiScale.configure(UiScale.device_factor, percent, Vector2(screen))
		UiScale.announce()
		await get_tree().process_frame
	var up: InputEventMouseButton = InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = at
	up.global_position = at
	viewport.push_input(up)
	await wait_process_frames(3)
	var replaced: bool = not is_instance_valid(yes) or view._yes != yes
	return {"answered": answer.size(), "replaced": replaced}


func test_deal_card_click_survives_without_rebuild() -> void:
	var result: Dictionary = await _click_with_rebuild(_deal(), false)
	gut.p("议价卡 无重建：%s" % result)
	var answered: int = result["answered"]
	assert_eq(answered, 1)


func test_deal_card_click_with_rebuild_between_press_and_release() -> void:
	var result: Dictionary = await _click_with_rebuild(_deal(), true)
	gut.p("议价卡 按下与松开之间收到倍率通知：%s" % result)
	var answered: int = result["answered"]
	assert_eq(answered, 1, "按下后收到倍率通知，松开仍应成交")
	var replaced: bool = result["replaced"]
	assert_false(replaced, "倍率没变不换按钮")


func test_question_card_click_with_rebuild_between_press_and_release() -> void:
	var result: Dictionary = await _click_with_rebuild(_question(), true)
	gut.p("问句卡 按下与松开之间收到倍率通知：%s" % result)
	var answered: int = result["answered"]
	assert_eq(answered, 1, "按下后收到倍率通知，松开仍应作答")


func test_deal_card_click_survives_real_scale_change_while_held() -> void:
	# 按着时倍率真的变了（改界面缩放 125%）：等松开、成交作答之后才重建。
	var result: Dictionary = await _click_with_rebuild(_deal(), true, 125)
	UiScale.configure(UiScale.device_factor, 100, Vector2(screen))
	gut.p("议价卡 按着时倍率变化：%s" % result)
	var answered: int = result["answered"]
	assert_eq(answered, 1, "按着时倍率变化，松开仍应成交")
