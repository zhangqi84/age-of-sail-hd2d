# 验收：ACC-M13-INPUT、ACC-X-DEVICE
# #298/#299独立审查回归：普通确认窗也不得绕过改键，非设施列表同样无滑轨。
extends GutTest

var host: GameUi


func before_each() -> void:
	GameInputBindings.reset()
	host = GameUi.new()
	host.text_service = TextService.load_from("res://content/text")
	add_child(host)
	watch_signals(host)


func after_each() -> void:
	host.release_for_quit()
	host.free()
	GameInputBindings.reset()
	await wait_process_frames(2)


func test_rebound_confirm_blocks_old_enter_in_yes_no_window() -> void:
	var key: InputEventKey = InputEventKey.new()
	key.keycode = KEY_Q
	var result: Dictionary = GameInputBindings.rebind({}, &"app_confirm", "keyboard", key)
	GameInputBindings.apply(result.keymaps)
	host.confirm(TextRef.ui("common.confirm"))
	await wait_process_frames(4)
	host._buttons[0].grab_focus()
	await _key(KEY_ENTER)
	assert_signal_emit_count(host, "answered", 0, "旧Enter不能提交Yes")
	await _key(KEY_Q)
	assert_signal_emit_count(host, "answered", 1)


func test_non_facility_overflow_hides_native_bar_and_reveals_whole_row() -> void:
	var spec: MenuSpec = MenuSpec.make(&"fleet.post")
	for index: int in 30:
		spec.options.append(MenuOption.make(index, TextRef.ui("common.confirm")))
	host.choose(spec)
	await wait_process_frames(5)
	assert_eq(host._scroll.vertical_scroll_mode, ScrollContainer.SCROLL_MODE_SHOW_NEVER)
	assert_false(host._scroll.get_v_scroll_bar().is_visible_in_tree())
	host._buttons[-1].grab_focus()
	await wait_process_frames(4)
	assert_true(host._whole_button_visible(host._buttons[-1]))


func test_raw_positive_stick_moves_down_and_updates_device_before_consuming() -> void:
	var spec: MenuSpec = MenuSpec.make(&"fixture.stick")
	for index: int in 3:
		spec.options.append(MenuOption.make(index, TextRef.ui("common.confirm")))
	host.choose(spec)
	await wait_process_frames(4)
	var motion: InputEventJoypadMotion = InputEventJoypadMotion.new()
	motion.axis = JOY_AXIS_LEFT_Y
	motion.axis_value = 1.0
	get_viewport().push_input(motion, true)
	await wait_process_frames(2)
	assert_eq(host._device, &"controller", "消费映射动作前仍须更新设备提示")
	assert_same(get_viewport().gui_get_focus_owner(), host._buttons[1], "正轴不能被反向松开分支吞掉")


func _key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = code
		event.pressed = pressed
		Input.parse_input_event(event)
		await wait_process_frames(2)
