# 验收：无（RC-305 P1，RCW-0177：俘获船命名页“返回”、右键、Escape、Return 都出不去）
# 用户 2026-11-13 定甲：返回、右键、Escape 都等于用预填原名放行（规则层 CaptureFlow 处理，线 2）。
# 界面侧约定：三种取消输入交回同一个取消应答；预填原名不改直接确认（鼠标或 Return）按空提交（3）。
extends GutTest

const TOP_LAYER: int = 100

var host: GameUi
var window_size: Vector2i
var answers: Array[Choice] = []


func before_each() -> void:
	GameInputActions.register()
	window_size = get_window().size
	get_window().size = Vector2i(1280, 720)
	host = GameUi.new()
	host.layer = TOP_LAYER
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")
	answers.clear()


func after_each() -> void:
	if host.active:
		host.release_for_quit()
	get_window().size = window_size
	await get_tree().process_frame


func _ask() -> void:
	var ask: Callable = func() -> void:
		answers.append(
			await host.input_name(TextRef.ui("harbor.name"), 8, TextRef.ui("name.value", ["圣灵号"]))
		)
	ask.call()
	await wait_process_frames(4)


func _press(event: InputEvent) -> void:
	Input.parse_input_event(event)
	await get_tree().process_frame


func _key(code: Key, unicode: int = 0) -> void:
	for pressed: bool in [true, false]:
		var key: InputEventKey = InputEventKey.new()
		key.keycode = code
		key.physical_keycode = code
		key.unicode = unicode
		key.pressed = pressed
		await _press(key)
	await wait_process_frames(2)


func _mouse(at: Vector2, index: MouseButton) -> void:
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	await _press(motion)
	for pressed: bool in [true, false]:
		var click: InputEventMouseButton = InputEventMouseButton.new()
		click.button_index = index
		click.pressed = pressed
		click.position = at
		click.global_position = at
		await _press(click)
	await wait_process_frames(2)


func _button(text: String) -> Button:
	for node: Node in host.find_children("*", "Button", true, false):
		var button: Button = node as Button
		if button.text == text and button.is_visible_in_tree():
			return button
	return null


func _cancelled(what: String) -> Choice:
	assert_eq(answers.size(), 1, "%s 作答" % what)
	if answers.size() != 1:
		return null
	assert_true(answers[0].cancelled, "%s 交回取消" % what)
	return answers[0]


func test_prefilled_name_shown() -> void:
	await _ask()
	assert_eq(host._edit.text, "圣灵号", "预填原名")


func test_three_cancels_give_same_answer() -> void:
	var seen: Array[int] = []
	await _ask()
	var back: Button = _button(host.label(TextRef.ui("common.back")))
	assert_not_null(back, "有返回钮")
	if back != null:
		await _mouse(back.get_global_rect().get_center(), MOUSE_BUTTON_LEFT)
		var choice: Choice = _cancelled("点返回")
		if choice != null:
			seen.append(choice.value)
	answers.clear()
	await _ask()
	await _mouse(Vector2(40, 40), MOUSE_BUTTON_RIGHT)
	var right: Choice = _cancelled("右键")
	if right != null:
		seen.append(right.value)
	answers.clear()
	await _ask()
	await _key(KEY_ESCAPE)
	var escape: Choice = _cancelled("Escape")
	if escape != null:
		seen.append(escape.value)
	assert_eq(seen.size(), 3)
	if seen.size() == 3:
		assert_eq(seen, [seen[0], seen[0], seen[0]] as Array[int], "三种取消同一应答")


func test_unchanged_confirm_is_empty_submit() -> void:
	await _ask()
	await _key(KEY_ENTER)
	assert_eq(answers.size(), 1, "Return 作答")
	if answers.size() == 1:
		assert_false(answers[0].cancelled)
		assert_eq(answers[0].value, RenameShipFlow.EMPTY_SUBMIT, "没改按空提交")
		assert_eq(answers[0].text, "")
	answers.clear()
	await _ask()
	var accept: Button = _button(host.label(TextRef.ui("common.confirm")))
	assert_not_null(accept, "有确认钮")
	if accept != null:
		await _mouse(accept.get_global_rect().get_center(), MOUSE_BUTTON_LEFT)
		assert_eq(answers.size(), 1, "鼠标确认作答")
		if answers.size() == 1:
			assert_eq(answers[0].value, RenameShipFlow.EMPTY_SUBMIT)


## 取消键里的“0”在输入框里是字，不能当取消。
func test_zero_key_types_not_cancel() -> void:
	await _ask()
	await _key(KEY_0, "0".unicode_at(0))
	assert_eq(answers.size(), 0, "按 0 不取消")
	assert_true(host._edit.text.ends_with("0"), "0 打进输入框：%s" % host._edit.text)


## 输入框拿到焦点时还有键按着（实机：按住方向键或确认键选俘获船，松手前命名页已弹出）。LineEdit 此时
## 不自动进编辑，打字与 Return 漏给 GameUi，“0”被当成取消；拿焦点后要显式进编辑。
func test_typing_while_key_held() -> void:
	var held: InputEventKey = InputEventKey.new()
	held.keycode = KEY_DOWN
	held.physical_keycode = KEY_DOWN
	held.pressed = true
	await _press(held)
	await _ask()
	assert_true(host._edit.is_editing(), "按着键也进编辑")
	await _key(KEY_0, "0".unicode_at(0))
	assert_eq(answers.size(), 0, "按 0 不取消")
	assert_true(host._edit.text.ends_with("0"), "0 打进输入框：%s" % host._edit.text)
	await _key(KEY_ENTER)
	assert_eq(answers.size(), 1, "Return 交出名字")
	if answers.size() == 1:
		assert_false(answers[0].cancelled)
	held.pressed = false
	await _press(held)
