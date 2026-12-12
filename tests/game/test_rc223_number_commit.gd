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
