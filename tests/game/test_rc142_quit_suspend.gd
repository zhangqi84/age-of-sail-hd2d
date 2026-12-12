# 验收：无（RC-142 P0：城里开着“行动→功能”菜单时关窗退出，没写恢复档，补给进度丢失）
# 功能菜单开着时状态与城内漫步相同，关窗确认后照样写保护档；设施里等写不了保护档时，
# 退出问句写明会回到哪一次自动档，不悄悄丢进度。
extends HdReleaseTest


class MemoryPlatform:
	extends DesktopPlatformServices
	var backend: MemorySaveBackend = MemorySaveBackend.new()

	func storage() -> SaveBackend:
		return backend


var _mains: Array[GameMain] = []


func after_each() -> void:
	for main: GameMain in _mains:
		if is_instance_valid(main):
			await main.prepare_shutdown()
	_mains.clear()
	await super.after_each()


func _main() -> GameMain:
	var main: GameMain = GameMain.new()
	_mains.append(main)
	main.views = ViewSet.new()
	main.content_directory = CityFixture.package()
	main.injected_data = GameData.load_from(main.content_directory)
	main.platform = MemoryPlatform.new()
	add_child_autofree(main)
	return main


## 与 test_leave_game 同一走法：标题新游戏进城，停在城内漫步。
func _enter_city(main: GameMain) -> void:
	for frame: int in 4:
		await get_tree().process_frame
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
	for choice: Choice in [
		Choice.answer(1),
		Choice.answer(0),
		Choice.answer(1),
		Choice.cancel(),
		Choice.cancel(),
		Choice.answer(1)
	]:
		await _wait_menu(main)
		main.ui.submit(choice)
	for frame: int in 120:
		await get_tree().process_frame
		if main.interaction.is_waiting_step_input():
			break


func _wait_menu(main: GameMain) -> void:
	for frame: int in 120:
		await get_tree().process_frame
		if main.ui.active:
			return


func _backend(main: GameMain) -> MemorySaveBackend:
	return (main.platform as MemoryPlatform).backend


func _close_and_confirm(main: GameMain) -> TextRef:
	var quits: Array[int] = []
	main.platform_hook.quit_callback = func() -> void: quits.append(1)
	var question: TextRef = main.presentation.leave_game.quit_question()
	main.platform_hook.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	var prompt: QuitPrompt = main.presentation.quit_prompt
	assert_true(prompt.visible, "关窗先问")
	await RealInput.press(self, prompt.yes_button())
	assert_eq(quits.size(), 1, "答是退出")
	return question


func test_function_menu_open_still_writes_suspend() -> void:
	var main: GameMain = _main()
	await _enter_city(main)
	assert_true(main.interaction.is_waiting_step_input(), "停在城内漫步")
	var city: Hd2dCityView = main.interaction.city_view as Hd2dCityView
	# 行动（侧栏第 4 项）→ 功能（第 6 项），菜单开着不关。
	city.controls.answered.emit(&"side_menu", 3)
	await _wait_menu(main)
	assert_eq(main.ui.menu_id, &"city.sidebar.options")
	main.ui.submit(Choice.answer(5))
	await get_tree().process_frame
	await _wait_menu(main)
	assert_true(main.session.manual_save_open, "进了功能菜单")
	assert_false(main.interaction.is_waiting_step_input())
	assert_eq(main.suspend_point(), &"port", "功能菜单开着时可写保护档")
	assert_false(_backend(main).files.has("suspend"))
	var question: TextRef = await _close_and_confirm(main)
	assert_null(question, "能保全时用默认问句")
	assert_true(_backend(main).files.has("suspend"), "关窗确认后写出恢复档")
	var loaded: SaveLoadResult = SaveStore.new(_backend(main)).load("suspend")
	assert_eq(loaded.data.resume_point, &"city", "恢复回城内站位")


func test_facility_menu_warns_rollback_instead_of_silent_loss() -> void:
	var main: GameMain = _main()
	await _enter_city(main)
	var city: Hd2dCityView = main.interaction.city_view as Hd2dCityView
	city.controls.answered.emit(&"move", 0)
	await _wait_menu(main)
	assert_true(main.ui.active, "进了设施菜单")
	assert_eq(main.suspend_point(), &"", "设施里写不了保护档")
	var question: TextRef = await _close_and_confirm(main)
	assert_not_null(question, "问句改为提示会回退")
	assert_true(
		question.id in [&"ui:app.quit_prompt_rollback", &"ui:app.quit_prompt_unsaved"],
		str(question.id)
	)
	assert_false(_backend(main).files.has("suspend"), "确实没写保护档")


func test_rollback_names_latest_auto_date() -> void:
	var main: GameMain = _main()
	await _enter_city(main)
	var session: GameSession = main.session
	assert_eq(SaveEntryFlow.write(session, "auto_1", &"auto", &"port"), OK, "按正式路径写自动档")
	var date: GameDate = SuspendFlow.rollback_date(session)
	assert_not_null(date)
	var shown: GameDate = GameDate.from_calendar(session.ctx.state.calendar)
	assert_eq([date.year, date.month, date.day], [shown.year, shown.month, shown.day])
	var city: Hd2dCityView = main.interaction.city_view as Hd2dCityView
	city.controls.answered.emit(&"move", 0)
	await _wait_menu(main)
	var question: TextRef = main.presentation.leave_game.quit_question()
	assert_eq(question.id, &"ui:app.quit_prompt_rollback")
	assert_eq(question.args, [shown.year, shown.month, shown.day])
