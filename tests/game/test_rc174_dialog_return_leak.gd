# 验收：无（RC-174，修 RC-168、RC-172 误触“请客”）
# 对白最后一页按 Return 关掉文字框后，流程立刻回到菜单；这一下（含按住的系统重复、松开）不能再点到菜单焦点项。
extends GutTest

var ui: GameUi
var box: GameTextBox
var interaction: GameInteraction
var _menu_open: bool = false
## 保护期用的手动时钟（毫秒）：不推进就一直在保护期内，要过期时手动拨过 HOLD_MS。
var _now_ms: int = 1000


func before_each() -> void:
	GameInputBindings.reset()
	ui = GameUi.new()
	ui.text_service = TextService.load_from("res://content/text")
	add_child(ui)
	box = GameTextBox.new()
	add_child(box)
	interaction = GameInteraction.new(ui, box)
	watch_signals(ui)
	_menu_open = false
	ConfirmHold.release()
	# 保护期按注入的时钟走，不等真实时间：本机降优先级并跑时几帧可能就超过 0.3 秒。
	_now_ms = 1000
	ConfirmHold.clock = func() -> int: return _now_ms


func after_each() -> void:
	ui.release_for_quit()
	ui.free()
	box.free()
	ConfirmHold.release()
	ConfirmHold.clock = Callable()
	GameInputBindings.reset()
	await wait_process_frames(2)


## 模拟设施流程：“交谈”对白 → 回到人物子菜单（焦点默认在第一项“请客”）。
func _talk_then_menu() -> void:
	await interaction.show_text(TextRef.ui("common.confirm"))
	var spec: MenuSpec = MenuSpec.make(&"fixture.rc174")
	for index: int in 3:
		spec.options.append(MenuOption.make(index, TextRef.ui("common.confirm")))
	_menu_open = true
	interaction.choose(spec)


func _send(code: Key, pressed: bool, echo: bool = false) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	event.echo = echo
	Input.parse_input_event(event)


func _open_dialog() -> void:
	_talk_then_menu()
	await _finish_typing()


## 打字直接走完，停在最后一页等确认。不按帧数估计：本机降优先级并行跑时 30 帧可能还没打完，
## 第一下 Enter 只会补全打字（GameTextBox.advance 置 _fast），不关对白，后面的断言就整体错一拍。
func _finish_typing() -> void:
	for frame: int in 300:
		if box.active:
			break
		await wait_process_frames(1)
	assert_true(box.active, "对白应在等确认")
	box.tick(1000.0)
	assert_eq(box._cursor, box._text.text.length(), "打字已走完")
	await wait_process_frames(1)


func test_tap_return_closes_dialog_only() -> void:
	await _open_dialog()
	_send(KEY_ENTER, true)
	await wait_process_frames(2)
	_send(KEY_ENTER, false)
	await wait_process_frames(6)
	assert_true(_menu_open, "对白关掉后应回到菜单")
	assert_signal_emit_count(ui, "answered", 0, "关对白的 Return 不能点到菜单")


func test_held_return_repeat_does_not_reach_menu() -> void:
	await _open_dialog()
	_send(KEY_ENTER, true)
	await wait_process_frames(2)
	for i: int in 4:
		_send(KEY_ENTER, true, true)
		await wait_process_frames(2)
	_send(KEY_ENTER, false)
	await wait_process_frames(6)
	assert_signal_emit_count(ui, "answered", 0, "按住 Return 的系统重复不能点到菜单")


func test_press_and_release_same_frame() -> void:
	await _open_dialog()
	_send(KEY_ENTER, true)
	_send(KEY_ENTER, false)
	await wait_process_frames(6)
	assert_signal_emit_count(ui, "answered", 0, "同一帧按下松开也只关对白")


func test_numpad_enter_same() -> void:
	await _open_dialog()
	_send(KEY_KP_ENTER, true)
	await wait_process_frames(2)
	_send(KEY_KP_ENTER, false)
	await wait_process_frames(6)
	assert_signal_emit_count(ui, "answered", 0, "小键盘 Enter 同样不能漏")


func test_quick_second_press_after_close_is_swallowed() -> void:
	await _open_dialog()
	for i: int in 2:
		_send(KEY_ENTER, true)
		await wait_process_frames(2)
		_send(KEY_ENTER, false)
		await wait_process_frames(2)
	await wait_process_frames(2)
	assert_true(_menu_open)
	assert_false(box.active)
	assert_signal_emit_count(ui, "answered", 0, "连按 Return 多出的一下不能点到菜单（RC-168、RC-172）")


func test_quick_second_press_on_yes_no_is_swallowed() -> void:
	_confirm_after_text()
	await _finish_typing()
	for i: int in 2:
		_send(KEY_ENTER, true)
		await wait_process_frames(2)
		_send(KEY_ENTER, false)
		await wait_process_frames(2)
	assert_signal_emit_count(ui, "answered", 0, "是/否窗同样不能被多出的一下作答")


func _confirm_after_text() -> void:
	await interaction.show_text(TextRef.ui("common.confirm"))
	interaction.confirm(TextRef.ui("common.confirm"))


func test_mouse_click_not_held() -> void:
	ConfirmHold.hold(ui)
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	assert_false(ConfirmHold.holds(ui, click), "鼠标是指着选的，不拦")
	var key: InputEventKey = InputEventKey.new()
	key.keycode = KEY_ENTER
	key.physical_keycode = KEY_ENTER
	key.pressed = true
	assert_true(ConfirmHold.holds(ui, key))
	assert_false(ConfirmHold.holds(box, key), "别的宿主不受影响")


func test_next_fresh_press_still_confirms_menu() -> void:
	await _open_dialog()
	_send(KEY_ENTER, true)
	await wait_process_frames(2)
	_send(KEY_ENTER, false)
	# 保护期过去：手动拨钟，不等真实时间。
	_now_ms += ConfirmHold.HOLD_MS + 1
	_send(KEY_ENTER, true)
	await wait_process_frames(2)
	_send(KEY_ENTER, false)
	await wait_process_frames(6)
	assert_signal_emit_count(ui, "answered", 1, "松开后重新按下才确认菜单")
