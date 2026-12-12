# 验收：无（RC-278，RCW-0159：城内用鼠标开关设置后，齿轮下的“显示偏好”提示一直挂着）
# 真实输入事件经视口分发：鼠标点齿轮、在别处点“返回”后焦点被还回齿轮，提示不挂出；
# 鼠标离开即收起。用键盘、手柄把焦点移到齿轮时提示照常显示。
extends GutTest

var _host: Control
var _window_size: Vector2i
var _button: Button
var _gear: PreferenceGear


func before_each() -> void:
	GameInputActions.ensure()
	# 无头窗口默认很小，齿轮在右上角会落到窗外；按 1280×720 摆。
	_window_size = get_window().size
	get_window().size = Vector2i(1280, 720)
	_host = Control.new()
	_host.size = Vector2(1280, 720)
	add_child_autofree(_host)
	_button = Button.new()
	_host.add_child(_button)
	_gear = PreferenceGear.new(_button, ArtResolver.new(), _host)
	_gear.apply(true, "显示偏好")
	_button.position = Vector2(1180, 16)
	await wait_process_frames(2)


func after_each() -> void:
	get_window().size = _window_size


func _mouse(at: Vector2, click: bool = false) -> void:
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	get_viewport().push_input(motion)
	await wait_process_frames(2)
	if not click:
		return
	for down: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		event.position = at
		event.global_position = at
		get_viewport().push_input(event)
		await wait_process_frames(2)


func test_focus_returned_after_mouse_close_does_not_show_tip() -> void:
	var gear_at: Vector2 = _button.get_global_rect().get_center()
	await _mouse(gear_at)
	assert_true(_gear.tip.visible, "悬停显示提示")
	await _mouse(gear_at, true)
	assert_false(_gear.tip.visible, "点过齿轮后收起")
	# 设置页打开时抢走焦点；鼠标在设置页上点“返回”，关掉后焦点还回齿轮。
	_button.release_focus()
	await _mouse(Vector2(640, 400), true)
	_button.grab_focus()
	await wait_process_frames(2)
	assert_false(_gear.tip.visible, "鼠标关掉设置后焦点还回齿轮，提示不挂出")
	await _mouse(Vector2(300, 500))
	assert_false(_gear.tip.visible, "鼠标走远仍不显示")
	await _mouse(gear_at)
	assert_true(_gear.tip.visible, "再悬停照常显示")
	await _mouse(Vector2(300, 500))
	assert_false(_gear.tip.visible, "指针离开当场收起")


func test_keyboard_focus_still_shows_tip() -> void:
	await _mouse(Vector2(300, 500))
	var key: InputEventKey = InputEventKey.new()
	key.keycode = KEY_DOWN
	key.pressed = true
	Input.parse_input_event(key)
	await wait_process_frames(2)
	_button.grab_focus()
	await wait_process_frames(2)
	assert_true(_gear.tip.visible, "键盘移焦点到齿轮时显示提示")
	# 松开“下”键：不松开会让 ui_down 一直按着，同一进程里后面的输入框拿焦点不进编辑（#1328 复验）。
	key.pressed = false
	Input.parse_input_event(key)
	await wait_process_frames(1)
