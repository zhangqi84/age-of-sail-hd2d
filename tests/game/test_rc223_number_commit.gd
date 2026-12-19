# 验收：无（RC-223：数量框按加号或拖滑条后按确认，提交的是框里显示的数，不能退回旧值）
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


func _open(sink: Array[Choice]) -> void:
	var task: Callable = func() -> void:
		var choice: Choice = await host.input_number(TextRef.ui("common.confirm"), 0, 100)
		sink.append(choice)
	task.call()


func _confirm() -> Button:
	for button: Button in host._buttons:
		if button.text == host.label(TextRef.ui("common.confirm")):
			return button
	return null


func test_plus_then_confirm_submits_shown_value() -> void:
	var answer: Array[Choice] = []
	_open(answer)
	await wait_process_frames(2)
	var row: Node = host._list.get_node(^"NumberRow")
	var plus: BaseButton = row.find_children("*", "Button", true, false)[1]
	await RealInput.press(self, plus)
	await wait_process_frames(2)
	assert_eq(host._number.get_line_edit().text, "1", "框里写 1")
	await RealInput.press(self, _confirm())
	await wait_process_frames(2)
	assert_eq(answer.size(), 1)
	assert_eq(answer[0].value, 1)


func test_slider_then_confirm_submits_shown_value() -> void:
	var answer: Array[Choice] = []
	_open(answer)
	await wait_process_frames(2)
	var slider: HSlider = host._list.find_children("*", "HSlider", true, false)[0]
	slider.value = 37
	await wait_process_frames(2)
	assert_eq(host._number.get_line_edit().text, "37", "框里写 37")
	await RealInput.press(self, _confirm())
	await wait_process_frames(2)
	assert_eq(answer.size(), 1)
	assert_eq(answer[0].value, 37)


func test_disabled_zero_and_dismiss_zero_result() -> void:
	var interaction: GameInteraction = GameInteraction.new(host, null)
	interaction.set_number_heading(
		TextRef.ui("pub.dismiss_keep"),
		null,
		func(kept: int) -> TextRef: return TextRef.ui("pub.dismiss_result", [kept, 20 - kept])
	)
	host.input_number(TextRef.ui("common.confirm"), 0, 0)
	await wait_process_frames(2)
	var zero: InputEventKey = InputEventKey.new()
	zero.keycode = KEY_0
	zero.unicode = 48
	zero.pressed = true
	get_viewport().push_input(zero)
	await wait_process_frames(2)
	assert_true(host.active, "数字 0 不触发取消")
	var result: Label = host._list.get_node(^"Result")
	assert_eq(result.text, host.label(TextRef.ui("pub.dismiss_result", [0, 20])))
	host.cancel()


func _keyboard(code: Key) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.unicode = code if pressed and code in [KEY_0, KEY_5] else 0
		event.pressed = pressed
		get_viewport().push_input(event)
		await wait_process_frames(2)


func test_dismiss_first_digit_replaces_prefilled_crew() -> void:
	var interaction: GameInteraction = GameInteraction.new(host, null)
	for kept: int in [20, 5, 0]:
		var answers: Array[Choice] = []
		interaction.set_number_initial(20)
		interaction.set_number_heading(
			TextRef.ui("pub.dismiss_keep"),
			TextRef.ui("pub.dismiss_now", [20]),
			func(value: int) -> TextRef:
				return TextRef.ui("pub.dismiss_result", [value, 20 - value])
		)
		var ask: Callable = func() -> void:
			answers.append(await host.input_number(TextRef.ui("common.confirm"), 0, 20))
		ask.call()
		await wait_process_frames(5)
		assert_eq(host._number.get_line_edit().get_selected_text(), "20")
		if kept != 20:
			await _keyboard(KEY_5 if kept == 5 else KEY_0)
		var result: Label = host._list.get_node(^"Result")
		assert_eq(result.text, host.label(TextRef.ui("pub.dismiss_result", [kept, 20 - kept])))
		await _keyboard(KEY_ENTER)
		assert_eq(answers.size(), 1)
		if not answers.is_empty():
			assert_false(answers[0].cancelled)
			assert_eq(answers[0].value, kept)


func test_escape_cancels_number_in_one_press_after_typing() -> void:
	var answers: Array[Choice] = []
	_open(answers)
	await wait_process_frames(3)
	await _keyboard(KEY_5)
	assert_true(host._number.get_line_edit().has_focus())
	await _keyboard(KEY_ESCAPE)
	assert_false(host.active)
	assert_eq(answers.size(), 1)
	if not answers.is_empty():
		assert_true(answers[0].cancelled)


func _quoted(answers: Array[Choice], low: int = 0, high: int = 50) -> void:
	HdNumberInput.total_text = func(n: int) -> String: return str(n * 3)
	answers.append(await host.input_number(TextRef.ui("common.confirm"), low, high))


func _submit_number(by_key: bool) -> void:
	if by_key:
		await _keyboard(KEY_ENTER)
	else:
		await RealInput.press(self, _confirm())
	await wait_process_frames(2)


func test_outside_warns_and_first_confirmation_only_corrects() -> void:
	for by_key: bool in [false, true]:
		var answers: Array[Choice] = []
		_quoted(answers, 2)
		await wait_process_frames(4)
		var box: SpinBox = host._number
		var edit: LineEdit = box.get_line_edit()
		var note: Label = host._list.get_node(^"OverMax")
		var total: Label = host._list.get_node(^"Total")
		await RealInput.type_digits(box, "1")
		assert_true(note.visible)
		assert_eq(total.text, "6")
		await RealInput.type_digits(box, "60")
		assert_eq(edit.text, "60")
		assert_eq(edit.get_theme_color(&"font_color"), Color("892f13"))
		assert_true(note.visible)
		assert_eq(total.text, "150")
		await _submit_number(by_key)
		assert_true(answers.is_empty(), "第一次只纠偏")
		if not answers.is_empty():
			continue
		assert_eq(edit.text, "50")
		assert_false(note.visible)
		assert_eq(total.text, "150")
		await _submit_number(by_key)
		assert_eq(answers.size(), 1)
		if not answers.is_empty():
			assert_eq(answers[0].value, 50)


func test_outside_then_controls_discard_old_text_even_at_limit() -> void:
	for expected: int in [50, 49, 40, 31, 48, 27]:
		var answers: Array[Choice] = []
		_quoted(answers)
		await wait_process_frames(4)
		var box: SpinBox = host._number
		await RealInput.type_digits(box, "60")
		var row: Node = host._list.get_node(^"NumberRow")
		match expected:
			50, 49:
				await RealInput.press(self, row.get_child(2 if expected == 50 else 0) as Button)
			40:
				await RealInput.press(
					self, host._list.get_node(^"NumberSteps").get_child(0) as Button
				)
			31:
				var slider: HSlider = host._list.find_children("*", "HSlider", true, false)[0]
				slider.value = 31
			27:
				box.value = 27
			48:
				await _keyboard(KEY_MINUS)
				await _keyboard(KEY_DOWN)
		await wait_process_frames(3)
		assert_false(box.has_meta(&"dirty_text"))
		assert_false((host._list.get_node(^"OverMax") as Label).visible)
		assert_eq(box.get_line_edit().text, str(expected))
		assert_eq((host._list.get_node(^"Total") as Label).text, str(expected * 3))
		await _submit_number(false)
		assert_eq(answers.size(), 1)
		if not answers.is_empty():
			assert_eq(answers[0].value, expected)


func test_grouped_digits_reprice_and_arrows_move_caret() -> void:
	var answers: Array[Choice] = []
	_quoted(answers, 0, 5000)
	await wait_process_frames(4)
	var edit: LineEdit = host._number.get_line_edit()
	edit.text = "1,234"
	edit.caret_column = 5
	edit.text_changed.emit(edit.text)
	await wait_process_frames(3)
	assert_eq(host._number.value, 1234.0)
	assert_eq((host._list.get_node(^"Total") as Label).text, "3702")
	await _keyboard(KEY_LEFT)
	assert_eq(edit.caret_column, 4)
	assert_eq(host._number.value, 1234.0)
	await _keyboard(KEY_RIGHT)
	assert_eq(edit.caret_column, 5)
	assert_eq(host._number.value, 1234.0)
	await _submit_number(false)
	assert_eq(answers.size(), 1)
	if not answers.is_empty():
		assert_eq(answers[0].value, 1234)


func test_unfocused_digit_replaces_value_and_grouped_typing_commits() -> void:
	var answers: Array[Choice] = []
	_quoted(answers, 0, 5000)
	await wait_process_frames(4)
	var edit: LineEdit = host._number.get_line_edit()
	edit.release_focus()
	await wait_process_frames(2)
	await _keyboard(KEY_5)
	assert_eq(edit.text, "5")
	assert_eq(host._number.value, 5.0)
	await RealInput.type_digits(host._number, "2,345")
	assert_eq(edit.text, "2,345")
	assert_eq((host._list.get_node(^"Total") as Label).text, "7035")
	await _submit_number(true)
	assert_eq(answers.size(), 1)
	if not answers.is_empty():
		assert_eq(answers[0].value, 2345)


## 同帧切换面板，下一帧回填前原数字框已经销毁，不应在调用入口报对象类型转换错误。
func test_deferred_input_does_not_touch_destroyed_field() -> void:
	var box: SpinBox = HdEditableNumber.field(0, 50, 0, 24, func(_v: int) -> void: pass)
	add_child(box)
	NameText.focus(box.get_line_edit())
	box.get_line_edit().text_changed.emit("60")
	box.free()
	await wait_process_frames(2)
	assert_false(is_instance_valid(box))


func _paste(box: SpinBox, raw: String) -> void:
	var edit: LineEdit = box.get_line_edit()
	edit.text = raw
	edit.text_changed.emit(raw)
	await wait_process_frames(2)


func test_grouped_enter_preserves_corrected_amount_and_quote() -> void:
	for code: Key in [KEY_ENTER, KEY_KP_ENTER]:
		for raw: String in ["10,000", "1,200"]:
			var answers: Array[Choice] = []
			_quoted(answers, 1, 5000)
			await wait_process_frames(4)
			var box: SpinBox = host._number
			var expected: int = 5000 if raw == "10,000" else 1200
			await _paste(box, raw)
			var changes: Array[int] = []
			box.value_changed.connect(func(v: float) -> void: changes.append(roundi(v)))
			await _keyboard(code)
			if expected == 5000:
				assert_true(answers.is_empty())
				if not answers.is_empty():
					continue
				assert_eq(box.value, 5000.0)
				assert_eq(box.get_line_edit().text, "5000")
				assert_eq((host._list.get_node(^"Total") as Label).text, "15000")
				await _keyboard(code)
			assert_eq(answers.size(), 1)
			if not answers.is_empty():
				assert_eq(answers[0].value, expected)
			for value: int in changes:
				assert_eq(value, expected, "原生回车不得把逗号前的数字当成新值")


func test_invalid_or_empty_keeps_preview_until_second_confirm() -> void:
	for by_key: bool in [false, true]:
		for raw: String in ["", "abc", "60a"]:
			var answers: Array[Choice] = []
			HdNumberInput.initial = 25
			_quoted(answers, 1)
			await wait_process_frames(4)
			var box: SpinBox = host._number
			var edit: LineEdit = box.get_line_edit()
			var note: Label = host._list.get_node(^"OverMax")
			var total: Label = host._list.get_node(^"Total")
			await _paste(box, raw)
			assert_eq(box.value, 25.0)
			assert_eq(total.text, "75")
			if not raw.is_empty():
				assert_eq(edit.get_theme_color(&"font_color"), Color("892f13"))
				assert_true(note.visible)
				assert_eq(note.text, host.label(TextRef.ui("world.number.prompt")))
			await _submit_number(by_key)
			assert_true(answers.is_empty())
			if not answers.is_empty():
				continue
			assert_eq(edit.text, "25")
			assert_eq(total.text, "75")
			assert_false(note.visible)
			await _submit_number(by_key)
			assert_eq(answers.size(), 1)
			if not answers.is_empty():
				assert_eq(answers[0].value, 25)


func test_grouped_enter_in_shared_spin_box_before_and_after_tree_entry() -> void:
	var stepper: HdStepper = HdStepper.make(HdMenuLayout.art, 1.0, 1, 5000, 25)
	add_child_autofree(stepper)
	var board: Control = Control.new()
	add_child_autofree(board)
	var controls: Array[Range] = TradeDeskNumber.build(
		board,
		HdMenuLayout.art,
		1.0,
		1,
		5000,
		25,
		func(_v: float) -> void: pass,
		func(_v: int) -> void: pass
	)
	var desk: SpinBox = controls[0] as SpinBox
	var slider: HSlider = controls[1] as HSlider
	for box: SpinBox in [stepper.box, desk]:
		for raw: String in ["10,000", "1,200"]:
			NameText.focus(box.get_line_edit())
			await wait_process_frames(2)
			await _paste(box, raw)
			await _keyboard(KEY_ENTER)
			var expected: int = 5000 if raw == "10,000" else 1200
			assert_eq(roundi(box.value), expected)
			assert_eq(box.get_line_edit().text, str(expected))
			assert_eq(stepper.value if box == stepper.box else roundi(slider.value), expected)
			assert_false(box.has_meta(&"dirty_text"))


func test_invalid_after_overflow_preserves_last_preview_and_suffix_limit() -> void:
	var answers: Array[Choice] = []
	_quoted(answers, 1)
	await wait_process_frames(4)
	var box: SpinBox = host._number
	var note: Label = host._list.get_node(^"OverMax")
	box.suffix = "%"
	await _paste(box, "60%")
	assert_eq(note.text, host.label(TextRef.ui("number.over_max", [50])))
	await _paste(box, "60a")
	assert_eq(box.value, 50.0)
	assert_true(note.visible)
	assert_eq(box.get_line_edit().get_theme_color(&"font_color"), Color("892f13"))
	await _keyboard(KEY_ENTER)
	assert_true(answers.is_empty())
	assert_false(note.visible)
	await _keyboard(KEY_ENTER)
	assert_eq(answers.size(), 1)
	if not answers.is_empty():
		assert_eq(answers[0].value, 50)
