# gdlint: disable=max-public-methods
# 需求：REQ-M05-NAV   验收：ACC-M05-NAV
extends HdReleaseTest

var _touch_panel_shown: bool = false


## 桌面版默认隐藏屏幕按键面板（travel_input.gd）；本文件测触屏按键，整份测试期间显式打开。
func before_all() -> void:
	_touch_panel_shown = TravelInput.show_touch_panel
	TravelInput.show_touch_panel = true


func after_all() -> void:
	TravelInput.show_touch_panel = _touch_panel_shown


## ACC-M13-INPUT-C23
func test_information_slash_keypad_and_back_pad_open_sidebar_rows() -> void:
	var controls: TravelInput = make_controls(true)
	watch_signals(controls)
	for code: Key in [KEY_SLASH, KEY_KP_DIVIDE]:
		controls.waiting = true
		controls._unhandled_input(key_event(code))
		assert_signal_emitted_with_parameters(controls, "answered", [&"info", 0])
	var pad: InputEventJoypadButton = InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_BACK
	pad.pressed = true
	controls.waiting = true
	controls._unhandled_input(pad)
	assert_signal_emit_count(controls, "answered", 3)
	assert_eq(TravelInput.event_action(pad), &"info")
	# #326：港内侧栏四行（中文20B3D第8..11行）提交 side_menu 0..3，不再忽略 /。
	var city: TravelInput = make_controls(false)
	watch_signals(city)
	var rows: Array[Key] = [KEY_SLASH, KEY_ASTERISK, KEY_PLUS, KEY_EQUAL]
	for index: int in rows.size():
		city.waiting = true
		city._unhandled_input(key_event(rows[index]))
		assert_signal_emitted_with_parameters(city, "answered", [&"side_menu", index])
	city.waiting = true
	city._unhandled_input(pad)
	assert_signal_emitted_with_parameters(city, "answered", [&"side_menu", 0])
	# 中文26208海上侧栏：* 为MENU27（organization）、+ 为MENU28（command）、= 为MENU29（menu）。
	for code: Key in [KEY_ASTERISK, KEY_KP_MULTIPLY]:
		assert_eq(TravelInput.event_action(key_event(code)), &"organization")
	for code: Key in [KEY_PLUS, KEY_KP_ADD]:
		assert_eq(TravelInput.event_action(key_event(code)), &"command")
	assert_eq(TravelInput.event_action(key_event(KEY_EQUAL)), &"fourth")


## APP-1：手柄肩键打开人事（MENU27）与指令（MENU28），只用手柄可以进入全部四行侧栏。
func test_shoulders_open_organization_and_command_rows_in_city_and_sea() -> void:
	var rows: Array[JoyButton] = [
		JOY_BUTTON_BACK, JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_START
	]
	var city: TravelInput = make_controls(false)
	watch_signals(city)
	for index: int in rows.size():
		var pad: InputEventJoypadButton = InputEventJoypadButton.new()
		pad.button_index = rows[index]
		pad.pressed = true
		city.waiting = true
		city._unhandled_input(pad)
		assert_signal_emitted_with_parameters(city, "answered", [&"side_menu", index])
	var sea: TravelInput = make_controls(true)
	watch_signals(sea)
	var expected: Array[StringName] = [&"info", &"organization", &"command", &"menu"]
	for index: int in rows.size():
		var pad: InputEventJoypadButton = InputEventJoypadButton.new()
		pad.button_index = rows[index]
		pad.pressed = true
		sea.waiting = true
		sea._unhandled_input(pad)
		assert_signal_emitted_with_parameters(sea, "answered", [expected[index], 0])


func make_controls(at_sea: bool = false) -> TravelInput:
	var controls: TravelInput = TravelInput.new()
	controls.sea = at_sea
	add_child_autofree(controls)
	return controls


func key_event(code: Key, pressed: bool = true) -> InputEventKey:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = code
	event.pressed = pressed
	return event


func axis_event(axis: JoyAxis, value: float) -> InputEventJoypadMotion:
	var event: InputEventJoypadMotion = InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = value
	return event


func test_keyboard_held_repeats_only_at_next_request_and_releases_while_busy() -> void:
	var controls: TravelInput = make_controls()
	watch_signals(controls)
	controls.waiting = true
	controls._unhandled_input(key_event(KEY_RIGHT))
	assert_signal_emit_count(controls, "answered", 1)
	assert_false(controls.waiting)
	assert_eq(controls.next_direction(Vector2i.ZERO), 1)
	controls._unhandled_input(key_event(KEY_RIGHT, false))
	assert_eq(controls.next_direction(Vector2i.ZERO), -1)


func test_two_stick_axes_produce_sea_diagonal_without_extra_queued_answer() -> void:
	var controls: TravelInput = make_controls(true)
	watch_signals(controls)
	controls.waiting = true
	controls._unhandled_input(axis_event(JOY_AXIS_LEFT_X, 0.8))
	controls._unhandled_input(axis_event(JOY_AXIS_LEFT_Y, -0.9))
	assert_signal_emit_count(controls, "answered", 1)
	assert_eq(controls.next_direction(Vector2i.ZERO), 1)
	controls._unhandled_input(axis_event(JOY_AXIS_LEFT_X, 0.0))
	assert_eq(controls.next_direction(Vector2i.ZERO), 0)
	controls._unhandled_input(axis_event(JOY_AXIS_LEFT_Y, 0.0))
	assert_eq(controls.next_direction(Vector2i.ZERO), -1)


func test_path_rejects_non_adjacent_position_instead_of_teleport_direction() -> void:
	var controls: TravelInput = make_controls()
	controls.path.assign([Vector2i(4, 0)])
	assert_eq(controls.next_direction(Vector2i.ZERO), -1)
	assert_true(controls.path.is_empty())


func test_path_rechecks_owner_query_after_obstacle_changes() -> void:
	var controls: TravelInput = make_controls()
	var blocked: Array[Vector2i] = []
	var query: Callable = func(cell: Vector2i) -> bool:
		return Rect2i(0, 0, 4, 2).has_point(cell) and cell not in blocked
	assert_true(controls.set_destination(Vector2i.ZERO, Vector2i(2, 0), query))
	blocked.append(Vector2i(1, 0))
	assert_eq(controls.next_direction(Vector2i.ZERO), -1)
	assert_true(controls.path.is_empty())


func test_stop_path_clears_pending_hold_and_destination() -> void:
	var controls: TravelInput = make_controls()
	controls.held = 2
	controls.path.assign([Vector2i.DOWN])
	controls.stop_path()
	assert_eq(controls.next_direction(Vector2i.ZERO), -1)


func test_map_mode_exposes_separate_confirm_cancel_and_direction() -> void:
	var controls: TravelInput = make_controls(true)
	assert_true(controls.has_method("set_map_mode"))
	if not controls.has_method("set_map_mode"):
		return
	watch_signals(controls)
	controls.call("set_map_mode", true)
	controls._unhandled_input(key_event(KEY_UP))
	controls._unhandled_input(key_event(KEY_ENTER))
	assert_signal_emitted_with_parameters(controls, "map_direction", [0])
	assert_signal_emitted(controls, "map_confirmed")
	assert_signal_not_emitted(controls, "answered")
	controls.call("set_map_mode", true)
	controls._unhandled_input(key_event(KEY_ESCAPE))
	assert_signal_emitted(controls, "map_cancelled")


func test_touch_button_wait_gate_and_release_during_animation() -> void:
	var controls: TravelInput = make_controls(true)
	watch_signals(controls)
	var button: Button = controls.find_child("direction_3", true, false) as Button
	assert_not_null(button)
	assert_true(button.custom_minimum_size.x >= 44 and button.custom_minimum_size.y >= 44)
	button.button_down.emit()
	assert_signal_not_emitted(controls, "answered")
	# 海上补间中按下：记住方向并发 interrupted，视图截断补间当帧交出（DEC-MOVE-CONTINUOUS）
	assert_eq(controls.held, 3)
	assert_signal_emitted_with_parameters(controls, "interrupted", [&"move", 3])
	controls.waiting = true
	button.button_down.emit()
	assert_signal_emitted_with_parameters(controls, "answered", [&"move", 3])
	assert_eq(controls.next_direction(Vector2i.ZERO), 3)
	button.button_up.emit()
	assert_eq(controls.next_direction(Vector2i.ZERO), -1)


func test_viewport_injected_dpad_press_release_and_map_touch_confirm() -> void:
	var controls: TravelInput = make_controls(true)
	watch_signals(controls)
	controls.waiting = true
	var event: InputEventJoypadButton = InputEventJoypadButton.new()
	event.button_index = JOY_BUTTON_DPAD_LEFT
	event.pressed = true
	Input.parse_input_event(event)
	await get_tree().process_frame
	assert_signal_emitted_with_parameters(controls, "answered", [&"move", 6])
	event = InputEventJoypadButton.new()
	event.button_index = JOY_BUTTON_DPAD_LEFT
	event.pressed = false
	Input.parse_input_event(event)
	await get_tree().process_frame
	assert_eq(controls.next_direction(Vector2i.ZERO), -1)
	controls.set_map_mode(true)
	var confirm: Button = controls.find_child("confirm", true, false) as Button
	await RealInput.press(self, confirm)
	assert_signal_emitted(controls, "map_confirmed")
	assert_false(controls.waiting)


func open_city_map() -> CityMapDef:
	var map: CityMapDef = CityMapDef.new()
	map.tiles.resize(96 * 96)
	map.tiles.fill(0)
	map.collision_meta = [0, 4, 8, 12]
	return map


func state_digest(state: GameState) -> String:
	return JSON.stringify(state.to_dict(), "", true).sha256_text()


func test_city_click_inputs_replay_same_core_state_and_rng_as_manual_directions() -> void:
	var controls: TravelInput = make_controls()
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var clicked: GameState = GameState.template_state(data)
	clicked.rng.main.seed_state = 12345
	var manual: GameState = GameState.from_dict(clicked.to_dict())
	var walk: CityWalkState = CityWalkState.new()
	walk.map = open_city_map()
	walk.relative = Vector2i(10, 10)
	var direct: CityWalkState = CityWalkState.new()
	direct.map = walk.map
	direct.relative = walk.relative
	var query: Callable = func(cell: Vector2i) -> bool:
		return not CityMapRules.is_blocked(walk.map, cell)
	assert_true(controls.set_destination(walk.position(), Vector2i(13, 11), query))
	var commands: Array[int] = []
	for ignored: int in 8:
		var direction: int = controls.next_direction(walk.position())
		if direction < 0:
			break
		commands.append(direction)
		assert_true(CityWalkRules.step(walk, direction))
		CityActorRules.update(walk, walk.map, clicked.rng.main)
	var manual_commands: Array[int] = [1, 1, 1, 2]
	for direction: int in manual_commands:
		assert_true(CityWalkRules.step(direct, direction))
		CityActorRules.update(direct, direct.map, manual.rng.main)
	assert_eq(commands, manual_commands)
	assert_eq(walk.position(), direct.position())
	assert_eq(walk.phase, direct.phase)
	assert_eq(state_digest(clicked), state_digest(manual))


## ACC-M05-NAV-C31
func test_sea_click_inputs_replay_fractional_moves_without_autopilot_or_rng_change() -> void:
	var controls: TravelInput = make_controls(true)
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var clicked: GameState = GameState.template_state(data)
	clicked.rng.main.seed_state = 12345
	var fleet: Fleet = clicked.player_fleet()
	fleet.world_x = 2
	fleet.world_y = 2
	fleet.fraction_x = 0
	fleet.fraction_y = 0
	var manual: GameState = GameState.from_dict(clicked.to_dict())
	var tiles: PackedByteArray = []
	tiles.resize(16 * 16)
	var map: WorldMapDef = WorldMapDef.new(16, 16, tiles)
	var query: Callable = func(cell: Vector2i) -> bool: return MoveRules.passable(map, cell)
	assert_true(controls.set_destination(Vector2i(2, 2), Vector2i(5, 5), query))
	var commands: Array[int] = []
	for ignored: int in 12:
		var direction: int = controls.next_direction(Vector2i(fleet.world_x, fleet.world_y))
		if direction < 0:
			break
		commands.append(direction)
		assert_true(MoveRules.step(fleet, map, direction, 40))
	var manual_commands: Array[int] = [3, 3, 3, 3, 3]
	for direction: int in manual_commands:
		assert_true(MoveRules.step(manual.player_fleet(), map, direction, 40))
	assert_eq(commands, manual_commands)
	assert_false(clicked.voyage.auto_navigation)
	assert_eq(clicked.rng.main.seed_state, 12345)
	assert_eq(state_digest(clicked), state_digest(manual))


func test_core_person_prompt_stops_input_assistance_at_view_boundary() -> void:
	var controls: TravelInput = make_controls()
	var walk: CityWalkState = CityWalkState.new()
	walk.map = open_city_map()
	walk.relative = Vector2i(10, 10)
	var actor: CityActor = CityActor.new()
	actor.slot = 0
	actor.position = Vector2i(11, 10)
	walk.actors.append(actor)
	var query: Callable = func(cell: Vector2i) -> bool:
		return not CityMapRules.is_blocked(walk.map, cell)
	assert_true(controls.set_destination(walk.position(), Vector2i(13, 10), query))
	var direction: int = controls.next_direction(walk.position())
	assert_false(CityWalkRules.step(walk, direction))
	assert_ne(walk.prompt_selector, 0)
	# core 的人物提示经视图边界取消辅助；输入层不订阅或更改业务。
	controls.stop_path()
	assert_eq(controls.next_direction(walk.position()), -1)
	assert_eq(walk.position(), Vector2i(10, 10))


func test_sea_keyboard_diagonal_and_keypad_cover_eight_directions() -> void:
	for index: int in TravelInput.DIRECTION_KEYS.size():
		assert_eq(
			TravelInput.direction_for(key_event(TravelInput.DIRECTION_KEYS[index]), true), index
		)
		assert_eq(TravelInput.direction_for(key_event(TravelInput.KEYPAD_KEYS[index]), true), index)
	var controls: TravelInput = make_controls(true)
	controls.waiting = true
	controls._unhandled_input(key_event(KEY_DOWN))
	controls._unhandled_input(key_event(KEY_LEFT))
	assert_eq(controls.next_direction(Vector2i.ZERO), 5)
	controls._unhandled_input(key_event(KEY_LEFT, false))
	assert_eq(controls.next_direction(Vector2i.ZERO), 4)
	controls._unhandled_input(key_event(KEY_DOWN, false))
	assert_eq(controls.next_direction(Vector2i.ZERO), -1)


func test_mouse_simulated_touch_button_uses_real_gui_and_stops_on_release() -> void:
	# 无头主视窗仅64×64；独立可见域避免GUT面板拦截，走真实GUI分发。
	var viewport: SubViewport = SubViewport.new()
	viewport.size = Vector2i(640, 360)
	add_child_autofree(viewport)
	var controls: TravelInput = TravelInput.new()
	viewport.add_child(controls)
	await get_tree().process_frame
	var button: Button = controls.find_child("direction_1", true, false) as Button
	var center: Vector2 = button.get_global_rect().get_center()
	watch_signals(controls)
	controls.waiting = true
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.position = center
	event.global_position = center
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	event.pressed = true
	viewport.push_input(event, true)
	await get_tree().process_frame
	assert_signal_emitted_with_parameters(controls, "answered", [&"move", 1])
	assert_eq(controls.next_direction(Vector2i.ZERO), 1)
	event = InputEventMouseButton.new()
	event.position = center
	event.global_position = center
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = false
	viewport.push_input(event, true)
	await get_tree().process_frame
	assert_eq(controls.next_direction(Vector2i.ZERO), -1)


func test_deferred_layout_after_detaching_does_not_access_missing_viewport() -> void:
	var controls: TravelInput = TravelInput.new()
	add_child(controls)
	remove_child(controls)
	# _ready已排队的延后布局仍会被调用，但节点已不属于视口。
	await get_tree().process_frame
	assert_false(controls.is_inside_tree())
	controls.free()


func test_current_on_later_path_cell_discards_prefix_before_choosing_heading() -> void:
	var controls: TravelInput = make_controls(true)
	controls.path.assign([Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0)])
	assert_eq(controls.next_direction(Vector2i(2, 0)), 2)
	assert_eq(controls.path, [Vector2i(3, 0)])


func test_touch_layout_uses_inset_safe_area_not_window_bottom() -> void:
	var controls: TravelInput = make_controls(true)
	var panel: GridContainer = controls._buttons.get_child(0) as GridContainer
	var safe: Rect2 = Rect2(80, 30, 600, 320)
	controls.layout_in_safe_rect(panel, safe)
	assert_true(safe.encloses(panel.get_rect()))
	assert_true(panel.position.x >= safe.position.x + 16)
	assert_true(panel.position.y + panel.size.y <= safe.end.y - 12)


## RC-056（RCW-0013）：航行两步之间点“航海”不丢，下一次等待输入时补交；暂停时清掉。
func test_sidebar_click_between_steps_is_delivered_at_next_wait() -> void:
	var input: TravelInput = TravelInput.new()
	add_child_autofree(input)
	input.sea = true
	var heard: Array[StringName] = []
	input.answered.connect(func(action: StringName, _value: int) -> void: heard.append(action))
	input.waiting = false
	input.action_pressed(&"menu")
	assert_eq(heard, [] as Array[StringName], "不在等待时先不交")
	input.waiting = true
	await get_tree().process_frame
	assert_eq(heard, [&"menu"] as Array[StringName], "下一次等待输入时补交")
	input.waiting = false
	input.action_pressed(&"menu")
	input.set_paused(true)
	input.set_paused(false)
	input.waiting = true
	await get_tree().process_frame
	assert_eq(heard.size(), 1, "暂停过就不再补交")


## RC-076：暂停期间视图重新打开等待门，解除暂停时不能被暂停前的旧值盖回去。
func test_wait_gate_opened_during_pause_survives_resume() -> void:
	var input: TravelInput = TravelInput.new()
	add_child_autofree(input)
	input.waiting = false
	input.set_paused(true)
	input.waiting = true
	assert_false(input.waiting, "暂停中不接输入")
	assert_true(input.is_waiting())
	input.set_paused(false)
	assert_true(input.waiting, "解除暂停后等待门保持打开")


## RC-056 复查（RCW-0013 第 94、103 阶段）：委任自动航行时每步大半时间不在等输入，点海面、Esc 被丢掉，
## 看起来像点击失灵。改为先记下，下一次等待输入时补交；只记最后一次点击，暂停时清掉，港内不记。
func test_sea_click_and_escape_between_steps_are_delivered_at_next_wait() -> void:
	var input: TravelInput = TravelInput.new()
	add_child_autofree(input)
	input.sea = true
	var targets: Array[Vector2] = []
	var heard: Array[StringName] = []
	input.target_selected.connect(func(point: Vector2) -> void: targets.append(point))
	input.answered.connect(func(action: StringName, _value: int) -> void: heard.append(action))
	input.waiting = false
	input._unhandled_input(_mouse(Vector2(40, 50), true))
	input._unhandled_input(_mouse(Vector2(40, 50), false))
	input._unhandled_input(_mouse(Vector2(300, 200), true))
	input._unhandled_input(_mouse(Vector2(300, 200), false))
	assert_eq(targets, [] as Array[Vector2], "不在等待时先不交")
	input.waiting = true
	await get_tree().process_frame
	assert_eq(targets, [Vector2(300, 200)] as Array[Vector2], "下一次等待输入时补交最后一次点击")
	input.waiting = false
	var escape: InputEventKey = InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.physical_keycode = KEY_ESCAPE
	escape.pressed = true
	input._unhandled_input(escape)
	input.waiting = true
	await get_tree().process_frame
	assert_eq(heard, [&"menu"] as Array[StringName], "Esc 补交为打开航海菜单")
	input.waiting = false
	input._unhandled_input(_mouse(Vector2(10, 10), true))
	input._unhandled_input(_mouse(Vector2(10, 10), false))
	input.set_paused(true)
	input.set_paused(false)
	input.waiting = true
	await get_tree().process_frame
	assert_eq(targets.size(), 1, "暂停过就不再补交")
	input.sea = false
	input.waiting = false
	input._unhandled_input(_mouse(Vector2(10, 10), true))
	input._unhandled_input(_mouse(Vector2(10, 10), false))
	input.waiting = true
	await get_tree().process_frame
	assert_eq(targets.size(), 1, "港内不记点击")


func _mouse(point: Vector2, pressed: bool) -> InputEventMouseButton:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = point
	event.pressed = pressed
	return event


## A2②：第四个直达键（F4 / =）在 HD 港内开“随身物”（side_menu 4），未开启时照旧开“行动”，海上开“航海”。
func test_fourth_key_opens_items_in_hd_port() -> void:
	var city: TravelInput = make_controls(false)
	city.city_items = true
	watch_signals(city)
	city.waiting = true
	city._unhandled_input(key_event(KEY_F4))
	assert_signal_emitted_with_parameters(city, "answered", [&"side_menu", 4])
	city.waiting = true
	city.action_pressed(&"system")
	assert_signal_emitted_with_parameters(city, "answered", [&"side_menu", 5])
	var sea: TravelInput = make_controls(true)
	sea.city_items = true
	watch_signals(sea)
	sea.waiting = true
	sea._unhandled_input(key_event(KEY_F4))
	assert_signal_emitted_with_parameters(sea, "answered", [&"menu", 0])


## RCW-0284：收起嵌套菜单后立即按 F4，补间结束时只重开一次航海，停船仍优先。
func test_fourth_key_reopens_sea_menu_after_tween() -> void:
	var sea: TravelInput = make_controls(true)
	watch_signals(sea)
	sea._unhandled_input(key_event(KEY_F4))
	assert_eq(sea._queued, &"menu")
	sea.waiting = true
	await wait_process_frames(2)
	assert_signal_emitted_with_parameters(sea, "answered", [&"menu", 0])
	assert_signal_emit_count(sea, "answered", 1)
	sea.steering.enabled = true
	sea.action_pressed(&"stop")
	sea._unhandled_input(key_event(KEY_F4))
	assert_eq(sea._queued, &"stop")


## A2 城市 07：点目标条（harbor_map）在港内提交侧栏第 6 项，直达海港地图。
func test_harbor_map_action_submits_side_menu_six_in_port() -> void:
	var city: TravelInput = make_controls(false)
	watch_signals(city)
	city.waiting = true
	city.action_pressed(&"harbor_map")
	assert_signal_emitted_with_parameters(city, "answered", [&"side_menu", 6])


## SUS-010：刚安排了延迟补交也能撤掉旧点击，不影响同帧显式下锚。
func test_stop_path_clears_queued_click_before_deferred_flush() -> void:
	var controls: TravelInput = make_controls(true)
	controls.waiting = false
	watch_signals(controls)
	var point: Vector2 = Vector2(640, 438)
	await RealInput.click(get_tree(), get_viewport(), point)
	assert_eq(controls._queued_target, point)
	controls.waiting = true
	controls.stop_path()
	assert_eq(controls._queued_target, TravelInput.NO_TARGET)
	await wait_process_frames(2)
	assert_signal_emit_count(controls, "target_selected", 0)
	controls.waiting = false
	controls.action_pressed(&"stop")
	controls.stop_path()
	controls.waiting = true
	await wait_process_frames(2)
	assert_signal_emitted_with_parameters(controls, "answered", [&"stop", 0])
