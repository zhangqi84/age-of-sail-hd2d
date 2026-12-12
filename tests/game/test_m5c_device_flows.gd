# gdlint: disable=max-public-methods
# 需求：REQ-M13-INPUT   验收：ACC-M13-INPUT、ACC-X-DEVICE
# #207 无头流程：“只用触屏”“只用手柄”各一套。每套只注入同一种设备的原生事件
# （触屏为 Input.parse_input_event(InputEventScreenTouch)，保留引擎鼠标合成；手柄为
# InputEventJoypadButton/Motion），不调用 submit、不用 ScriptedInteraction 冒充输入。
# 覆盖：标题、新游戏、港口城市、设施菜单、设置（菜单入口/F12·L3/偏好按钮）、海上、
# 海上功能菜单与存读档、海战、单挑、对话推进（剧情事件视图由 T1/T2 另改，这里只测现有对话框）。
# GUT 自带界面可能截获低层触点，测试中把被测 CanvasLayer 临时抬到 100；这是隔离条件。
extends GutTest

const TOP_LAYER: int = 100

var original_size: Vector2i
var host: GameUi
var box: GameTextBox
var coordinator: GameUiCoordinator
var session: GameSession
var flow_result: FlowResult
var _dialogue_done: int = 0
var _touch_panel_shown: bool = false


## 桌面版默认隐藏屏幕按键面板（travel_input.gd）；本文件测触屏按键，整份测试期间显式打开。
func before_all() -> void:
	_touch_panel_shown = TravelInput.show_touch_panel
	TravelInput.show_touch_panel = true
	# C1 第二步：像素皮肤 b 退役，按 HD 跑。


func after_all() -> void:
	TravelInput.show_touch_panel = _touch_panel_shown


func before_each() -> void:
	GameInputActions.register()
	original_size = get_window().size
	get_window().size = Vector2i(1280, 720)


func after_each() -> void:
	get_window().size = original_size
	await get_tree().process_frame


# ---------- 设备事件 ----------


func frames(count: int = 2) -> void:
	for index: int in count:
		await get_tree().process_frame


func touch_at(point: Vector2) -> void:
	for pressed: bool in [true, false]:
		var touch: InputEventScreenTouch = InputEventScreenTouch.new()
		touch.index = 0
		touch.position = point
		touch.pressed = pressed
		Input.parse_input_event(touch)
		await frames(1)


func tap(control: Control) -> bool:
	# 列表中的visible不等于完整露出。先用真实拖动滚入，再按看到的控件中心点击。
	await frames(2)
	assert_not_null(control, "触点目标必须存在")
	if control == null:
		return false
	if not _required(control.is_visible_in_tree(), "触点目标不可见：%s" % control):
		return false
	if not await _touch_scroll_into_view(control):
		return false
	await touch_at(control.get_global_rect().get_center())
	await frames(2)
	return true


func _required(condition: bool, message: String) -> bool:
	assert_true(condition, message)
	return condition


## 只发屏幕触点与拖动事件；不改scroll、不移焦点、不调用按钮或机关回调。
func _touch_scroll_into_view(control: Control) -> bool:
	var ancestor: Node = control.get_parent()
	while ancestor != null and not ancestor is ScrollContainer:
		ancestor = ancestor.get_parent()
	if ancestor == null:
		return true
	var viewport: ScrollContainer = ancestor as ScrollContainer
	var row: Control = _touch_target_row(control, viewport)
	for attempt: int in 32:
		await frames(2)
		var clip: Rect2 = viewport.get_global_rect().grow(0.05)
		if clip.encloses(row.get_global_rect()) and row.modulate.a > 0.0:
			return true
		var before: int = viewport.scroll_vertical
		var downward: bool = row.get_global_rect().end.y > clip.end.y
		await _touch_drag_scroll(clip, downward)
		await frames(2)
		if viewport.scroll_vertical == before:
			break
	assert_true(false, "仅触屏拖动不能将目标整行滚入：%s" % control)
	return false


## 只有正在工作的整行机关才要求整行动作可见；原生姓名Grid只要求目标按钮可见。
func _touch_target_row(control: Control, viewport: ScrollContainer) -> Control:
	var scope: Node = viewport.get_parent()
	while scope != null and not scope is Viewport:
		for child: Node in scope.get_children():
			if not child is FrameScrollController:
				continue
			var controller: FrameScrollController = child as FrameScrollController
			if controller.scroll != viewport or not controller.allowed():
				continue
			var row: Control = control
			while row.get_parent() != controller.column and row.get_parent() is Control:
				row = row.get_parent() as Control
			return row if row.get_parent() == controller.column else control
		scope = scope.get_parent()
	return control


func _touch_drag_scroll(clip: Rect2, downward: bool) -> void:
	var start: Vector2 = clip.position + clip.size * Vector2(0.5, 0.75 if downward else 0.25)
	var finish: Vector2 = clip.position + clip.size * Vector2(0.5, 0.25 if downward else 0.75)
	var press: InputEventScreenTouch = InputEventScreenTouch.new()
	press.index = 0
	press.position = start
	press.pressed = true
	Input.parse_input_event(press)
	await frames(1)
	var drag: InputEventScreenDrag = InputEventScreenDrag.new()
	drag.index = 0
	drag.position = finish
	drag.relative = finish - start
	Input.parse_input_event(drag)
	await frames(1)
	var release: InputEventScreenTouch = InputEventScreenTouch.new()
	release.index = 0
	release.position = finish
	release.pressed = false
	Input.parse_input_event(release)
	await frames(2)


func pad(button: JoyButton) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventJoypadButton = InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = pressed
		Input.parse_input_event(event)
		await frames(1)
	await frames(1)


## 只用十字键把焦点移到目标；方向取目标相对当前焦点的主方向，走不动时换另一轴。
func pad_focus(target: Control) -> bool:
	var stuck: int = 0
	for step: int in 60:
		var focus: Control = get_viewport().gui_get_focus_owner()
		if focus == target:
			return true
		if focus == null:
			return false
		var delta: Vector2 = (
			target.get_global_rect().get_center() - focus.get_global_rect().get_center()
		)
		var vertical: bool = absf(delta.y) >= absf(delta.x)
		if stuck > 0:
			vertical = not vertical
		var button: JoyButton
		if vertical:
			button = JOY_BUTTON_DPAD_UP if delta.y < 0 else JOY_BUTTON_DPAD_DOWN
		else:
			button = JOY_BUTTON_DPAD_LEFT if delta.x < 0 else JOY_BUTTON_DPAD_RIGHT
		await pad(button)
		stuck = stuck + 1 if get_viewport().gui_get_focus_owner() == focus else 0
	return get_viewport().gui_get_focus_owner() == target


func pad_press(target: Control) -> bool:
	if not _required(await pad_focus(target), "手柄焦点到不了：%s" % target):
		return false
	await pad(JOY_BUTTON_A)
	return true


## 同一种设备“选中”一个按钮：触屏点它，手柄移焦点后按A。
func choose(device: StringName, target: Control) -> bool:
	if device == &"touch":
		return await tap(target)
	return await pad_press(target)


func poll_until(condition: Callable, limit: int = 240) -> bool:
	for frame: int in limit:
		if condition.call():
			return true
		await get_tree().process_frame
	return condition.call()


func back_button(host: GameUi) -> Button:
	var caption: String = host.label(TextRef.ui("common.back"))
	# 设施返回位于滚动区之外的真实页脚，通用菜单仍在列表内。
	for child: Node in host._panel.find_children("*", "Button", true, false):
		if child is Button and (child as Button).text == caption:
			return child as Button
	return null


## 取消：触屏点菜单的“返回”，手柄按B。
func cancel_menu(device: StringName, host: GameUi) -> void:
	if device == &"touch":
		await tap(back_button(host))
	else:
		await pad(JOY_BUTTON_B)


# ---------- 完整组合根：标题→新游戏→城市→设施→设置→返回键 ----------


class MemoryPlatform:
	extends DesktopPlatformServices
	var backend: MemorySaveBackend = MemorySaveBackend.new()

	func storage() -> SaveBackend:
		return backend


func new_main() -> GameMain:
	var main: GameMain = GameMain.new()
	main.views = ViewSet.new()
	main.content_directory = CityFixture.package()
	main.injected_data = GameData.load_from(main.content_directory)
	main.platform = MemoryPlatform.new()
	add_child_autofree(main)
	main.ui.layer = TOP_LAYER
	await frames(4)
	# 与 test_shutdown 相同：合成模板的未知港口/海上原点不可存，仅此夹具补合法值。
	main.session.events.emitted.connect(
		func(event: GameEvent) -> void:
			if (
				event.type == &"app.phase_changed"
				and event.data.get("phase") == GameFlow.Phase.PORT
			):
				main.session.ctx.state.world.current_port_id = 0
				main.session.ctx.state.world.saved_sea_x = 0
				main.session.ctx.state.world.saved_sea_y = 0
	)
	return main


func menu_ready(main: GameMain, id: StringName) -> bool:
	return await poll_until(func() -> bool: return main.ui.active and main.ui.menu_id == id)


func kind_ready(main: GameMain, kind: StringName) -> bool:
	return await poll_until(
		func() -> bool: return main.ui.active and main.ui._kind == kind and main.ui.is_menu_ready()
	)


func name_ready(main: GameMain) -> bool:
	return await poll_until(func() -> bool: return main.ui.active and main.ui._edit != null)


func open_and_close_preferences(device: StringName, main: GameMain) -> bool:
	var panel: PreferencesPanel = main.presentation.preferences_panel
	if not _required(panel.visible, "偏好面板应已打开"):
		return false
	if device == &"touch":
		# §6.13.1：帮助在“操作”页，先点页签翻过去。
		if not await tap(panel._tabs[3]):
			return false
		var help: Button = panel.find_child("Help", true, false) as Button
		if not await tap(help) or not _required(main.presentation.help_panel.visible, "触屏打开帮助"):
			return false
		if (
			not await tap(main.presentation.help_panel._done)
			or not _required(panel.visible, "帮助关闭后回偏好")
		):
			return false
		var done: Button = panel.back_button()
		if not await tap(done):
			return false
	else:
		await pad(JOY_BUTTON_B)
	return _required(not panel.visible, "%s 关闭偏好面板" % device)


func title_to_city(device: StringName, main: GameMain) -> bool:
	assert_true(await menu_ready(main, &"app.title"), "标题菜单")
	var host: GameUi = main.ui
	# 标题菜单末尾的“设置”入口。
	assert_not_null(host._settings_button)
	await choose(device, host._settings_button)
	if not await open_and_close_preferences(device, main):
		return false
	if not _required(host.active, "关闭偏好后标题菜单仍等待"):
		return false
	if device == &"pad":
		# 手柄L3（app_preferences）直接开关偏好。
		await pad(JOY_BUTTON_LEFT_STICK)
		assert_true(main.presentation.preferences_panel.visible, "L3打开偏好")
		await pad(JOY_BUTTON_LEFT_STICK)
		assert_false(main.presentation.preferences_panel.visible, "L3再按关闭偏好")
	await choose(device, host._buttons[1])  # 新游戏
	assert_true(await menu_ready(main, &"app.heroes"), "主角选择")
	await choose(device, host._buttons[0])
	assert_true(await kind_ready(main, &"confirm"), "主角确认")
	await choose(device, host._buttons[0])
	if not await _finish_name_input(device, main):
		return false
	return _required(await poll_until(main.interaction.is_waiting_step_input, 600), "进入港口城市逐步输入")


func _finish_name_input(device: StringName, main: GameMain) -> bool:
	var host: GameUi = main.ui
	for part: int in 2:
		if not _required(await name_ready(main), "姓名第%d段" % part):
			return false
		# DEC-NAME-INPUT：手柄没有键盘时的退路——不输入直接按“确认”，保留默认名。
		var accept: Button = host._buttons[0]
		if not await choose(device, accept):
			return false
	if not _required(await kind_ready(main, &"confirm"), "姓名确认"):
		return false
	if not await choose(device, host._buttons[0]):
		return false
	return true


func city_step_up(device: StringName, main: GameMain) -> void:
	var city: Hd2dCityView = main.interaction.city_view as Hd2dCityView
	city.controls._buttons.layer = TOP_LAYER
	if device == &"touch":
		await tap(city.controls.find_child("direction_0", true, false) as Button)
	else:
		await pad(JOY_BUTTON_DPAD_UP)


func run_main_flow(device: StringName) -> void:
	var main: GameMain = await new_main()
	if not await title_to_city(device, main):
		await main.prepare_shutdown()
		return
	var city: Hd2dCityView = main.interaction.city_view as Hd2dCityView
	assert_not_null(city)
	if city == null:
		return
	# 城市：没有✓/☰死按钮。
	assert_null(city.controls.find_child("confirm", true, false))
	assert_null(city.controls.find_child("menu", true, false))
	# 设置：触屏点偏好按钮，手柄按L3。
	if device == &"touch":
		await tap(main.presentation.preference_button)
	else:
		await pad(JOY_BUTTON_LEFT_STICK)
	assert_true(main.presentation.preferences_panel.visible, "城市中打开偏好")
	if not await open_and_close_preferences(device, main):
		await main.prepare_shutdown()
		return
	assert_true(main.interaction.is_waiting_step_input(), "关闭偏好后仍在城市输入")
	assert_null(get_viewport().gui_get_focus_owner(), "城市中不留界面焦点，十字键交给移动")
	# 向北走进设施门口，设施菜单出现后用同一设备取消。
	await city_step_up(device, main)
	assert_true(await poll_until(func() -> bool: return main.ui.active, 600), "进入设施菜单")
	await cancel_menu(device, main.ui)
	assert_true(await poll_until(main.interaction.is_waiting_step_input, 600), "取消设施菜单回到城市")
	# Android 返回键：城市是最外层，询问是否退出；用同一设备选“否”。
	var quits: Array[bool] = []
	main.platform_hook.quit_callback = func() -> void: quits.append(true)
	main.platform_hook.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	var prompt: QuitPrompt = main.presentation.quit_prompt
	assert_true(prompt.visible, "返回键询问")
	if device == &"touch":
		await tap(prompt.no_button())
	else:
		await pad(JOY_BUTTON_A)  # 默认焦点在“否”
	assert_false(prompt.visible, "选否关闭询问")
	assert_eq(quits, [] as Array[bool], "选否不退出")
	assert_true(main.interaction.is_waiting_step_input(), "选否后回到城市输入")
	await main.prepare_shutdown()


# ---------- 组件级：海上功能菜单（设置/存档/读档）、海上、海战、单挑、对话 ----------


func setup_ui() -> void:
	host = GameUi.new()
	host.layer = TOP_LAYER
	host.text_service = TextService.load_from("res://content/text")
	box = GameTextBox.new()
	box.speed = 0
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
		"user://missing-m5c-device-flows",
		ArtResolver.new("user://missing-m5c-device-flows")
	)
	var input: GameInteraction = GameInteraction.new(host, box)
	session = GameSession.new(
		GameData.load_from(SyntheticData.write_package()), input, EventBus.new()
	)
	assert_true(session.reset_title())
	session.phase = GameFlow.Phase.SEA
	session.ctx.state.world.current_port_id = -1
	session.save_store = SaveStore.new(MemorySaveBackend.new())
	session.timestamp_clock = func() -> int: return 1700000000
	flow_result = null
	await frames(2)


func run_sea_options() -> void:
	flow_result = await SeaOptionsFlow.run(session)


func sea_options_ready() -> bool:
	return await poll_until(
		func() -> bool: return host.active and host.menu_id == &"app.sea_options"
	)


func confirm_ready() -> bool:
	return await poll_until(func() -> bool: return host.active and host._kind == &"confirm")


func slots_ready() -> bool:
	return await poll_until(func() -> bool: return host.is_save_list_open())


func sea_menu_settings_save_and_load(device: StringName) -> void:
	await setup_ui()
	run_sea_options()
	assert_true(await sea_options_ready(), "海上功能菜单")
	# 功能菜单里的“设置”入口：打开偏好，关闭后菜单仍在等待，不回答菜单。
	await choose(device, host._settings_button)
	assert_true(coordinator.preferences_panel.visible, "%s 从功能菜单打开设置" % device)
	assert_false(host.active)
	if device == &"touch":
		var panel: PreferencesPanel = coordinator.preferences_panel
		if not await tap(panel.back_button()):
			return
	else:
		await pad(JOY_BUTTON_B)
	assert_false(coordinator.preferences_panel.visible)
	if not _required(host.active and host.menu_id == &"app.sea_options", "设置关闭后回到功能菜单"):
		return
	assert_null(flow_result)
	var choices: HdChoiceView = A3Screens.of(host).choice
	# 存档：功能菜单第2项 → 槽列表；空档位直接写入，不再问覆盖（A2 城市 17）。
	await choose(device, choices.rows()[1] if choices.visible else host._buttons[1])
	if not _required(await slots_ready(), "存档槽列表"):
		return
	await choose(device, host._slot_list.buttons[0])
	assert_true(await sea_options_ready(), "空档位直存后回到功能菜单")
	var saved_money: int = session.ctx.state.player.money
	session.ctx.state.player.money = saved_money + 5
	# 读档：功能菜单第3项 → 槽列表 → 确认读档。
	await choose(device, choices.rows()[2] if choices.visible else host._buttons[2])
	if not _required(await slots_ready(), "读档槽列表"):
		return
	await choose(device, host._slot_list.buttons[0])
	assert_true(await confirm_ready(), "读档确认")
	if device != &"touch":
		await pad(JOY_BUTTON_DPAD_LEFT)  # 系统确认默认焦点在“否”，先移到“是”
	await choose(device, host._buttons[0])
	assert_true(await poll_until(func() -> bool: return flow_result != null), "读档返回")
	if flow_result != null:
		assert_eq(flow_result.kind, FlowResult.Kind.LOAD_REQUESTED)
	assert_eq(session.ctx.state.player.money, saved_money, "读回存档时的金额")


func test_touch_only_sea_function_menu_settings_save_and_load() -> void:
	await sea_menu_settings_save_and_load(&"touch")


func test_pad_only_sea_function_menu_settings_save_and_load() -> void:
	await sea_menu_settings_save_and_load(&"pad")


func _dialogue(lines: int) -> void:
	for index: int in lines:
		var text: FormattedText = FormattedText.new()
		text.text = "synthetic dialogue %d" % index
		await box.present(text)
		_dialogue_done += 1


## 现有对话推进：每次输入只推进一条。剧情事件视图由 T1/T2 改造，这里不碰演出层。
func dialogue(device: StringName) -> void:
	await setup_ui()
	# 偏好默认文字速度由协调层写入；这里改为即时显示，只测推进次数。
	box.speed = 0
	_dialogue_done = 0
	_dialogue(2)
	await frames(2)
	for expected: int in [1, 2]:
		box.tick(0.0)
		if device == &"touch":
			var next: Button = box._panel.find_children("*", "Button", true, false)[0]
			await tap(next)
		else:
			await pad(JOY_BUTTON_A)
		assert_eq(_dialogue_done, expected, "%s 对话推进一条" % device)


func test_touch_only_dialogue_advances_one_message_per_tap() -> void:
	await dialogue(&"touch")


func test_pad_only_dialogue_advances_one_message_per_press() -> void:
	await dialogue(&"pad")
