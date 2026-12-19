# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：用户 2026-11-24：“在城市界面里，鼠标左键是走到目的地，右键是跑步到目的地”；键盘“默认走，按住跑”，
# 手柄、触屏按惯例各有切换。走 1.67 格/秒、跑 3.33 格/秒，只影响快慢与步态，规则仍按格结算。
extends GutTest

const HD2D_PORT: PackedScene = preload("res://game/scenes/hd2d/port.tscn")
const FRAME: float = 1.0 / 60.0
const RUN: float = Hd2dCityWalker.RUN_SPEED
const WALK: float = Hd2dCityWalker.RUN_SPEED * Hd2dCityWalker.WALK_PACE

var _now: int = 1000
var _factor: float = 1.0
var _was_default_run: bool = true


func before_each() -> void:
	Hd2dCityView.continuous_default = true
	_was_default_run = TravelInput.default_run
	TravelInput.default_run = false
	_now = 1000
	_factor = UiScale.factor
	UiScale.factor = 1.0


func after_each() -> void:
	Hd2dCityView.continuous_default = false
	TravelInput.default_run = _was_default_run
	Input.action_release(&"app_run")
	UiScale.factor = _factor


func _fixture() -> Array:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	assert_true(session.reset_title())
	var walk: CityWalkState = CityWalkState.new()
	walk.map = CityMapDef.new()
	walk.map.width = 48
	walk.map.height = 48
	walk.map.tiles.resize(48 * 48)
	walk.map.tiles.fill(0)
	walk.map.collision_meta = [0, 4, 8, 12]
	walk.port_id = 0
	walk.camera = Vector2i(4, 3)
	walk.relative = Vector2i(10, 10)
	session.ctx.services.city._walk = walk
	var stage: Node3D = HD2D_PORT.instantiate()
	add_child_autofree(stage)
	var view: Hd2dCityView = stage.get_node("View")
	view.configure(session, ArtResolver.new("user://missing-hd2d"), 1.0)
	view.enter(0, walk)
	view.controls.clock = func() -> int: return _now
	return [walk, view]


func _wait_input(view: Hd2dCityView) -> void:
	var wait: Callable = func() -> void: await view.request_input()
	wait.call()
	await get_tree().process_frame


func _key(view: Hd2dCityView, code: Key, pressed: bool, shift: bool = false) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	event.shift_pressed = shift
	view.controls._unhandled_input(event)


## 真实的 Shift 按键事件，经引擎按键状态。
func _shift(pressed: bool) -> void:
	GameInputActions.ensure()
	var event: InputEventKey = InputEventKey.new()
	event.keycode = KEY_SHIFT
	event.physical_keycode = KEY_SHIFT
	event.pressed = pressed
	# 实机按下 Shift 的事件自带 shift 标记，松开时没有。
	event.shift_pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _mouse(
	view: Hd2dCityView, button: MouseButton, cell: Vector2i, pressed: bool, emulated: bool = false
) -> void:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	if emulated:
		event.device = InputEvent.DEVICE_ID_EMULATION
	event.position = view.cell_screen_position(cell)
	event.global_position = event.position
	event.button_index = button
	event.pressed = pressed
	view.controls._unhandled_input(event)


func _click(view: Hd2dCityView, button: MouseButton, cell: Vector2i) -> void:
	_mouse(view, button, cell, true)
	_mouse(view, button, cell, false)


func _tap(view: Hd2dCityView, position: Vector2) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventScreenTouch = InputEventScreenTouch.new()
		event.position = position
		event.pressed = pressed
		view.controls._unhandled_input(event)


func _axis(view: Hd2dCityView, axis: JoyAxis, value: float) -> void:
	var event: InputEventJoypadMotion = InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = value
	view.controls._unhandled_input(event)


func _pad(view: Hd2dCityView, button: JoyButton, pressed: bool) -> void:
	var event: InputEventJoypadButton = InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = pressed
	view.controls._unhandled_input(event)


## 走几帧后的速度（格/秒）；无 _pump 替身时跨格后重武装 waiting 以模拟真实城市循环。
func _speed(view: Hd2dCityView, frames: int = 4) -> float:
	for frame: int in frames:
		view.controls.waiting = true
		view._walk_frame(FRAME)
	view.controls.waiting = true
	return view.walker.body.velocity.length()


func test_left_click_walks_right_click_runs_and_click_again_changes_gear() -> void:
	var parts: Array = _fixture()
	var walk: CityWalkState = parts[0]
	var view: Hd2dCityView = parts[1]
	await _wait_input(view)
	var goal: Vector2i = walk.position() + Vector2i(6, 0)
	_click(view, MOUSE_BUTTON_LEFT, goal)
	assert_true(view.walker.follower.active())
	assert_almost_eq(_speed(view), WALK, 0.01, "左键走")
	_click(view, MOUSE_BUTTON_RIGHT, goal)
	assert_almost_eq(_speed(view), RUN, 0.01, "途中右键升跑")
	_click(view, MOUSE_BUTTON_LEFT, goal)
	assert_almost_eq(_speed(view, 1), WALK, 0.01, "途中左键当帧落回走")
	view.leave()


func test_right_click_needs_its_own_press_and_never_cancels() -> void:
	var parts: Array = _fixture()
	var walk: CityWalkState = parts[0]
	var view: Hd2dCityView = parts[1]
	await _wait_input(view)
	watch_signals(view.controls)
	var goal: Vector2i = walk.position() + Vector2i(6, 0)
	_mouse(view, MOUSE_BUTTON_RIGHT, goal, false)
	assert_false(view.walker.follower.active(), "漏下来的右键松开不算")
	_mouse(view, MOUSE_BUTTON_LEFT, goal, true)
	_mouse(view, MOUSE_BUTTON_RIGHT, goal, false)
	assert_false(view.walker.follower.active(), "左键按下不替右键武装")
	_mouse(view, MOUSE_BUTTON_LEFT, goal, false)
	view.stop_path()
	_mouse(view, MOUSE_BUTTON_RIGHT, goal, true)
	view.controls.set_paused(true)
	view.controls.set_paused(false)
	_mouse(view, MOUSE_BUTTON_RIGHT, goal, false)
	assert_false(view.walker.follower.active(), "按下后开过面板，松开作废")
	_click(view, MOUSE_BUTTON_RIGHT, goal)
	assert_true(view.walker.follower.active())
	assert_signal_emit_count(view.controls, "answered", 0, "城市右键不再当取消")
	view.leave()


func test_arrows_walk_and_shift_runs_changing_gear_same_frame() -> void:
	var parts: Array = _fixture()
	var view: Hd2dCityView = parts[1]
	await _wait_input(view)
	_key(view, KEY_RIGHT, true)
	assert_almost_eq(_speed(view), WALK, 0.01, "默认走")
	_shift(true)
	assert_almost_eq(_speed(view), RUN, 0.01, "按住 Shift 跑")
	_shift(false)
	assert_almost_eq(_speed(view, 1), WALK, 0.01, "松开 Shift 当帧落回走")
	_key(view, KEY_RIGHT, false)
	assert_eq(view.controls.move_vector(), Vector2.ZERO)
	view.leave()


func test_arrow_pressed_while_shift_is_held_still_moves() -> void:
	var parts: Array = _fixture()
	var view: Hd2dCityView = parts[1]
	await _wait_input(view)
	_shift(true)
	_key(view, KEY_DOWN, true, true)
	assert_eq(view.controls.move_vector(), Vector2.DOWN, "带 Shift 的方向键照样算方向")
	assert_almost_eq(_speed(view), RUN, 0.01)
	_shift(false)
	_key(view, KEY_DOWN, false)
	assert_eq(view.controls.move_vector(), Vector2.ZERO, "先松 Shift 再松方向键不会卡住")
	var held: InputEventKey = InputEventKey.new()
	held.keycode = KEY_LEFT
	held.pressed = true
	held.ctrl_pressed = true
	assert_eq(TravelInput.direction_for(held, false), 3, "改绑成 Ctrl 时带 Ctrl 的方向键照样算方向")
	assert_eq(TravelInput.direction_for(held, true), -1, "海上不变")
	_key(view, KEY_8, true, true)
	assert_eq(view.controls.move_vector(), Vector2.ZERO, "Shift 加数字键不算方向")
	view.leave()


func test_default_run_flips_keyboard_and_pad_only() -> void:
	TravelInput.default_run = true
	var parts: Array = _fixture()
	var walk: CityWalkState = parts[0]
	var view: Hd2dCityView = parts[1]
	await _wait_input(view)
	_key(view, KEY_RIGHT, true)
	assert_true(view.controls.running(), "默认跑步：方向键跑")
	_shift(true)
	assert_false(view.controls.running(), "按住 Shift 改走")
	_shift(false)
	_key(view, KEY_RIGHT, false)
	_pad(view, JOY_BUTTON_DPAD_RIGHT, true)
	assert_true(view.controls.running(), "十字键同理")
	_axis(view, JOY_AXIS_TRIGGER_RIGHT, 1.0)
	assert_false(view.controls.running())
	_axis(view, JOY_AXIS_TRIGGER_RIGHT, 0.0)
	_pad(view, JOY_BUTTON_DPAD_RIGHT, false)
	_axis(view, JOY_AXIS_LEFT_X, 0.4)
	assert_false(view.controls.running(), "摇杆不受影响")
	_axis(view, JOY_AXIS_LEFT_X, 0.0)
	_click(view, MOUSE_BUTTON_LEFT, walk.position() + Vector2i(6, 0))
	assert_almost_eq(_speed(view), WALK, 0.01, "鼠标左键不受影响")
	view.leave()


func test_dpad_runs_while_right_trigger_is_held_with_hysteresis() -> void:
	var parts: Array = _fixture()
	var view: Hd2dCityView = parts[1]
	await _wait_input(view)
	_pad(view, JOY_BUTTON_DPAD_RIGHT, true)
	assert_almost_eq(_speed(view), WALK, 0.01)
	_axis(view, JOY_AXIS_TRIGGER_RIGHT, 0.45)
	assert_false(view.controls.running(), "没到 0.5 不算按下")
	_axis(view, JOY_AXIS_TRIGGER_RIGHT, 0.5)
	assert_almost_eq(_speed(view), RUN, 0.01)
	_axis(view, JOY_AXIS_TRIGGER_RIGHT, 0.42)
	assert_true(view.controls.running(), "回差内仍是跑")
	_axis(view, JOY_AXIS_TRIGGER_RIGHT, 0.39)
	assert_false(view.controls.running())
	view.leave()


func test_stick_has_two_gears_with_hysteresis() -> void:
	var parts: Array = _fixture()
	var view: Hd2dCityView = parts[1]
	await _wait_input(view)
	_axis(view, JOY_AXIS_LEFT_X, 0.15)
	assert_eq(view.controls.move_vector(), Vector2.ZERO, "死区")
	_axis(view, JOY_AXIS_LEFT_X, 0.25)
	assert_almost_eq(_speed(view), WALK, 0.01, "轻推走，不随幅度变快慢")
	_axis(view, JOY_AXIS_LEFT_X, 0.7)
	assert_false(view.controls.running())
	_axis(view, JOY_AXIS_LEFT_X, 0.75)
	assert_almost_eq(_speed(view), RUN, 0.01)
	_axis(view, JOY_AXIS_LEFT_X, 0.66)
	assert_true(view.controls.running(), "回差内仍是跑")
	_axis(view, JOY_AXIS_LEFT_X, 0.64)
	assert_almost_eq(_speed(view, 1), WALK, 0.01)
	view.leave()


func test_double_tap_runs_and_first_tap_starts_at_once() -> void:
	var parts: Array = _fixture()
	var walk: CityWalkState = parts[0]
	var view: Hd2dCityView = parts[1]
	await _wait_input(view)
	var point: Vector2 = view.cell_screen_position(walk.position() + Vector2i(6, 0))
	_tap(view, point)
	assert_true(view.walker.follower.active(), "第一击当场起步")
	assert_almost_eq(_speed(view), WALK, 0.01)
	UiScale.factor = 1.0
	_now += 250
	_tap(view, point + Vector2(0.5, 0))
	assert_true(view.controls.target_run, "0.25 秒内、近旁的第二击算双击")
	assert_almost_eq(_speed(view), RUN, 0.01, "第二击升跑")
	_now += 301
	_tap(view, point)
	assert_almost_eq(_speed(view, 1), WALK, 0.01, "过了 0.3 秒算新的单击")
	_now += 100
	_tap(view, point + Vector2(-UiScale.px(49.0), 0))
	assert_false(view.controls.target_run, "离得太远不算双击")
	view.leave()


## project.godot 没关 emulate_mouse_from_touch：一下触摸会另带一对设备号为 DEVICE_ID_EMULATION 的左键。
## 引擎先发触摸、后发模拟鼠标；模拟的不算，否则双击的跑会被盖回走。
func test_mouse_emulated_from_touch_is_ignored() -> void:
	var parts: Array = _fixture()
	var walk: CityWalkState = parts[0]
	var view: Hd2dCityView = parts[1]
	await _wait_input(view)
	watch_signals(view.controls)
	var cell: Vector2i = walk.position() + Vector2i(6, 0)
	var point: Vector2 = view.cell_screen_position(cell)
	for turn: int in 2:
		_tap(view, point)
		_mouse(view, MOUSE_BUTTON_LEFT, cell, true, true)
		_mouse(view, MOUSE_BUTTON_LEFT, cell, false, true)
		_now += 100
	assert_signal_emit_count(view.controls, "target_selected", 2, "两下触摸只算两次")
	assert_almost_eq(_speed(view), RUN, 0.01)
	view.leave()


## 经引擎真实分发：触摸确实另出一次模拟左键（不假设，量出来），走跑判定不受它影响。
func test_engine_touch_dispatch_counts_once() -> void:
	var parts: Array = _fixture()
	var walk: CityWalkState = parts[0]
	var view: Hd2dCityView = parts[1]
	await _wait_input(view)
	watch_signals(view.controls)
	var point: Vector2 = view.cell_screen_position(walk.position() + Vector2i(6, 0))
	for pressed: bool in [true, false]:
		var event: InputEventScreenTouch = InputEventScreenTouch.new()
		event.position = point
		event.pressed = pressed
		Input.parse_input_event(event)
	Input.flush_buffered_events()
	await get_tree().process_frame
	assert_signal_emit_count(view.controls, "target_selected", 1, "一下触摸只选一次")
	view.leave()


## 同一条路走与跑：规则状态一致，只差用时。
func test_walk_and_run_settle_the_same_rules_and_differ_only_in_time() -> void:
	for pair: Array in [["left", "right"], ["key", "shift"]]:
		var slow_mode: String = pair[0]
		var fast_mode: String = pair[1]
		var slow: Dictionary = await _travel(slow_mode)
		var fast: Dictionary = await _travel(fast_mode)
		var slow_frames: int = slow["frames"]
		var fast_frames: int = fast["frames"]
		var slow_cells: Array = slow["cells"]
		var fast_cells: Array = fast["cells"]
		assert_eq(slow_cells, fast_cells, "规则结果相同：cells")
		var slow_direction: int = slow["direction"]
		var fast_direction: int = fast["direction"]
		assert_eq(slow_direction, fast_direction, "规则结果相同：direction")
		assert_almost_eq(
			slow_frames / float(fast_frames),
			1.0 / Hd2dCityWalker.WALK_PACE,
			0.35,
			"走的用时约为跑的 2.5 倍（DEC-CITY-RUN-18X）"
		)


## DEC-CITY-RUN-18X：跑步提速至 6.0 格/秒（原 3.33 的 1.8 倍），慢走 2.4 格/秒严格低于奔跑动画门槛 3.0。
func test_city_speed_tiers_keep_walk_and_run_animations_distinct() -> void:
	assert_almost_eq(RUN, 6.0, 0.001, "港内跑步 6.0 格/秒")
	assert_almost_eq(WALK, 2.4, 0.001, "港内慢走 2.4 格/秒")
	assert_lt(WALK, 3.0, "慢走低于奔跑动画门槛 run_min_speed_mps=3.0")
	assert_gt(RUN, 3.0, "跑步高于奔跑动画门槛")


func _travel(mode: String) -> Dictionary:
	var parts: Array = _fixture()
	var walk: CityWalkState = parts[0]
	var view: Hd2dCityView = parts[1]
	var cells: Array[Vector2i] = [walk.position()]
	var running: Array[bool] = [true]
	_pump(view, walk, running, cells)
	await get_tree().process_frame
	var goal: Vector2i = walk.position() + Vector2i(6, 0)
	match mode:
		"left":
			_click(view, MOUSE_BUTTON_LEFT, goal)
		"right":
			_click(view, MOUSE_BUTTON_RIGHT, goal)
		"shift":
			_shift(true)
			_key(view, KEY_RIGHT, true, true)
		_:
			_key(view, KEY_RIGHT, true)
	var frames: int = 0
	while walk.position() != goal and frames < 400:
		view._walk_frame(FRAME)
		frames += 1
	_shift(false)
	assert_eq(walk.position(), goal, "%s 走到" % mode)
	running[0] = false
	view.leave()
	return {"cells": cells, "direction": walk.direction, "frames": frames}


## 城市流程的替身：等视图交来的移动，走一步规则，再发 city.moved。
func _pump(
	view: Hd2dCityView, walk: CityWalkState, running: Array[bool], cells: Array[Vector2i]
) -> void:
	while running[0]:
		var command: CityCommand = await view.request_input()
		if command.action != &"move":
			if command.cancelled:
				return
			continue
		var event: GameEvent = GameEvent.new()
		event.type = &"city.moved"
		event.data = {"moved": CityWalkRules.step(walk, command.value)}
		view.on_event(event)
		cells.append(walk.position())
