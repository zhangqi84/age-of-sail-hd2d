# 需求：REQ-M13-INPUT   验收：ACC-M13-INPUT、ACC-X-DEVICE
# #163第11项：无原版素材的ScreenTouch确认重入调查；不修改生产输入。
extends GutTest

var _finished: int = 0
var _box: GameTextBox
var _sequence_done: bool = false
var _original_size: Vector2i
var _immediate_render: bool = false
var _closing: bool = false


func before_each() -> void:
	GameInputActions.register()
	_original_size = get_tree().root.size
	get_tree().root.size = Vector2i(1280, 720)
	_finished = 0
	_sequence_done = false
	_immediate_render = false
	_closing = false
	_box = GameTextBox.new()
	_box.speed = 0
	add_child_autofree(_box)


func after_each() -> void:
	_closing = true
	_box.release_for_quit()
	await get_tree().process_frame
	get_tree().root.size = _original_size


func _sequence() -> void:
	for index: int in 3:
		var text: FormattedText = FormattedText.new()
		text.text = "synthetic message %d" % index
		if _immediate_render:
			_box.present(text)
			_box.tick(0.0)
			await _box.finished
		else:
			await _box.present(text)
		_finished += 1
		if _closing:
			return
	_sequence_done = true


func _begin() -> void:
	_sequence.call_deferred()
	for index: int in 5:
		await get_tree().process_frame
	_box.tick(0.0)


func _touch(point: Vector2, pressed: bool) -> void:
	var event: InputEventScreenTouch = InputEventScreenTouch.new()
	event.index = 0
	event.position = point
	event.pressed = pressed
	Input.parse_input_event(event)


func test_button_touch_release_does_not_confirm_next_message() -> void:
	await _begin()
	var button: Button = _box._panel.find_children("*", "Button", true, false)[0]
	var point: Vector2 = button.get_global_rect().get_center()
	_touch(point, true)
	await get_tree().process_frame
	_touch(point, false)
	await get_tree().process_frame
	assert_eq(_finished, 1)
	assert_true(_box.active)
	assert_eq(_box._text.text, "synthetic message 1")


func test_same_frame_touch_pair_does_not_confirm_twice() -> void:
	await _begin()
	var button: Button = _box._panel.find_children("*", "Button", true, false)[0]
	var point: Vector2 = button.get_global_rect().get_center()
	_touch(point, true)
	_touch(point, false)
	await get_tree().process_frame
	assert_eq(_finished, 1)
	assert_true(_box.active)
	assert_eq(_box._text.text, "synthetic message 1")


func test_background_native_touch_is_at_most_one_confirmation() -> void:
	await _begin()
	_touch(Vector2(2, 2), true)
	await get_tree().process_frame
	_touch(Vector2(2, 2), false)
	await get_tree().process_frame
	# 背景原生触点可能因平台鼠标合成配置不产生确认；禁止越过两条。
	assert_lte(_finished, 1)
	assert_true(_box.active)


func test_game_ui_device_switch_and_two_contacts_keep_message_order() -> void:
	var host: GameUi = GameUi.new()
	add_child_autofree(host)
	var devices: Array[StringName] = []
	host.device_changed.connect(
		func(device: StringName) -> void:
			devices.append(device)
			_box._layout()
	)
	await _begin()
	for expected_finished: int in [1, 2]:
		_box.tick(0.0)
		var button: Button = _box._panel.find_children("*", "Button", true, false)[0]
		var point: Vector2 = button.get_global_rect().get_center()
		_touch(point, true)
		await get_tree().process_frame
		_touch(point, false)
		await get_tree().process_frame
		assert_eq(_finished, expected_finished)
		assert_true(_box.active)
	assert_true(&"touch" in devices)
	assert_eq(_box._text.text, "synthetic message 2")


func test_travel_press_opens_text_and_release_preserves_it() -> void:
	_immediate_render = true
	# 桌面版默认不显示屏幕方向键；这里测的是触屏设备上的按键，显式打开。
	var shown: bool = TravelInput.show_touch_panel
	TravelInput.show_touch_panel = true
	var travel: TravelInput = TravelInput.new()
	add_child_autofree(travel)
	TravelInput.show_touch_panel = shown
	# GUT运行器有自己的GUI，抬高测试触点层避免被测试工具截获。
	travel._buttons.layer = 12
	travel.waiting = true
	travel.answered.connect(
		func(_action: StringName, _value: int) -> void:
			travel._buttons.hide()
			_sequence()
	)
	for index: int in 5:
		await get_tree().process_frame
	var button: Button = travel.find_child("direction_0", true, false) as Button
	assert_not_null(button)
	var point: Vector2 = button.get_global_rect().get_center()
	_touch(point, true)
	await get_tree().process_frame
	_touch(point, false)
	await get_tree().process_frame
	assert_true(_box.active)
	assert_eq(_finished, 0)
	if _box._text != null:
		assert_eq(_box._text.text, "synthetic message 0")
