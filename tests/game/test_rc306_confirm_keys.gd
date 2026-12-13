# 验收：无（RC-306 P2，RCW-0178：读档“载入此存档？”与海战“待机”是／否问句不吃 Return、KP_Enter、空格）
# HD 是／否小窗把两个作答按钮挪进底部按钮行后，确认键要能作答。系统确认默认焦点在“否”
# （A2 城市 17，用户定：误按确认不执行不可撤销的操作），确认键答“否”；方向键移到“是”再确认答“是”。
extends GutTest

const TOP_LAYER: int = 100

var host: GameUi
var art: ArtResolver
var window_size: Vector2i
var answers: Array[Choice] = []


func before_each() -> void:
	GameInputActions.register()
	window_size = get_window().size
	get_window().size = Vector2i(1920, 1080)
	UiScale.configure(1.0, 100, Vector2(1920, 1080))
	art = HdMenuLayout.art
	HdMenuLayout.art = ArtResolver.new()
	host = GameUi.new()
	host.layer = TOP_LAYER
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")
	answers.clear()


func after_each() -> void:
	if host.active:
		host.release_for_quit()
	HdMenuLayout.art = art
	get_window().size = window_size
	await get_tree().process_frame


func _ask() -> void:
	var ask: Callable = func() -> void:
		answers.append(await host.confirm(TextRef.ui("save.load_confirm")))
	ask.call()
	await wait_process_frames(4)


func _key(code: Key) -> void:
	var key: InputEventKey = InputEventKey.new()
	key.keycode = code
	key.physical_keycode = code
	key.pressed = true
	Input.parse_input_event(key)
	await get_tree().process_frame
	key.pressed = false
	Input.parse_input_event(key)
	await wait_process_frames(2)


func _focused() -> Control:
	return host.get_viewport().gui_get_focus_owner()


func _check_key(code: Key, what: String) -> void:
	await _ask()
	assert_not_null(host._menu_column.get_node_or_null(^"HdConfirmButtons"), "HD 小窗按钮行")
	assert_same(_focused(), host._buttons[1], "焦点默认在“否”：%s" % what)
	await _key(code)
	assert_eq(answers.size(), 1, "%s 作答" % what)
	if answers.size() == 1:
		assert_eq(answers[0].value, 0, "%s 答“否”" % what)


func test_return_answers_default_no() -> void:
	await _check_key(KEY_ENTER, "Return")


func test_keypad_enter_answers_default_no() -> void:
	await _check_key(KEY_KP_ENTER, "KP_Enter")


func test_space_answers_default_no() -> void:
	await _check_key(KEY_SPACE, "空格")


func test_left_then_return_answers_yes() -> void:
	await _ask()
	await _key(KEY_LEFT)
	assert_same(_focused(), host._buttons[0], "左移到“是”")
	await _key(KEY_ENTER)
	assert_eq(answers.size(), 1)
	if answers.size() == 1:
		assert_eq(answers[0].value, 1, "答“是”")


func test_mouse_motion_moves_gold_choice_without_submitting() -> void:
	await _ask()
	assert_same(_focused(), host._buttons[1])
	var yes: Button = host._buttons[0]
	await RealInput.move(get_tree(), get_viewport(), yes.get_global_rect().get_center())
	assert_same(_focused(), yes)
	assert_true(answers.is_empty())
	await _key(KEY_ENTER)
	assert_eq(answers[0].value, 1)
