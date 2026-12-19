# 验收：无（A3 ⑧ 改造舱室一屏，定稿帧 12，界面新增；规则层照原顺序问，界面按原顺序依次作答）
extends HdReleaseTest

var host: GameUi
var art: ArtResolver
var window_size: Vector2i


func before_each() -> void:
	await super.before_each()
	GameInputActions.register()
	window_size = get_window().size
	get_window().size = Vector2i(1280, 720)
	UiScale.configure(1.0, 100, Vector2(1280, 720))
	art = HdMenuLayout.art
	HdMenuLayout.art = ArtResolver.new()
	host = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")


func after_each() -> void:
	if host.active:
		host.release_for_quit()
	HdMenuLayout.art = art
	get_window().size = window_size
	await get_tree().process_frame
	await super.after_each()


## 炮 16 门、载货 = 450 − 两舱；改造费 3,200，现金 4,580。
func _spec(charge: bool = true) -> CabinSpec:
	var spec: CabinSpec = CabinSpec.make_cabins(TextRef.ui("shipyard.cabins.title"))
	spec.ship_name = TextRef.ui("common.yes")
	spec.crew_min = 15
	spec.crew_max = 90
	spec.gun_slots = 30
	spec.crew = 60
	spec.guns = 16
	spec.charge = charge
	spec.preview = func(crew: int, guns: int) -> Dictionary:
		return {
			"valid": true,
			"cargo_capacity": 450 - crew - guns,
			"overload": false,
			"guns_removed": maxi(0, 16 - guns),
			"fee": 3200 if charge else 0,
			"cash_after": 4580 - (3200 if charge else 0),
		}
	return spec


func _key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var key: InputEventKey = InputEventKey.new()
		key.keycode = code
		key.physical_keycode = code
		key.pressed = pressed
		Input.parse_input_event(key)
		await wait_process_frames(2)


func test_sliders_preview_cargo_removed_guns_and_fee() -> void:
	var ui: GameUi = host
	var spec: CabinSpec = _spec()
	var answer: Array = []
	var ask: Callable = func() -> void: answer.append(await ui.choose(spec))
	ask.call()
	await wait_process_frames(3)
	var view: CabinView = A3Screens.of(ui).cabins
	assert_true(view.visible)
	assert_eq(view.steppers()[0].value, 60, "预填当前值")
	assert_eq(view.cargo_text(), "374")
	assert_string_contains(view.fee_text(), "3,200")
	assert_eq(view.removed_tag().get_child_count(), 0, "不拆炮时没有纸签")
	await _key(KEY_DOWN)
	for step: int in 4:
		await _key(KEY_LEFT)
	assert_eq(view.steppers()[1].value, 12, "↓ 到炮舱，← 调小")
	assert_eq(view.cargo_text(), "378", "载货量即时算")
	assert_true(view.removed_tag().get_child_count() > 0, "要拆炮时挂纸签")
	await _key(KEY_ENTER)
	var choice: Choice = answer[0]
	assert_eq(choice.value, 60, "交回船员舱")
	assert_eq(choice.text, "12", "炮舱写在 text 里")


func test_new_order_hides_fee() -> void:
	var ui: GameUi = host
	var spec: CabinSpec = _spec(false)
	var ask: Callable = func() -> void: await ui.choose(spec)
	ask.call()
	await wait_process_frames(3)
	assert_eq(A3Screens.of(ui).cabins.fee_text(), "", "新船下单不收费，不写费用行")


func test_relay_answers_in_original_order() -> void:
	var relay: CabinRelay = CabinRelay.new(_spec())
	var ui: GameUi = host
	var results: Array = []
	var first: Callable = func() -> void:
		results.append(await relay.answer(&"confirm", TextRef.ui("shipyard.confirm", [274]), ui))
	first.call()
	await wait_process_frames(3)
	var view: CabinView = A3Screens.of(ui).cabins
	view.steppers()[0].set_value(50)
	view.steppers()[1].set_value(10)
	await RealInput.press(self, view.ok_button())
	await wait_process_frames(2)
	var fee: Choice = results[0]
	assert_eq(fee.value, 1, "报价确认答“是”")
	var crew: Choice = await relay.answer(&"number", TextRef.ui("shipyard.crew_capacity"), ui)
	assert_eq(crew.value, 50)
	var guns: Choice = await relay.answer(&"number", TextRef.ui("shipyard.gun_capacity"), ui)
	assert_eq(guns.value, 10)
	var note: Choice = await relay.answer(&"text", TextRef.ui("shipyard.guns_removed", [6]), ui)
	assert_not_null(note, "拆炮说明不再单独一框")
	var last: Choice = await relay.answer(&"confirm", TextRef.ui("shipyard.confirm", [260]), ui)
	assert_eq(last.value, 1, "最后确认答“是”")
	assert_true(relay.done)


func test_relay_cancel_is_no_and_unrelated_question_yields() -> void:
	var relay: CabinRelay = CabinRelay.new(_spec())
	var ui: GameUi = host
	var results: Array = []
	var first: Callable = func() -> void:
		results.append(await relay.answer(&"confirm", TextRef.ui("shipyard.confirm", [274]), ui))
	first.call()
	await wait_process_frames(3)
	ui.cancel()
	await wait_process_frames(2)
	var fee: Choice = results[0]
	assert_eq(fee.value, 0, "取消即报价确认答“否”")
	assert_true(relay.done)
	var other: CabinRelay = CabinRelay.new(_spec())
	var unrelated: Choice = await other.answer(&"text", TextRef.ui("shipyard.message", [20]), ui)
	assert_null(unrelated, "不在这串里的问话照常问")
	assert_true(other.done)


## 门槛专项（只用鼠标通关）：点步进器“−”“＋”再点“确认”。
func test_mouse_steps_both_cabins_and_confirms() -> void:
	var ui: GameUi = host
	var spec: CabinSpec = _spec()
	var answer: Array = []
	var ask: Callable = func() -> void: answer.append(await ui.choose(spec))
	ask.call()
	await wait_process_frames(3)
	var view: CabinView = A3Screens.of(ui).cabins
	var crew: HdStepper = view.steppers()[0]
	var guns: HdStepper = view.steppers()[1]
	assert_true(await RealInput.click_control(get_tree(), crew.plus), "点得到船员舱“＋”")
	assert_eq(crew.value, 61)
	assert_true(await RealInput.click_control(get_tree(), guns.minus), "点得到炮舱“−”")
	assert_eq(guns.value, 15)
	assert_true(await RealInput.click_control(get_tree(), view.ok_button()), "点得到“确认”")
	for frame: int in 10:
		if not answer.is_empty():
			break
		await get_tree().process_frame
	assert_eq(answer.size(), 1)
	if answer.size() == 1:
		var choice: Choice = answer[0]
		assert_eq(choice.value, 61)
		assert_eq(choice.text, "15")


# RC-420：按下“确定”与松开之间来了界面倍率通知（倍率也变了），这次点击照样作答，舱位数不丢。
func test_rc420_ok_click_survives_scale_announce() -> void:
	var relay: CabinRelay = CabinRelay.new(_spec())
	var ui: GameUi = host
	var results: Array = []
	var first: Callable = func() -> void:
		results.append(await relay.answer(&"confirm", TextRef.ui("shipyard.confirm", [274]), ui))
	first.call()
	await wait_process_frames(3)
	var view: CabinView = A3Screens.of(ui).cabins
	view.steppers()[0].set_value(50)
	await ScaleClick.press_through_announce(self, view.ok_button(), 125)
	await wait_process_frames(2)
	assert_eq(results.size(), 1, "按着时来的倍率通知不吞点击")
	if not results.is_empty():
		var fee: Choice = results[0]
		assert_eq(fee.value, 1)
		var crew: Choice = await relay.answer(&"number", TextRef.ui("shipyard.crew_capacity"), ui)
		assert_eq(crew.value, 50, "重排后船员舱数不丢")


func test_keyboard_zero_and_crew_preview() -> void:
	host.choose(_spec())
	await wait_process_frames(3)
	var zero: InputEventKey = InputEventKey.new()
	zero.keycode = KEY_0
	zero.unicode = 48
	zero.pressed = true
	get_viewport().push_input(zero)
	await wait_process_frames(2)
	assert_true(host.active, "数字 0 不触发取消")
	var view: CabinView = A3Screens.of(host).cabins
	var edit: LineEdit = view.steppers()[0].box.get_line_edit()
	edit.text = "45"
	edit.text_changed.emit(edit.text)
	assert_eq(view.steppers()[0].value, 45)
	assert_eq(view.cargo_text(), "389")


func test_confirm_cabin_slider_after_overflow() -> void:
	var answers: Array[Choice] = []
	var ask: Callable = func() -> void: answers.append(await host.choose(_spec()))
	ask.call()
	await wait_process_frames(3)
	var view: CabinView = A3Screens.of(host).cabins
	var crew: HdStepper = view.steppers()[0]
	var box: SpinBox = crew.box
	var edit: LineEdit = box.get_line_edit()
	var ink: Color = edit.get_theme_color(&"font_color")
	await RealInput.type_digits(box, "999")
	assert_true(box.has_meta(&"dirty_text"))
	assert_ne(edit.get_theme_color(&"font_color"), ink)
	crew.slider.value = 50
	await wait_process_frames(2)
	assert_false(box.has_meta(&"dirty_text"))
	assert_eq(edit.get_theme_color(&"font_color"), ink)
	await RealInput.press(self, view.ok_button())
	assert_eq(answers.size(), 1)
	if answers.size() == 1:
		assert_false(answers[0].cancelled)
		assert_eq(answers[0].value, 50)
