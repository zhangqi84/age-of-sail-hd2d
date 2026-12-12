# 验收：ACC-M13-INPUT、ACC-X-DEVICE
# PR297第二轮：机关滚动、常显返回与状态设置不改变原菜单选择值。
extends HdReleaseTest

var original_size: Vector2i


func before_each() -> void:
	await super.before_each()
	original_size = get_window().size
	get_window().size = Vector2i(1280, 720)
	UiScale.configure(1.0, 100, Vector2(1280, 720))
	await get_tree().process_frame


func after_each() -> void:
	get_window().size = original_size
	UiScale.configure(1.0, 100)
	await get_tree().process_frame
	await super.after_each()


func test_long_menu_pins_back_and_uses_frame_controls_without_scrollbar() -> void:
	# C1 第二步：HD 行距比像素皮肤小，16 行才保证有下一页。
	var host: GameUi = _menu(16)
	await wait_process_frames(5)
	assert_null(host._settings_button, "设置不再插入原版命令列")
	assert_true(host._panel.get_global_rect().encloses(host._facility_back.get_global_rect()))
	assert_true(host._facility_back.is_visible_in_tree())
	assert_gt(host._facility_back.modulate.a, 0.0)
	assert_ne(host._facility_back.get_parent(), host._list, "返回固定在滚动区下方")
	assert_false(host._scroll.get_v_scroll_bar().is_visible_in_tree(), "不显示引擎滑轨")
	var down: Button = host._root.find_child("FacilityScrollDown", true, false) as Button
	assert_not_null(down, "嵌入式铆扣以透明44pt热区接管翻页")
	if down != null:
		await RealInput.press(self, down)
		await wait_process_frames(3)
		assert_gt(host._scroll.scroll_vertical, 0)
		assert_true(host._panel.get_global_rect().encloses(host._facility_back.get_global_rect()))
		for button: Button in host._buttons:
			if button.modulate.a > 0:
				assert_true(
					host._scroll.get_global_rect().grow(0.05).encloses(button.get_global_rect())
				)
	host.release_for_quit()
	host.free()


func test_keyboard_up_from_pinned_back_reaches_last_original_command() -> void:
	var host: GameUi = _menu(8)
	await wait_process_frames(5)
	host._facility_back.grab_focus()
	var up: InputEventAction = InputEventAction.new()
	up.action = &"app_up"
	up.pressed = true
	host._unhandled_input(up)
	await wait_process_frames(4)
	assert_same(get_viewport().gui_get_focus_owner(), host._buttons[-1])
	assert_true(host._whole_button_visible(host._buttons[-1]))
	assert_true(host._panel.get_global_rect().encloses(host._facility_back.get_global_rect()))
	host.release_for_quit()
	host.free()


func test_facility_projection_after_menu_build_still_pins_and_hits_back() -> void:
	var host: GameUi = _menu(8, false)
	await wait_process_frames(3)
	host.facility_view.open_facility(ArtResolver.new(), &"market", 0, "港口", "交易所", "", 1)
	host._layout()
	await wait_process_frames(5)
	var back: Button = host._facility_back
	assert_same(back.get_parent(), host._menu_column)
	assert_gt(back.modulate.a, 0.0)
	assert_same(host._facility_button_at(back.get_global_rect().get_center()), back)
	var answers: Array[Choice] = []
	host.answered.connect(func(choice: Choice) -> void: answers.append(choice))
	for pressed: bool in [true, false]:
		var event: InputEventScreenTouch = InputEventScreenTouch.new()
		event.position = back.get_global_rect().get_center()
		event.index = 0
		event.pressed = pressed
		host._input(event)
	assert_eq(answers.size(), 1)
	if not answers.is_empty():
		assert_true(answers[0].cancelled)
	host.release_for_quit()
	host.free()


func _menu(count: int, early_projection: bool = true) -> GameUi:
	var host: GameUi = GameUi.new()
	add_child(host)
	var local_theme: Theme = Theme.new()
	local_theme.default_font = FontResolver.new().resolve(&"zh_Hans")
	UiSkin.apply(local_theme, ArtResolver.new())
	host._root.theme = local_theme
	host.text_service = TextService.load_from("res://content/text")
	if early_projection:
		host.facility_view.open_facility(ArtResolver.new(), &"market", 0, "港口", "交易所", "", 1)
	var spec: MenuSpec = MenuSpec.make(&"facility.market")
	for index: int in count:
		spec.options.append(MenuOption.make(100 + index, TextRef.ui("common.confirm")))
	host.choose(spec)
	return host
