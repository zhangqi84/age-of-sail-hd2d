# 需求：REQ-M13-INPUT   验收：ACC-M13-INPUT
# M4-C 自动UI驱动：每次只注入同一种设备事件，不调用submit或ScriptedInteraction。
# 合成状态只用于组件入口；不是完整真实航线/实体设备人工验收。
extends GutTest
var host: GameUi
var box: GameTextBox
var session: GameSession
var result: FlowResult
var transition_answers: Array[int] = []
var numeric_response: Choice
var previous_window_size: Vector2i


func before_each() -> void:
	previous_window_size = get_tree().root.size
	get_tree().root.size = Vector2i(1280, 720)
	host = GameUi.new()
	host.layer = 100
	host.follow_viewport_enabled = true
	host.text_service = TextService.load_from("res://content/text")
	box = GameTextBox.new()
	add_child_autofree(host)
	add_child_autofree(box)
	var input: GameInteraction = GameInteraction.new(host, box)
	session = GameSession.new(
		GameData.load_from(SyntheticData.write_package()), input, EventBus.new()
	)
	assert_true(session.reset_title())
	session.phase = GameFlow.Phase.SEA
	session.ctx.state.world.current_port_id = -1
	session.manual_save_open = true
	session.save_store = SaveStore.new(MemorySaveBackend.new())
	session.timestamp_clock = func() -> int: return 1700000000


func after_each() -> void:
	get_tree().root.size = previous_window_size
	await get_tree().process_frame


func _entry(loading: bool) -> void:
	result = await SaveEntryFlow.run(session, loading)


func _press(device: StringName, target: Button) -> void:
	if device == &"touch":
		for pressed: bool in [true, false]:
			var event: InputEventMouseButton = InputEventMouseButton.new()
			event.button_index = MOUSE_BUTTON_LEFT
			event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
			event.position = target.get_global_rect().get_center()
			event.global_position = event.position
			event.pressed = pressed
			get_viewport().push_input(event, true)
			await get_tree().process_frame
	elif device == &"controller":
		for pressed: bool in [true, false]:
			var event: InputEventJoypadButton = InputEventJoypadButton.new()
			event.button_index = JOY_BUTTON_A
			event.pressed = pressed
			Input.parse_input_event(event)
			await get_tree().process_frame
	else:
		for pressed: bool in [true, false]:
			var event: InputEventKey = InputEventKey.new()
			event.keycode = KEY_ENTER
			event.physical_keycode = KEY_ENTER
			event.pressed = pressed
			Input.parse_input_event(event)
			await get_tree().process_frame


func _save_load(device: StringName) -> void:
	_entry(false)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_not_null(host._slot_list)
	await _press(device, host._slot_list.buttons[0])
	# 空档位直接写入（A2 城市 17）；已有存档才问覆盖，此时默认焦点在“否”，先移到“是”。
	if host._kind == &"confirm":
		await _to_yes(device)
		await _press(device, host._buttons[0])
	assert_not_null(result)
	if result == null:
		return
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(result.value, 1)
	var saved_money: int = session.ctx.state.player.money
	session.ctx.state.player.money = saved_money + 5
	result = null
	_entry(true)
	await get_tree().process_frame
	await _press(device, host._slot_list.buttons[0])
	assert_eq(host._kind, &"confirm")
	await _to_yes(device)
	await _press(device, host._buttons[0])
	assert_not_null(result)
	if result != null:
		assert_eq(result.kind, FlowResult.Kind.LOAD_REQUESTED)
	assert_eq(session.ctx.state.player.money, saved_money)


## 系统是/否确认默认焦点在“否”；键盘、手柄先左移到“是”，触屏直接点。
func _to_yes(device: StringName) -> void:
	if device == &"touch":
		return
	for pressed: bool in [true, false]:
		var event: InputEvent
		if device == &"controller":
			var button: InputEventJoypadButton = InputEventJoypadButton.new()
			button.button_index = JOY_BUTTON_DPAD_LEFT
			button.pressed = pressed
			event = button
		else:
			var key: InputEventKey = InputEventKey.new()
			key.keycode = KEY_LEFT
			key.physical_keycode = KEY_LEFT
			key.pressed = pressed
			event = key
		Input.parse_input_event(event)
		await get_tree().process_frame


func test_keyboard_only_actual_slot_ui_save_and_load() -> void:
	await _save_load(&"keyboard")


func test_controller_only_actual_slot_ui_save_and_load() -> void:
	await _save_load(&"controller")


func test_mouse_emulated_touch_only_actual_slot_ui_save_and_load() -> void:
	await _save_load(&"touch")


func _numeric() -> void:
	numeric_response = await session.ctx.ui.input_number(TextRef.ui("test"), 3, 9)


func test_controller_numeric_direction_changes_value_within_original_bounds() -> void:
	_numeric()
	await get_tree().process_frame
	for index: int in 8:
		for pressed: bool in [true, false]:
			var event: InputEventJoypadButton = InputEventJoypadButton.new()
			event.button_index = JOY_BUTTON_DPAD_RIGHT
			event.pressed = pressed
			Input.parse_input_event(event)
			await get_tree().process_frame
	assert_eq(host._number.value, 9.0)
	await _press(&"controller", host._buttons[0])
	assert_not_null(numeric_response)
	if numeric_response != null:
		assert_eq(numeric_response.value, 9)


func _pad(button: JoyButton) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventJoypadButton = InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = pressed
		Input.parse_input_event(event)
		await get_tree().process_frame


func _big_numeric() -> void:
	numeric_response = await session.ctx.ui.input_number(TextRef.ui("test"), 0, 50000)


## APP-8：肩键大步进、X/Y 直达上下限，只用手柄也能输入大额。
func test_controller_numeric_shoulders_step_big_and_face_buttons_jump_to_bounds() -> void:
	_big_numeric()
	await get_tree().process_frame
	assert_eq(host.number_big_step(), 1000)
	await _pad(JOY_BUTTON_RIGHT_SHOULDER)
	await _pad(JOY_BUTTON_RIGHT_SHOULDER)
	assert_eq(host._number.value, 2000.0)
	await _pad(JOY_BUTTON_LEFT_SHOULDER)
	assert_eq(host._number.value, 1000.0)
	await _pad(JOY_BUTTON_Y)
	assert_eq(host._number.value, 50000.0, "Y 直达上限")
	await _pad(JOY_BUTTON_RIGHT_SHOULDER)
	assert_eq(host._number.value, 50000.0, "不越过上限")
	await _pad(JOY_BUTTON_X)
	assert_eq(host._number.value, 0.0, "X 直达下限")
	await _pad(JOY_BUTTON_DPAD_RIGHT)
	assert_eq(host._number.value, 1.0, "左右仍为 ±1")
	assert_true(host._hint.text.contains("±1000"), "手柄提示写出大步进")
	await _pad(JOY_BUTTON_Y)
	await _press(&"controller", host._buttons[0])
	assert_not_null(numeric_response)
	if numeric_response != null:
		assert_eq(numeric_response.value, 50000)


func test_number_big_step_scales_with_range_and_stays_at_least_ten() -> void:
	for case: Array in [[0, 9, 10], [3, 9, 10], [0, 999, 10], [0, 1000, 100], [0, 50000, 1000]]:
		var minimum: int = case[0]
		var maximum: int = case[1]
		var expected: int = case[2]
		host.input_number(TextRef.ui("test"), minimum, maximum)
		assert_eq(host.number_big_step(), expected, "范围 %d..%d" % [minimum, maximum])
		host.cancel()


func _number_then_menu() -> void:
	var number: Choice = await session.ctx.ui.input_number(TextRef.ui("test"), 1, 15)
	transition_answers.append(number.value)
	var menu: MenuSpec = MenuSpec.make(&"test", [MenuOption.make(7, TextRef.ui("test"))])
	var chosen: Choice = await session.ctx.ui.choose(menu)
	transition_answers.append(chosen.value)


func test_numeric_enter_does_not_answer_following_menu_in_same_event() -> void:
	transition_answers.clear()
	_number_then_menu()
	await get_tree().process_frame
	await _press(&"keyboard", host._buttons[0])
	assert_eq(transition_answers.size(), 1)
	assert_eq(host._kind, &"menu")
	assert_true(host.active)
	if host.active:
		await _press(&"keyboard", host._buttons[0])
