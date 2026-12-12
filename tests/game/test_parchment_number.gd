# 验收：无（数量框羊皮纸账册卡，用户 2026-11-04 选方向 A，效果图 local/number-input/a_*_1920.png）
# 步进键按范围换档、滚轮 ±1、数字带千分位、标题用一次即清空；下个输入撤掉羊皮纸样式。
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


func _open(maximum: int) -> void:
	var task: Callable = func() -> void:
		await host.input_number(TextRef.ui("common.confirm"), 0, maximum)
	task.call()
	await wait_process_frames(3)


func _chips() -> Array[String]:
	var result: Array[String] = []
	for chip: Node in host._list.get_node(^"NumberSteps").get_children():
		result.append((chip as Button).text)
	return result


func test_steps_follow_range() -> void:
	await _open(60)
	assert_eq(_chips(), ["−10", "−1", "+1", "+10"] as Array[String])
	await _open(4800)
	assert_eq(_chips(), ["−100", "−10", "+10", "+100"] as Array[String])
	await _open(500000)
	assert_eq(_chips(), ["−10,000", "−1,000", "+1,000", "+10,000"] as Array[String])


func test_step_wheel_and_grouped_digits() -> void:
	await _open(4800)
	var chips: Array[Node] = host._list.get_node(^"NumberSteps").get_children()
	for press: int in 12:
		await RealInput.press(self, chips[3] as Button)
	assert_eq(host._number.value, 1200.0)
	var wheel: InputEventMouseButton = InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	assert_true(NumberPadInput.handle(wheel, host._number))
	assert_eq(host._number.value, 1201.0)
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	assert_true(NumberPadInput.handle(wheel, host._number))
	assert_eq(host._number.value, 1200.0)
	await wait_process_frames(2)
	var shown: Label = host._number.get_node(^"Shown")
	assert_eq(shown.text, "1,200", "数字框写千分位")
	assert_eq(host._number.get_line_edit().text, "1200", "提交用的文字不带逗号")


func test_heading_is_used_once_and_style_is_undone() -> void:
	HdNumberInput.heading = "淡水"
	HdNumberInput.status = "现有 10"
	await _open(60)
	assert_not_null(host._menu_column.get_node_or_null(^"ParchmentHead"))
	assert_eq(HdNumberInput.heading, "", "用一次即清空")
	assert_true(host._panel.has_theme_stylebox_override(&"panel"))
	var task: Callable = func() -> void: await host.confirm(TextRef.ui("common.confirm"))
	task.call()
	await wait_process_frames(3)
	assert_null(host._menu_column.get_node_or_null(^"ParchmentHead"))
	assert_false(host._panel.has_theme_stylebox_override(&"panel"), "确认框不带羊皮纸样式")
