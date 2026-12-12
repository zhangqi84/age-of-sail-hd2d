# 验收：无（主导 10-27，用户“进了游戏就退不出来”）
# 齿轮菜单的“返回标题画面”“退出游戏”：弹居中是/否小窗；返回标题从城市与设施里都能回到标题；
# 桌面关窗先问再退；海战等不能离开时“返回标题”灰掉并写原因。
# RC-261：“退出游戏”随时可用（海战、单挑、设施剧情中也能点），问句写明从哪次自动存档继续。
extends HdReleaseTest


class MemoryPlatform:
	extends DesktopPlatformServices
	var backend: MemorySaveBackend = MemorySaveBackend.new()

	func storage() -> SaveBackend:
		return backend


var _mains: Array[GameMain] = []


## 每个用例结束前收起流程（与 test_m5c_device_flows 一样）。不收起就随自动释放销毁 GameMain 时，
## 本文件不是进程里第一个测试文件时，GUT 进程会以非零码退出（用例全过也一样，服务器复验记为“非零退出 1”）。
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
		for frame: int in 120:
			await get_tree().process_frame
			if main.ui.active:
				break
		main.ui.submit(choice)
	for frame: int in 120:
		await get_tree().process_frame
		if main.interaction.is_waiting_step_input():
			break


func _wait_title(main: GameMain) -> void:
	for frame: int in 300:
		await get_tree().process_frame
		if main.session.phase == GameFlow.Phase.TITLE:
			return


func test_return_title_from_city_asks_then_goes_to_title() -> void:
	var main: GameMain = _main()
	await _enter_city(main)
	assert_true(main.interaction.is_waiting_step_input())
	var leave: LeaveGame = main.presentation.leave_game
	var state: Dictionary = leave.state()
	var shown: bool = state["show"]
	var allowed: bool = state["title_allowed"]
	assert_true(shown)
	assert_true(allowed, "城市里可以返回标题")
	leave.ask_title()
	var prompt: QuitPrompt = main.presentation.quit_prompt
	assert_true(prompt.visible, "先问")
	assert_eq(prompt.purpose, &"title")
	await RealInput.press(self, prompt.no_button())
	await get_tree().process_frame
	assert_eq(main.session.phase, GameFlow.Phase.PORT, "答否不离开")
	leave.ask_title()
	await RealInput.press(self, prompt.yes_button())
	await _wait_title(main)
	assert_eq(main.session.phase, GameFlow.Phase.TITLE, "答是回到标题")


func test_return_title_from_facility_unwinds_menus() -> void:
	var main: GameMain = _main()
	await _enter_city(main)
	var city: Hd2dCityView = main.interaction.city_view as Hd2dCityView
	city.controls.answered.emit(&"move", 0)
	for frame: int in 120:
		await get_tree().process_frame
		if main.ui.active:
			break
	assert_true(main.ui.active, "进了设施菜单")
	var leave: LeaveGame = main.presentation.leave_game
	leave.ask_title()
	await RealInput.press(self, main.presentation.quit_prompt.yes_button())
	await _wait_title(main)
	assert_eq(main.session.phase, GameFlow.Phase.TITLE, "设施里也能回标题")


func test_window_close_asks_before_quit() -> void:
	var main: GameMain = _main()
	await _enter_city(main)
	var quits: Array[int] = []
	main.platform_hook.quit_callback = func() -> void: quits.append(1)
	main.platform_hook.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	var prompt: QuitPrompt = main.presentation.quit_prompt
	assert_true(prompt.visible, "关窗先问")
	assert_eq(prompt.purpose, &"quit")
	assert_eq(quits.size(), 0)
	await RealInput.press(self, prompt.no_button())
	assert_eq(quits.size(), 0, "答否不退")
	main.platform_hook.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	await RealInput.press(self, prompt.yes_button())
	assert_eq(quits.size(), 1, "答是走挂起保护与退出")


func test_preferences_rows_and_locked_reason() -> void:
	var main: GameMain = _main()
	for frame: int in 4:
		await get_tree().process_frame
	var panel: PreferencesPanel = PreferencesPanel.new()
	add_child_autofree(panel)
	var text: TextService = main.ui.text_service
	var values: Dictionary = main.presentation.preferences
	panel.leave = {
		"show": true, "title_allowed": false, "quit_allowed": true, "reason": "海战中不能返回标题"
	}
	panel.open(values, text)
	var title: Button = panel.find_child("ReturnTitle", true, false)
	var quit: Button = panel.find_child("QuitGame", true, false)
	var reason: Label = panel.find_child("LeaveReason", true, false)
	assert_not_null(title)
	assert_not_null(quit)
	assert_true(title.disabled, "不能返回标题时灰掉")
	assert_false(quit.disabled, "RC-261：退出游戏随时可用")
	assert_false(panel._scroll.is_ancestor_of(quit), "两项固定在滚动区外，打开就看得到")
	assert_true(reason.get_index() < title.get_parent().get_index(), "原因写在按钮行上方")
	assert_false(reason.visible)
	title.grab_focus()
	await get_tree().process_frame
	assert_true(reason.visible, "聚焦灰项写原因")
	quit.grab_focus()
	await get_tree().process_frame
	assert_false(reason.visible, "可用的退出项不写原因")
	panel.leave = {"show": false}
	panel.open(values, text)
	assert_null(panel.find_child("ReturnTitle", true, false), "标题画面不列这两项")


## RC-261：海战、单挑、设施剧情中，“返回标题”灰掉，“退出游戏”能点，弹出写明自动档的问句，答是就退出。
func test_quit_anytime_in_battle_duel_and_story() -> void:
	var main: GameMain = _main()
	await _enter_city(main)
	var leave: LeaveGame = main.presentation.leave_game
	var host: CombatViewHost = main.presentation.combat_host
	var quits: Array[String] = []
	main.platform_hook.quit_callback = func() -> void: quits.append("quit")
	for scene: String in ["battle", "duel", "story"]:
		var stand_in: Node = null
		match scene:
			"battle":
				var battle: BattleViewBase = BattleViewBase.new()
				host.battle = battle
				stand_in = battle
			"duel":
				var duel: DuelViewBase = DuelViewBase.new()
				host.duel = duel
				stand_in = duel
			"story":
				main.presentation._facility_story_active = true
		var state: Dictionary = leave.state()
		var title_allowed: bool = state["title_allowed"]
		var quit_allowed: bool = state["quit_allowed"]
		assert_false(title_allowed, "%s 中不能返回标题" % scene)
		assert_true(quit_allowed, "%s 中可以退出" % scene)
		var question: TextRef = leave.quit_question()
		assert_not_null(question, "%s 中写不了保护档，问句写明进度去向" % scene)
		if question != null:
			assert_true(
				question.id in [&"ui:app.quit_prompt_rollback", &"ui:app.quit_prompt_unsaved"],
				"%s 问句：%s" % [scene, question.id]
			)
		var panel: PreferencesPanel = main.presentation.preferences_panel
		panel.leave = state
		panel.open(main.presentation.preferences, main.ui.text_service)
		var quit: Button = panel.find_child("QuitGame", true, false)
		assert_false(quit.disabled, "%s 中退出游戏可点" % scene)
		await RealInput.press(self, quit)
		var prompt: QuitPrompt = main.presentation.quit_prompt
		assert_true(prompt.visible, "%s 中点退出先问" % scene)
		assert_eq(prompt.purpose, &"quit")
		var before: int = quits.size()
		await RealInput.press(self, prompt.yes_button())
		assert_eq(quits.size(), before + 1, "%s 中答是走退出" % scene)
		if is_instance_valid(stand_in):
			stand_in.free()
		host.battle = null
		host.duel = null
		main.presentation._facility_story_active = false
