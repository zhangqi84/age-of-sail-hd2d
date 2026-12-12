# gdlint: disable=max-public-methods
# 需求：REQ-M13-INPUT   验收：ACC-M13-INPUT、ACC-X-DEVICE
# #207：手柄焦点（焦点框可见、长列表跟随焦点翻页、方向按住连发）、F12/L3偏好、
# Android返回键语义、按键提示随手柄类型切换。只注入真实设备事件或引擎通知。
extends GutTest

var host: GameUi
var box: GameTextBox
var coordinator: GameUiCoordinator
var original_size: Vector2i
var answers: Array[Choice] = []
## UiScale 是全局静态量；协调器会按窗口重算（无头窗口 64×64 时算出 0.05），结束后原样还原（#575）。
var scale_state: Array[float] = []


func before_each() -> void:
	GameInputActions.register()
	original_size = get_window().size
	scale_state = [
		UiScale.factor,
		UiScale.device_factor,
		UiScale.viewport_factor,
		UiScale.user_factor,
		UiScale._previous_device_factor
	]
	get_window().size = Vector2i(1280, 720)
	host = GameUi.new()
	host.layer = 100
	box = GameTextBox.new()
	add_child_autofree(host)
	add_child_autofree(box)
	coordinator = GameUiCoordinator.new()
	coordinator.platform = DesktopPlatformServices.new()
	add_child_autofree(coordinator)
	var settings: AppSettings = AppSettings.new(MemorySaveBackend.new())
	coordinator.configure(
		host,
		box,
		settings,
		settings.load_settings(),
		"user://missing-m5c-pad-focus",
		ArtResolver.new("user://missing-m5c-pad-focus")
	)
	answers.clear()


func after_each() -> void:
	if host.active:
		host.release_for_quit()
	get_window().size = original_size
	# 协调器此时还没释放，会按还原后的窗口尺寸重算 UiScale；先让它算完，再原样还原。
	await get_tree().process_frame
	UiScale.factor = scale_state[0]
	UiScale.device_factor = scale_state[1]
	UiScale.viewport_factor = scale_state[2]
	UiScale.user_factor = scale_state[3]
	UiScale._previous_device_factor = scale_state[4]


func frames(count: int = 2) -> void:
	for index: int in count:
		await get_tree().process_frame


func pad(button: JoyButton, pressed: bool = true) -> void:
	var event: InputEventJoypadButton = InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = pressed
	Input.parse_input_event(event)
	await frames(1)


func tap_pad(button: JoyButton) -> void:
	await pad(button, true)
	await pad(button, false)


func stick_y(value: float) -> void:
	var motion: InputEventJoypadMotion = InputEventJoypadMotion.new()
	motion.axis = JOY_AXIS_LEFT_Y
	motion.axis_value = value
	Input.parse_input_event(motion)
	await frames(1)


func key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		Input.parse_input_event(event)
		await frames(1)


func ask(menu: MenuSpec) -> void:
	answers.append(await host.choose(menu))


func long_menu(rows: int) -> MenuSpec:
	var menu: MenuSpec = MenuSpec.make(&"test.long")
	for index: int in rows:
		menu.options.append(MenuOption.make(index, TextRef.ui("common.yes")))
	return menu


func focus_index() -> int:
	return host._buttons.find(get_viewport().gui_get_focus_owner())


## ACC-M13-INPUT-C04
func test_held_dpad_repeats_focus_moves_and_stops_on_release() -> void:
	# 连发计时只认下面手动喂的 delta：引擎每帧按真实帧时间也会调 _process，服务器负载高时
	# await 的那几帧会多攒出一次连发（全量偶发“[5] expected to equal [4]”）。
	coordinator.pad_repeat.set_process(false)
	ask(long_menu(12))
	await frames()
	assert_eq(focus_index(), 0)
	await pad(JOY_BUTTON_DPAD_DOWN, true)
	assert_eq(focus_index(), 1, "按下立即移动一格")
	assert_true(coordinator.pad_repeat.is_holding())
	# 未到首次延迟不连发。
	coordinator.pad_repeat._process(GameInputActions.REPEAT_DELAY * 0.5)
	await frames(1)
	assert_eq(focus_index(), 1)
	coordinator.pad_repeat._process(GameInputActions.REPEAT_DELAY * 0.5)
	await frames(1)
	assert_eq(focus_index(), 2, "达到首次延迟后连发一次")
	coordinator.pad_repeat._process(GameInputActions.REPEAT_INTERVAL * 2.0)
	await frames(1)
	assert_eq(focus_index(), 4, "之后按间隔连发")
	await pad(JOY_BUTTON_DPAD_DOWN, false)
	assert_false(coordinator.pad_repeat.is_holding(), "松开即停")
	coordinator.pad_repeat._process(1.0)
	await frames(1)
	assert_eq(focus_index(), 4)


## ACC-M13-INPUT-C04
func test_held_stick_repeats_and_dead_zone_releases() -> void:
	coordinator.pad_repeat.set_process(false)  # 同上：只认 repeat_once，不让真实帧时间连发。
	ask(long_menu(12))
	await frames()
	await stick_y(1.0)
	assert_eq(focus_index(), 1)
	coordinator.pad_repeat.repeat_once()
	await frames(1)
	assert_eq(focus_index(), 2)
	# 摇杆推住时的细微抖动不重置、不额外移动。
	await stick_y(0.95)
	assert_eq(focus_index(), 2)
	await stick_y(0.0)
	assert_false(coordinator.pad_repeat.is_holding())
	await stick_y(-1.0)
	assert_eq(focus_index(), 1, "反向推摇杆向上")
	await stick_y(0.0)


func test_repeat_only_while_interface_has_focus_navigation() -> void:
	assert_false(coordinator.repeat_allowed(), "没有菜单时不连发（城市/海上移动由TravelInput负责）")
	ask(long_menu(3))
	await frames()
	assert_true(coordinator.repeat_allowed())


func table_menu(rows: int) -> TableMenuSpec:
	var spec: TableMenuSpec = TableMenuSpec.new()
	spec.id = &"test.table"
	spec.title = TextRef.ui("common.confirm")
	spec.columns = [TextRef.ui("common.yes")]
	for index: int in rows:
		spec.options.append(MenuOption.make(index, TextRef.ui("common.yes")))
		spec.cells.append([TextRef.ui("common.yes")])
	return spec


## ACC-M13-INPUT-C04
func test_long_table_follows_focus_across_pages_with_dpad() -> void:
	ask(table_menu(40))
	await frames(3)
	var panel: ListPanel = host._table_panel
	assert_not_null(panel)
	var per_page: int = panel.rows_per_page
	assert_gt(panel.page_count(), 1, "需要多页才能验证跟随")
	assert_true(panel.buttons[0].has_focus())
	for step: int in per_page - 1:
		await tap_pad(JOY_BUTTON_DPAD_DOWN)
	assert_true(panel.buttons[per_page - 1].has_focus(), "移到本页最后一行")
	await tap_pad(JOY_BUTTON_DPAD_DOWN)
	assert_eq(panel.page, 1, "越过末行自动翻到下一页")
	assert_true(panel.buttons[0].has_focus(), "焦点落在新页首行")
	await tap_pad(JOY_BUTTON_DPAD_UP)
	assert_eq(panel.page, 0, "越过首行翻回上一页")
	assert_true(panel.buttons[per_page - 1].has_focus(), "焦点落在上一页末行")
	await tap_pad(JOY_BUTTON_A)
	assert_eq(answers.size(), 1)
	if answers.size() == 1:
		assert_eq(answers[0].value, per_page - 1)


## ACC-M13-INPUT-C04
func test_long_menu_scroll_follows_focus() -> void:
	get_window().size = Vector2i(1280, 400)
	ask(long_menu(20))
	await frames(3)
	for step: int in 19:
		await tap_pad(JOY_BUTTON_DPAD_DOWN)
	var last: Button = host._buttons[19]
	assert_true(last.has_focus())
	await frames(2)
	var visible: Rect2 = host._scroll.get_global_rect()
	assert_true(
		visible.encloses(last.get_global_rect()),
		"焦点行须滚入可见区 %s %s" % [visible, last.get_global_rect()]
	)


func test_f12_and_l3_toggle_preferences_and_restore_menu_focus() -> void:
	ask(long_menu(3))
	await frames()
	await tap_pad(JOY_BUTTON_DPAD_DOWN)
	var focused: Control = get_viewport().gui_get_focus_owner()
	await key(KEY_F12)
	assert_true(coordinator.preferences_panel.visible, "F12打开偏好")
	assert_false(host.active)
	await key(KEY_F12)
	assert_false(coordinator.preferences_panel.visible, "F12再按关闭")
	assert_true(host.active)
	assert_same(get_viewport().gui_get_focus_owner(), focused, "焦点回到原菜单行")
	await tap_pad(JOY_BUTTON_LEFT_STICK)
	assert_true(coordinator.preferences_panel.visible, "L3打开偏好")
	await tap_pad(JOY_BUTTON_B)
	assert_false(coordinator.preferences_panel.visible, "B关闭偏好")
	assert_true(host.active)
	assert_eq(answers.size(), 0, "开关偏好不回答菜单")


func test_settings_entry_only_on_title_and_function_menu() -> void:
	for id: StringName in [&"app.title", &"app.sea_options", &"test.other"]:
		ask(MenuSpec.make(id, [MenuOption.make(0, TextRef.ui("common.yes"))]))
		await frames()
		assert_eq(host._settings_button != null, id != &"test.other", String(id))
		host.release_for_quit()
		await frames(1)


func test_back_key_closes_panels_cancels_menus_and_asks_only_at_outermost() -> void:
	var quits: Array[bool] = []
	coordinator.quit_confirmed.connect(func() -> void: quits.append(true))
	var waiting: Array[bool] = [false]
	coordinator.step_input_waiting = func() -> bool: return waiting[0]
	# 偏好面板打开：返回键关闭面板。
	coordinator._open_preferences()
	coordinator.handle_back()
	assert_false(coordinator.preferences_panel.visible)
	# 普通可取消菜单：返回键等于取消。
	ask(long_menu(3))
	await frames()
	coordinator.handle_back()
	await frames()
	assert_eq(answers.size(), 1)
	if answers.size() == 1:
		assert_true(answers[0].cancelled, "菜单中返回键等于取消")
	assert_false(coordinator.quit_prompt.visible)
	# 标题菜单是最外层：询问退出，选否回到标题菜单。
	var title: MenuSpec = MenuSpec.make(
		&"app.title", [MenuOption.make(0, TextRef.ui("common.yes"))]
	)
	title.cancellable = false
	ask(title)
	await frames()
	coordinator.handle_back()
	assert_true(coordinator.quit_prompt.visible, "标题菜单询问退出")
	assert_false(host.active)
	coordinator.handle_back()
	assert_false(coordinator.quit_prompt.visible, "询问中再按返回等于否")
	assert_true(host.active)
	assert_eq(answers.size(), 1)
	host.release_for_quit()
	await frames()
	# 城市/海上逐步输入等待：询问退出，确认后发出退出信号。
	waiting[0] = true
	coordinator.handle_back()
	assert_true(coordinator.quit_prompt.visible)
	await RealInput.press(self, coordinator.quit_prompt.yes_button())
	assert_eq(quits, [true])
	# 对话中不是最外层，也不退出。
	waiting[0] = false
	box.active = true
	assert_false(coordinator.is_outermost())
	box.active = false


func test_button_layout_values_stay_in_platform_enum() -> void:
	assert_true(DesktopPlatformServices.new().button_layout() in PlatformServices.LAYOUTS)
	assert_true(MobilePlatformServices.new().button_layout() in PlatformServices.LAYOUTS)
	if Input.get_connected_joypads().is_empty():
		assert_eq(DesktopPlatformServices.new().button_layout(), &"keyboard")
		assert_eq(MobilePlatformServices.new().button_layout(), &"touch")
	var names: Dictionary = {
		"Xbox Series Controller": &"xbox",
		"XInput Gamepad (GLFW)": &"xbox",
		"PS5 Controller": &"playstation",
		"Sony DualSense Wireless Controller": &"playstation",
		"DualShock 4": &"playstation",
		"Nintendo Switch Pro Controller": &"nintendo",
		"Joy-Con (L/R)": &"nintendo",
		"": &"xbox",
	}
	for joy_name: String in names:
		var layout: StringName = PlatformServices.layout_for_joy_name(joy_name)
		var expected: StringName = names[joy_name]
		assert_eq(layout, expected, joy_name)
		assert_true(layout in PlatformServices.LAYOUTS)


func test_controller_hint_text_follows_pad_layout() -> void:
	ask(long_menu(2))
	await frames()
	await tap_pad(JOY_BUTTON_DPAD_DOWN)
	assert_eq(host.current_device(), &"controller")
	var expected: String = "input.controller_" + String(host.pad_layout())
	assert_eq(host.hint_key(), expected)
	assert_eq(host._hint.text, host.label(TextRef.ui(expected)))
	for layout: String in ["xbox", "playstation", "nintendo"]:
		var text: String = host.label(TextRef.ui("input.controller_" + layout))
		assert_false(text.begins_with("ui:"), "缺少按键提示文案：%s" % layout)
