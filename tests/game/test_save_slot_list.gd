# 需求：REQ-M13-INPUT   验收：ACC-M13-INPUT、ACC-X-SAVE-RECOVER
extends HdReleaseTest
var suspended: int = 0
var resumed: int = 0
var quit_count: int = 0
var response: Choice
var micros: int = 0


func before_each() -> void:
	await super.before_each()
	suspended = 0
	resumed = 0
	quit_count = 0
	response = null


func after_each() -> void:
	await get_tree().process_frame
	await super.after_each()


func test_platform_notification_callbacks_complete_before_quit() -> void:
	var platform: DesktopPlatformServices = DesktopPlatformServices.new()
	platform.on_suspend(func() -> void: suspended += 1)
	platform.on_resume(func() -> void: resumed += 1)
	var hook: PlatformNotificationHook = PlatformNotificationHook.new()
	hook.setup(
		platform,
		func() -> void:
			assert_eq(suspended, 1, "退出前同步完成保护写入")
			quit_count += 1
	)
	add_child_autofree(hook)
	hook.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	assert_eq(suspended, 1)
	assert_eq(quit_count, 1)
	hook.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	assert_eq(resumed, 1)
	get_tree().set_auto_accept_quit(true)


func test_mobile_pause_resume_and_no_close_quit() -> void:
	var platform: MobilePlatformServices = MobilePlatformServices.new()
	platform.on_suspend(func() -> void: suspended += 1)
	platform.on_resume(func() -> void: resumed += 1)
	assert_false(platform.supports_quit())
	assert_eq(platform.button_layout(), &"touch")
	var hook: PlatformNotificationHook = PlatformNotificationHook.new()
	hook.setup(platform, func() -> void: quit_count += 1)
	add_child_autofree(hook)
	hook.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	hook.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	hook.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	assert_eq(suspended, 1)
	assert_eq(resumed, 1)
	assert_eq(quit_count, 0)


func test_slot_rows_paging_disabled_and_original_choice_values() -> void:
	var menu: SaveMenuSpec = SaveMenuSpec.new()
	for index: int in SaveEntryFlow.MANUAL_SLOT_COUNT + 1:
		var status: SaveSlotStatus = SaveSlotStatus.new()
		status.slot = "slot_%02d" % (index + 1)
		menu.slots.append(status)
		menu.options.append(MenuOption.make(index, TextRef.ui("test"), index != 0))
	var list: SaveSlotList = SaveSlotList.new()
	_canvas().add_child(list)
	list.answered.connect(func(choice: Choice) -> void: response = choice)
	list.size = Vector2(1000, 400)
	# 离屏顶留出上翻提示的位置；贴着屏顶时提示会压在第一行上（正式界面不会）。
	list.position = Vector2(100, 150)
	list.build(menu, func(ref: TextRef) -> String: return String(ref.id))
	list.fit_area(Vector2(1000, 240))
	await get_tree().process_frame
	assert_true(list.buttons[0].disabled)
	assert_gte(list.buttons[0].custom_minimum_size.y, UiScale.target(44))
	assert_gt(list.page_count(), 1)
	list.turn_page(1)
	var first: int = list.page * list.rows_per_page
	await RealInput.press(self, list.buttons[0])
	assert_not_null(response)
	if response != null:
		assert_eq(response.value, first)


func test_summary_formats_duration_and_local_save_time() -> void:
	var list: SaveSlotList = SaveSlotList.new()
	add_child_autofree(list)
	var menu: SaveMenuSpec = SaveMenuSpec.new()
	list.build(
		menu,
		func(ref: TextRef) -> String:
			if ref.id == &"ui:save.list_time":
				return "%s | %s" % ref.args
			if ref.id == &"ui:save.duration":
				return "%s:%02d" % ref.args
			if ref.id == &"ui:save.timestamp":
				return "%04d/%02d/%02d %02d:%02d" % ref.args
			return String(ref.id)
	)
	var status: SaveSlotStatus = SaveSlotStatus.new()
	status.valid = true
	status.info = SaveSlotInfo.new()
	status.info.game_time_seconds = 3661
	status.info.saved_at_unix = 1700000000
	var text: String = list.row_text(MenuOption.make(0, TextRef.ui("test")), status)
	assert_string_contains(text, "1:01")
	assert_string_contains(text, "2023/")


func test_page_actions_use_keyboard_page_and_controller_shoulders() -> void:
	GameInputActions.register()
	var menu: SaveMenuSpec = SaveMenuSpec.new()
	for index: int in SaveEntryFlow.MANUAL_SLOT_COUNT + 1:
		menu.options.append(MenuOption.make(index, TextRef.ui("test")))
		menu.slots.append(SaveSlotStatus.new())
	var list: SaveSlotList = SaveSlotList.new()
	add_child_autofree(list)
	list.build(menu, func(ref: TextRef) -> String: return String(ref.id))
	var event: InputEventAction = InputEventAction.new()
	event.action = &"app_page_down"
	event.pressed = true
	assert_true(list.handle_event(event))
	assert_eq(list.page, 1)


## 单独的视口，GUT 自己的面板挡不到点击。
func _canvas() -> SubViewport:
	var canvas: SubViewport = SubViewport.new()
	canvas.size = Vector2i(1280, 720)
	add_child_autofree(canvas)
	UiScale.configure(1.0, 100, Vector2(canvas.size))
	return canvas


func _choose(port: UiPort, menu: SaveMenuSpec) -> void:
	response = await port.choose(menu)


func test_integrated_slot_menu_keeps_existing_wait_and_rng_semantics() -> void:
	var host: GameUi = GameUi.new()
	host.text_service = TextService.new()
	var box: GameTextBox = GameTextBox.new()
	add_child_autofree(host)
	add_child_autofree(box)
	var input: GameInteraction = GameInteraction.new(host, box, func() -> int: return micros)
	var rng: RngSet = RngSet.new()
	rng.main = GameRng.create_main(123)
	var expected: GameRng = GameRng.create_main(123)
	expected.idle_draws(18)
	var menu: SaveMenuSpec = SaveMenuSpec.new()
	menu.id = &"app.save"
	menu.title = TextRef.ui("test")
	menu.options.append(MenuOption.make(3, TextRef.ui("test")))
	menu.slots.append(SaveSlotStatus.new())
	micros = 0
	_choose(UiPort.new(input, rng), menu)
	await get_tree().process_frame
	assert_not_null(host._slot_list)
	micros = 1000000
	await RealInput.press(self, host._slot_list.buttons[0])
	assert_not_null(response)
	if response != null:
		assert_eq(response.value, 3)
		assert_eq(response.wait_units, 18)
	assert_eq(rng.main.seed_state, expected.seed_state)


func test_suspend_input_gate_includes_animation_paths_and_preferences_pause() -> void:
	var host: GameUi = GameUi.new()
	var box: GameTextBox = GameTextBox.new()
	add_child_autofree(host)
	add_child_autofree(box)
	var input: GameInteraction = GameInteraction.new(host, box)
	# 基类即可承载保护点，未来画面无需依赖 classic 控件。
	var city: CityViewBase = CityViewBase.new()
	var sea: SeaViewBase = SeaViewBase.new()
	add_child_autofree(city)
	add_child_autofree(sea)
	input.city_view = city
	input.sea_view = sea
	input._set_step_input(&"city")
	assert_false(input.is_waiting_step_input())
	city.set_input_waiting(true)
	assert_true(input.is_waiting_step_input())
	input._set_step_input(&"sea")
	assert_false(input.is_waiting_step_input())
	sea.set_input_waiting(true)
	assert_true(input.is_waiting_step_input())
	input._set_step_input(&"")
	assert_false(input.is_waiting_step_input())


class TimedBattle:
	extends BattleViewBase
	var ticks: Array[int]

	func drain_events() -> void:
		ticks[0] += 1000000

	func request_input(_spec: BattleInputSpec) -> BattleCommand:
		ticks[0] += 1000000
		return BattleCommand.new()


class TimedDuel:
	extends DuelViewBase
	var ticks: Array[int]

	func drain_events() -> void:
		ticks[0] += 1000000

	func request_input(_spec: DuelInputSpec) -> DuelCommand:
		ticks[0] += 1000000
		return DuelCommand.new()


func test_combat_wait_clock_starts_after_both_event_queues_drain() -> void:
	var host: GameUi = GameUi.new()
	var box: GameTextBox = GameTextBox.new()
	add_child_autofree(host)
	add_child_autofree(box)
	var ticks: Array[int] = [0]
	var input: GameInteraction = GameInteraction.new(host, box, func() -> int: return ticks[0])
	var battle: TimedBattle = TimedBattle.new()
	var duel: TimedDuel = TimedDuel.new()
	battle.ticks = ticks
	duel.ticks = ticks
	add_child_autofree(battle)
	add_child_autofree(duel)
	input.battle_view = battle
	input.duel_view = duel
	var battle_command: BattleCommand = await input.battle_input(BattleInputSpec.new())
	assert_eq(ticks[0], 3000000)
	assert_eq(battle_command.wait_units, 18)
	var duel_command: DuelCommand = await input.duel_input(DuelInputSpec.new())
	assert_eq(ticks[0], 6000000)
	assert_eq(duel_command.wait_units, 18)


func test_go_back_suspends_mobile_before_exit_callback() -> void:
	var platform: MobilePlatformServices = MobilePlatformServices.new()
	platform.on_suspend(func() -> void: suspended += 1)
	var hook: PlatformNotificationHook = PlatformNotificationHook.new()
	hook.setup(
		platform,
		func() -> void:
			assert_eq(suspended, 1)
			quit_count += 1
	)
	add_child_autofree(hook)
	hook.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	assert_eq(suspended, 1)
	assert_eq(quit_count, 1)


## RC-086（RCW-0026）：翻到后一页按下第 7 档，覆盖确认答“否”后流程重开列表，仍在那一页、选中第 7 档。
func test_rebuilt_list_returns_to_last_pressed_slot() -> void:
	var menu: SaveMenuSpec = SaveMenuSpec.new()
	menu.id = &"app.save"
	for index: int in SaveEntryFlow.MANUAL_SLOT_COUNT:
		var status: SaveSlotStatus = SaveSlotStatus.new()
		status.slot = "slot_%02d" % (index + 1)
		menu.slots.append(status)
		menu.options.append(MenuOption.make(index, TextRef.ui("test")))
	var list: SaveSlotList = SaveSlotList.new()
	var canvas: SubViewport = _canvas()
	canvas.add_child(list)
	var labeler: Callable = func(ref: TextRef) -> String: return String(ref.id)
	list.size = Vector2(1000, 400)
	list.build(menu, labeler)
	list.fit_area(Vector2(1000, 240))
	await get_tree().process_frame
	assert_gt(list.page_count(), 1, "一页放不下十档")
	var target: int = 6
	list._all_buttons[target].grab_focus()
	await get_tree().process_frame
	await RealInput.press(self, list._all_buttons[target])
	var expected_page: int = floori(float(target) / list.rows_per_page)
	assert_gt(expected_page, 0)
	list.queue_free()
	var again: SaveSlotList = SaveSlotList.new()
	canvas.add_child(again)
	again.size = Vector2(1000, 400)
	again.fit_area(Vector2(1000, 240))
	again.build(menu, labeler)
	await get_tree().process_frame
	assert_eq(again.page, floori(float(target) / again.rows_per_page), "回到第 7 档所在页")
	assert_eq(canvas.gui_get_focus_owner(), again._all_buttons[target], "选中第 7 档")
	# 只用一次：再重建一次（例如下次打开）从第一页起。
	var third: SaveSlotList = SaveSlotList.new()
	canvas.add_child(third)
	third.build(menu, labeler)
	await get_tree().process_frame
	assert_eq(third.page, 0)


# RC-420：按下存档行与松开之间来了界面倍率通知（倍率也变了），这次点击照样作答。
func test_rc420_slot_click_survives_scale_announce() -> void:
	var menu: SaveMenuSpec = SaveMenuSpec.new()
	for index: int in 3:
		var status: SaveSlotStatus = SaveSlotStatus.new()
		status.slot = "slot_%02d" % (index + 1)
		menu.slots.append(status)
		menu.options.append(MenuOption.make(index, TextRef.ui("test")))
	var list: SaveSlotList = SaveSlotList.new()
	_canvas().add_child(list)
	list.answered.connect(func(choice: Choice) -> void: response = choice)
	list.size = Vector2(1000, 400)
	list.position = Vector2(100, 150)
	list.build(menu, func(ref: TextRef) -> String: return String(ref.id))
	await get_tree().process_frame
	await ScaleClick.press_through_announce(self, list.buttons[1], 125)
	assert_not_null(response, "按着时来的倍率通知不吞点击")
	if response != null:
		assert_eq(response.value, list.page * list.rows_per_page + 1)
