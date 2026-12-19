# 需求：REQ-M13-INPUT   验收：ACC-M13-INPUT、ACC-X-DEVICE
# #206：统一输入动作表。每个动作至少一条键盘事件断言，有手柄/鼠标绑定的动作各一条。
extends GutTest

# 每个动作的代表键（逻辑键事件）。
const KEYBOARD: Dictionary = {
	&"app_confirm": [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE],
	&"app_cancel": [KEY_ESCAPE, KEY_0],
	&"app_up": [KEY_UP],
	&"app_down": [KEY_DOWN],
	&"app_left": [KEY_LEFT],
	&"app_right": [KEY_RIGHT],
	&"app_page_up": [KEY_PAGEUP],
	&"app_page_down": [KEY_PAGEDOWN],
	&"app_menu": [KEY_TAB],
	&"app_dir_0": [KEY_8, KEY_KP_8, KEY_UP],
	&"app_dir_1": [KEY_9, KEY_KP_9],
	&"app_dir_2": [KEY_6, KEY_KP_6, KEY_RIGHT],
	&"app_dir_3": [KEY_3, KEY_KP_3],
	&"app_dir_4": [KEY_2, KEY_KP_2, KEY_DOWN],
	&"app_dir_5": [KEY_1, KEY_KP_1],
	&"app_dir_6": [KEY_4, KEY_KP_4, KEY_LEFT],
	&"app_dir_7": [KEY_7, KEY_KP_7],
	&"app_destination": [KEY_5, KEY_KP_5],
	&"app_stop": [KEY_S],
	&"app_run": [KEY_SHIFT],
	&"app_harbor_map": [KEY_M],
	&"app_fleet": [KEY_F],
	&"app_info": [KEY_SLASH, KEY_KP_DIVIDE, KEY_F1],
	&"app_preferences": [KEY_F12],
	&"app_fullscreen": [KEY_F11],
	&"app_sidebar_0": [KEY_SLASH, KEY_KP_DIVIDE, KEY_F1],
	&"app_sidebar_1": [KEY_ASTERISK, KEY_KP_MULTIPLY, KEY_F2],
	&"app_sidebar_2": [KEY_PLUS, KEY_KP_ADD, KEY_F3, KEY_MINUS, KEY_KP_SUBTRACT],
	&"app_sidebar_3": [KEY_EQUAL, KEY_F4],
}
const PAD: Dictionary = {
	&"app_confirm": JOY_BUTTON_A,
	&"app_cancel": JOY_BUTTON_B,
	&"app_up": JOY_BUTTON_DPAD_UP,
	&"app_down": JOY_BUTTON_DPAD_DOWN,
	&"app_left": JOY_BUTTON_DPAD_LEFT,
	&"app_right": JOY_BUTTON_DPAD_RIGHT,
	&"app_page_up": JOY_BUTTON_LEFT_SHOULDER,
	&"app_page_down": JOY_BUTTON_RIGHT_SHOULDER,
	&"app_menu": JOY_BUTTON_START,
	&"app_dir_0": JOY_BUTTON_DPAD_UP,
	&"app_dir_2": JOY_BUTTON_DPAD_RIGHT,
	&"app_dir_4": JOY_BUTTON_DPAD_DOWN,
	&"app_dir_6": JOY_BUTTON_DPAD_LEFT,
	&"app_destination": JOY_BUTTON_X,
	&"app_stop": JOY_BUTTON_Y,
	&"app_info": JOY_BUTTON_BACK,
	&"app_preferences": JOY_BUTTON_LEFT_STICK,
	&"app_sidebar_1": JOY_BUTTON_LEFT_SHOULDER,
	&"app_sidebar_2": JOY_BUTTON_RIGHT_SHOULDER,
}


func before_each() -> void:
	GameInputActions.register()


func key_event(code: Key, pressed: bool = true) -> InputEventKey:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = code
	event.pressed = pressed
	return event


func physical_event(code: Key) -> InputEventKey:
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	return event


func pad_event(button: JoyButton, pressed: bool = true) -> InputEventJoypadButton:
	var event: InputEventJoypadButton = InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = pressed
	return event


func mouse_event(button: MouseButton, pressed: bool = true) -> InputEventMouseButton:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	return event


func test_table_lists_every_action_and_tests_cover_it() -> void:
	assert_eq(KEYBOARD.keys().size(), GameInputActions.KEYS.keys().size())
	for action: StringName in GameInputActions.KEYS:
		assert_true(InputMap.has_action(action), String(action))
		assert_true(KEYBOARD.has(action), "测试缺少键盘断言：%s" % action)
	for action: StringName in GameInputActions.BUTTONS:
		assert_true(PAD.has(action), "测试缺少手柄断言：%s" % action)
	for action: StringName in GameInputActions.DIRECTIONS + GameInputActions.SIDEBAR:
		assert_true(InputMap.has_action(action), String(action))


func test_every_action_matches_its_keyboard_events() -> void:
	for action: StringName in KEYBOARD:
		for code: Key in KEYBOARD[action]:
			assert_true(key_event(code).is_action_pressed(action), "%s 键 %d" % [action, code])
			assert_true(key_event(code, false).is_action_released(action))


func test_non_symbol_keys_also_match_by_physical_position() -> void:
	for code: Key in [KEY_ENTER, KEY_SPACE, KEY_ESCAPE, KEY_0, KEY_KP_5, KEY_F1, KEY_F11]:
		var matched: bool = false
		for action: StringName in GameInputActions.KEYS:
			matched = matched or physical_event(code).is_action_pressed(action)
		assert_true(matched, "物理键 %d" % code)


func test_every_pad_binding_matches_its_button() -> void:
	for action: StringName in PAD:
		var button: JoyButton = PAD[action]
		assert_true(pad_event(button).is_action_pressed(action), String(action))
		assert_true(pad_event(button, false).is_action_released(action))
	# 斜向没有手柄按钮，由左摇杆两轴合成（见 TravelInput）。
	for action: StringName in [&"app_dir_1", &"app_dir_3", &"app_dir_5", &"app_dir_7"]:
		assert_false(GameInputActions.BUTTONS.has(action))


func test_mouse_buttons_bind_only_confirm_and_cancel() -> void:
	assert_true(mouse_event(MOUSE_BUTTON_LEFT).is_action_pressed(&"app_confirm"))
	assert_true(mouse_event(MOUSE_BUTTON_RIGHT).is_action_pressed(&"app_cancel"))
	assert_false(mouse_event(MOUSE_BUTTON_LEFT).is_action_pressed(&"app_cancel"))
	for action: StringName in GameInputActions.KEYS:
		if action in [&"app_confirm", &"app_cancel"]:
			continue
		assert_false(mouse_event(MOUSE_BUTTON_LEFT).is_action_pressed(action), String(action))
		assert_false(mouse_event(MOUSE_BUTTON_RIGHT).is_action_pressed(action), String(action))


func test_stick_moves_four_cardinal_ui_actions() -> void:
	var motion: InputEventJoypadMotion = InputEventJoypadMotion.new()
	motion.axis = JOY_AXIS_LEFT_Y
	motion.axis_value = -1.0
	assert_true(motion.is_action_pressed(&"app_up"))
	motion.axis_value = 1.0
	assert_true(motion.is_action_pressed(&"app_down"))
	motion.axis = JOY_AXIS_LEFT_X
	assert_true(motion.is_action_pressed(&"app_right"))
	motion.axis_value = -1.0
	assert_true(motion.is_action_pressed(&"app_left"))


func test_shift_equals_is_plus_and_plain_equals_is_sidebar_three() -> void:
	var plus: InputEventKey = key_event(KEY_EQUAL)
	plus.shift_pressed = true
	assert_true(plus.is_action_pressed(&"app_sidebar_2"))
	assert_false(key_event(KEY_EQUAL).is_action_pressed(&"app_sidebar_2"))
	assert_true(key_event(KEY_EQUAL).is_action_pressed(&"app_sidebar_3"))


func test_f5_to_f10_are_not_bound() -> void:
	for code: Key in [KEY_F5, KEY_F6, KEY_F7, KEY_F8, KEY_F9, KEY_F10]:
		for action: StringName in GameInputActions.KEYS:
			assert_false(key_event(code).is_action_pressed(action), "%s 键 %d" % [action, code])
			assert_false(physical_event(code).is_action_pressed(action))
		assert_eq(TravelInput.event_action(key_event(code)), &"")
		assert_eq(TravelInput.direction_for(key_event(code), true), -1)


func test_travel_function_keys_equal_sidebar_symbols() -> void:
	assert_eq(TravelInput.event_action(key_event(KEY_F1)), &"info")
	assert_eq(TravelInput.event_action(key_event(KEY_F2)), &"organization")
	assert_eq(TravelInput.event_action(key_event(KEY_F)), &"fleet")
	# A2②：第四个直达键交 fourth，港内 HD 开随身物、其余开行动或航海（TravelInput.action_pressed）。
	assert_eq(TravelInput.event_action(key_event(KEY_F4)), &"fourth")
	# 侧栏2的别名与 + 同为MENU28（#326）。
	for code: Key in [KEY_F3, KEY_MINUS, KEY_KP_SUBTRACT]:
		assert_eq(TravelInput.event_action(key_event(code)), &"command", "键 %d" % code)


func test_travel_new_actions_from_keyboard_and_pad() -> void:
	assert_eq(TravelInput.event_action(key_event(KEY_KP_5)), &"destination")
	assert_eq(TravelInput.event_action(pad_event(JOY_BUTTON_X)), &"destination")
	assert_eq(TravelInput.event_action(key_event(KEY_S)), &"stop")
	assert_eq(TravelInput.event_action(pad_event(JOY_BUTTON_Y)), &"stop")
	assert_eq(TravelInput.event_action(key_event(KEY_SPACE)), &"confirm")
	assert_eq(TravelInput.event_action(pad_event(JOY_BUTTON_A)), &"confirm")
	assert_eq(TravelInput.event_action(key_event(KEY_0)), &"cancel")
	assert_eq(TravelInput.event_action(pad_event(JOY_BUTTON_B)), &"cancel")
	assert_eq(TravelInput.event_action(pad_event(JOY_BUTTON_START)), &"menu")
	# 指针按键不经 event_action，由 _unhandled_input 按位置处理。
	assert_eq(TravelInput.event_action(mouse_event(MOUSE_BUTTON_LEFT)), &"")
	assert_eq(TravelInput.event_action(mouse_event(MOUSE_BUTTON_RIGHT)), &"")
	var echo: InputEventKey = key_event(KEY_SPACE)
	echo.echo = true
	assert_eq(TravelInput.event_action(echo), &"")


func test_travel_directions_from_keyboard_and_pad() -> void:
	for index: int in GameInputActions.DIRECTIONS.size():
		var keypad: InputEventKey = key_event(GameInputActions.KEYPAD_KEYS[index])
		assert_eq(TravelInput.direction_for(keypad, true), index)
		# 城市只有四向，斜向键无效。
		var city: int = index / 2 if index % 2 == 0 else -1
		var number: InputEventKey = key_event(GameInputActions.DIRECTION_KEYS[index])
		assert_eq(TravelInput.direction_for(number, false), city)
	var pads: Array[JoyButton] = [
		JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT
	]
	for index: int in pads.size():
		assert_eq(TravelInput.direction_for(pad_event(pads[index]), true), index * 2)
		assert_eq(TravelInput.direction_for(pad_event(pads[index]), false), index)
		# 松开也要识别方向，以清除连续移动。
		assert_eq(TravelInput.direction_for(pad_event(pads[index], false), true), index * 2)
	assert_eq(TravelInput.direction_for(key_event(KEY_KP_5), true), -1)


func test_travel_mouse_uses_action_table() -> void:
	var controls: TravelInput = TravelInput.new()
	controls.sea = true
	add_child_autofree(controls)
	watch_signals(controls)
	controls.waiting = true
	controls._unhandled_input(mouse_event(MOUSE_BUTTON_RIGHT))
	assert_signal_emitted_with_parameters(controls, "answered", [&"menu", 0])
	controls.waiting = true
	# 海上按下左键就算点击（DEC-MOVE-CONTINUOUS），松开不再重复算
	controls._unhandled_input(mouse_event(MOUSE_BUTTON_LEFT))
	assert_signal_emit_count(controls, "target_selected", 1)
	controls._unhandled_input(mouse_event(MOUSE_BUTTON_LEFT, false))
	assert_signal_emit_count(controls, "target_selected", 1)
	controls._unhandled_input(mouse_event(MOUSE_BUTTON_MIDDLE))
	assert_signal_emit_count(controls, "target_selected", 1)


func test_combat_overlay_cancel_from_each_device() -> void:
	var overlay: CombatOverlay = CombatOverlay.new()
	add_child_autofree(overlay)
	watch_signals(overlay)
	overlay.waiting = true
	overlay._input(key_event(KEY_ESCAPE))
	overlay._input(pad_event(JOY_BUTTON_B))
	overlay._unhandled_input(mouse_event(MOUSE_BUTTON_RIGHT))
	assert_signal_emit_count(overlay, "selected", 3)
	assert_signal_emitted_with_parameters(overlay, "selected", [&"cancel", 0])
	overlay._unhandled_input(mouse_event(MOUSE_BUTTON_LEFT))
	assert_signal_emit_count(overlay, "selected", 3)


func test_mouse_wheel_has_its_own_list_scroll_actions() -> void:
	assert_true(mouse_event(MOUSE_BUTTON_WHEEL_UP).is_action_pressed(&"app_scroll_up"))
	assert_true(mouse_event(MOUSE_BUTTON_WHEEL_DOWN).is_action_pressed(&"app_scroll_down"))
	assert_false(mouse_event(MOUSE_BUTTON_WHEEL_UP).is_action_pressed(&"app_page_up"))
	assert_false(mouse_event(MOUSE_BUTTON_WHEEL_DOWN).is_action_pressed(&"app_scroll_up"))
	assert_false(key_event(KEY_PAGEUP).is_action_pressed(&"app_scroll_up"))


## RELEASE-X2：全屏另认 Ctrl+⌘+F 与 Alt+Enter；修饰键精确匹配，单按 Enter 仍只是确认，F 不触发全屏。
func test_fullscreen_chords_match_exactly() -> void:
	var mac: InputEventKey = key_event(KEY_F)
	mac.ctrl_pressed = true
	mac.meta_pressed = true
	assert_true(GameInputActions.pressed(mac, &"app_fullscreen"))
	var windows: InputEventKey = key_event(KEY_ENTER)
	windows.alt_pressed = true
	assert_true(GameInputActions.pressed(windows, &"app_fullscreen"))
	assert_false(GameInputActions.pressed(windows, &"app_confirm"), "Alt+Enter 不再当确认")
	assert_false(GameInputActions.pressed(key_event(KEY_ENTER), &"app_fullscreen"))
	assert_false(GameInputActions.pressed(key_event(KEY_F), &"app_fullscreen"))
	assert_true(GameInputActions.pressed(key_event(KEY_F11), &"app_fullscreen"))
