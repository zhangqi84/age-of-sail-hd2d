# 验收：无（RC-063、RC-247 真实输入诊断日志的自检）
# 默认关闭；打开后一次鼠标点击按 raw → input → button 的顺序写出，命中控件与按钮名可读。
extends GutTest

var _lines: PackedStringArray = []
var _diag: InputDiag


func before_each() -> void:
	_lines = []
	InputDiag.sink = func(line: String) -> void: _lines.append(line)


func after_each() -> void:
	if is_instance_valid(_diag):
		_diag.free()
	_diag = null
	InputDiag.enabled = false
	InputDiag.sink = Callable()


func test_off_by_default() -> void:
	assert_null(InputDiag.install_from(PackedStringArray(["--data=x"]), "", get_tree().root))
	assert_false(InputDiag.enabled)
	InputDiag.note("raw", "x")
	assert_eq(_lines.size(), 0, "关闭时不写任何行")


func test_click_on_button_is_traced() -> void:
	_diag = InputDiag.install_from(PackedStringArray([InputDiag.ARG]), "", get_tree().root)
	assert_not_null(_diag)
	await wait_process_frames(1)
	assert_eq(_diag.get_index(), 0, "挂在根窗口最前面，_input 最后轮到它")
	var button: Button = Button.new()
	button.text = "补给"
	button.position = Vector2(40, 40)
	button.size = Vector2(120, 40)
	add_child_autofree(button)
	await wait_process_frames(1)
	var point: Vector2 = Vector2(80, 60)
	for pressed: bool in [true, false]:
		var mouse: InputEventMouseButton = InputEventMouseButton.new()
		mouse.button_index = MOUSE_BUTTON_LEFT
		mouse.pressed = pressed
		mouse.position = point
		mouse.global_position = point
		mouse.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		_diag._window_input(mouse)
		# 无头运行里视口不做界面拾取，按钮信号直接发出，只验诊断节点接上了新建的按钮。
		if pressed:
			button.button_down.emit()
		else:
			button.button_up.emit()
			button.pressed.emit()  # lint: allow-emit-pressed 只验诊断接上按钮信号
	var text: String = "\n".join(_lines)
	assert_string_contains(text, "NK2_INPUT")
	assert_string_contains(text, "button down")
	assert_string_contains(text, "raw btn=1 down")
	assert_string_contains(text, "hit=")
	assert_string_contains(text, "[补给]", "命中控件带按钮文字")
	assert_string_contains(text, "button pressed")
	var raw: int = text.find("raw btn=1 down")
	assert_lt(raw, text.find("button down"), "原始事件先于按钮信号")
	assert_eq(InputDiag.control_at(get_tree().root, point), button)


func test_environment_switch() -> void:
	_diag = InputDiag.install_from(PackedStringArray(), "1", get_tree().root)
	assert_not_null(_diag)
	await wait_process_frames(1)
	assert_true(InputDiag.enabled)
	assert_string_contains("\n".join(_lines), " on version=")
