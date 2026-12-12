# 需求：REQ-M13-INPUT、REQ-M11-PERSIST   验收：ACC-M13-INPUT、ACC-X-SAVE-RECOVER
# #208 T6 C08/C09：宿主等待与模拟时间独立；界面挂起期间换会话的保护档与恢复语义。
extends GutTest


class MemoryPlatform:
	extends DesktopPlatformServices
	var backend: MemorySaveBackend = MemorySaveBackend.new()

	func storage() -> SaveBackend:
		return backend


var micros: int = 0
var host: GameUi
var box: GameTextBox


func before_each() -> void:
	micros = 0
	host = GameUi.new()
	box = GameTextBox.new()
	add_child_autofree(host)
	add_child_autofree(box)


func after_each() -> void:
	if host.active:
		host.cancel()
	await get_tree().process_frame


func _session(clock: Callable = Callable()) -> GameSession:
	var input: GameInteraction = GameInteraction.new(host, box, func() -> int: return micros)
	var session: GameSession = GameSession.new(
		GameData.load_from(SyntheticData.write_package()), input, EventBus.new(), "", clock
	)
	assert_true(session.reset_title())
	session.ctx.rng.main.set_trace(true)
	return session


## 整份状态快照；without_rng 时去掉随机种子（选择等待只允许推进随机域）。
func _snapshot(session: GameSession, without_rng: bool = false) -> String:
	var data: Dictionary = session.ctx.state.to_dict()
	if without_rng:
		data.erase("rng")
	return JSON.stringify(data, "", true)


## 经真实 GameInteraction + UiPort 打开菜单，宿主时钟走过 seconds 秒后取消，返回回答。
func _wait(session: GameSession, menu: MenuSpec, seconds: int) -> Choice:
	var holder: Array[Choice] = []
	var run: Callable = func() -> void: holder.append(await session.ctx.ui.choose(menu))
	run.call()
	for frame: int in 3:
		await get_tree().process_frame
	micros += seconds * 1000000
	host.cancel()
	for frame: int in 3:
		await get_tree().process_frame
	assert_eq(holder.size(), 1, "等待必须随取消结束")
	return holder[0] if holder.size() == 1 else Choice.cancel()


## ACC-M13-INPUT-C08
## 面板等待期间宿主动画/输入时钟走了 10 秒：回答带 wait_units，但日历、整份状态、
## 会话已用时间都不变，主域随机零消耗。
func test_panel_wait_does_not_advance_simulated_time() -> void:
	var host_clock: int = 0
	var session: GameSession = _session(func() -> int: return host_clock)
	var before: String = _snapshot(session)
	var calendar_before: Dictionary = session.ctx.state.calendar.to_dict()
	var elapsed: int = session.sample_elapsed()
	var info: InfoPanelSpec = InfoPanelSpec.new()
	info.id = &"info"
	info.title = TextRef.ui("test")
	var result: Choice = await _wait(session, info, 10)
	host_clock += 10
	assert_true(result.cancelled)
	assert_gt(result.wait_units, 0, "宿主时钟确实走过")
	assert_eq(session.ctx.state.calendar.to_dict(), calendar_before, "日历快照不变")
	assert_eq(_snapshot(session), before, "整份状态不变")
	assert_eq(session.elapsed_seconds, elapsed, "界面等待期间不采样游戏用时")
	assert_eq(session.ctx.rng.main.trace().size(), 0, "panel 零随机")


## ACC-M13-INPUT-C08
## 选择菜单同样：宿主 10 秒折算成 R100 抽取，但抽取只动随机域，日历与整份状态不变；
## 宿主时钟与输入彼此独立——时钟不走也按原版保底 1 个单位、抽 1 次（input-wait-rng.md §1）。
func test_selection_wait_draws_rng_but_never_calendar_and_clock_is_independent() -> void:
	var session: GameSession = _session()
	var before: String = _snapshot(session, true)
	var calendar_before: Dictionary = session.ctx.state.calendar.to_dict()
	var menu: TableMenuSpec = TableMenuSpec.new()
	menu.id = &"table"
	menu.title = TextRef.ui("test")
	menu.options = [MenuOption.make(1, TextRef.ui("row"))]
	menu.cells = [[TextRef.ui("row")]]
	var idle: Choice = await _wait(session, menu, 0)
	assert_eq(idle.wait_units, 1)
	assert_eq(session.ctx.rng.main.trace().size(), 1, "宿主时钟不走也按原版抽 1 次")
	var expected: int = GameInteraction.wait_units(10 * 1000000)
	assert_gt(expected, 0)
	var waited: Choice = await _wait(session, menu, 10)
	assert_eq(waited.wait_units, expected)
	assert_eq(session.ctx.rng.main.trace().size(), 1 + expected)
	assert_eq(session.ctx.state.calendar.to_dict(), calendar_before, "日历快照不变")
	assert_eq(_snapshot(session, true), before, "除随机种子外整份状态不变")


func new_main() -> GameMain:
	var main: GameMain = GameMain.new()
	main.views = ViewSet.new()
	main.content_directory = CityFixture.package()
	main.injected_data = GameData.load_from(main.content_directory)
	main.platform = MemoryPlatform.new()
	add_child_autofree(main)
	return main


func enter_city(main: GameMain) -> void:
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


## ACC-M13-INPUT-C09
## 设施菜单（界面等待、非逐步输入）期间收到系统挂起，再换会话（采用新状态），再次挂起与恢复：
## 旧状态、新状态、旧保护档字节都不被写；恢复通知不重复清理不属于本进程的保护档。
func test_suspend_during_ui_wait_then_session_rebind_writes_nothing_and_resumes_once() -> void:
	var main: GameMain = new_main()
	await enter_city(main)
	assert_true(main.interaction.is_waiting_step_input())
	var city: Hd2dCityView = main.interaction.city_view as Hd2dCityView
	city.controls.answered.emit(&"move", 0)
	for frame: int in 120:
		await get_tree().process_frame
		if main.ui.active:
			break
	assert_true(main.ui.active)
	assert_false(main.interaction.is_waiting_step_input())
	var backend: MemorySaveBackend = (main.platform as MemoryPlatform).backend
	var old_state: GameState = main.session.ctx.state
	var protected: SaveData = SaveData.capture(old_state, 100, &"suspend", &"port")
	var old_bytes: PackedByteArray = JSON.stringify(protected.to_dict()).to_utf8_buffer()
	backend.files["suspend"] = old_bytes
	var old_json: String = JSON.stringify(old_state.to_dict(), "", true)
	old_state.rng.main.set_trace(true)
	main.platform.notify_suspend()
	assert_false(main.session.suspend_written, "界面等待不得写保护档")
	assert_eq(backend.files["suspend"], old_bytes)
	var fresh: GameState = GameState.template_state(main.injected_data)
	fresh.rng = main.session.session_rng
	var fresh_json: String = JSON.stringify(fresh.to_dict(), "", true)
	assert_true(main.session.adopt(fresh), "界面挂起期间重绑到新会话状态")
	assert_same(main.session.ctx.state, fresh)
	main.platform.notify_suspend()
	assert_false(main.session.suspend_written, "换会话后仍在界面等待，不写新状态")
	assert_eq(backend.files["suspend"], old_bytes)
	for count: int in 2:
		main.platform.notify_resume()
	assert_eq(backend.files["suspend"], old_bytes, "非本进程写入的保护档不被恢复通知清理")
	assert_false(main.session.suspend_written)
	assert_eq(JSON.stringify(old_state.to_dict(), "", true), old_json, "旧状态不被写")
	assert_eq(JSON.stringify(fresh.to_dict(), "", true), fresh_json, "新状态不被写")
	assert_true(old_state.rng.main.trace().is_empty())
	# 收尾：终止已被换掉 owner 的设施外壳，不留悬挂协程。
	main.session.phase = GameFlow.Phase.QUIT
	main.ui.submit(Choice.cancel())
	await get_tree().process_frame


## ACC-M13-INPUT-C09
## 逐步输入等待内写好的保护档：恢复通知只清理一次，第二次恢复不再重复清理；
## 之后换会话再挂起（界面等待）也不重写旧档。
func test_resume_clears_own_protection_once_and_rebind_does_not_rewrite() -> void:
	var main: GameMain = new_main()
	await enter_city(main)
	assert_true(main.interaction.is_waiting_step_input())
	var backend: MemorySaveBackend = (main.platform as MemoryPlatform).backend
	main.platform.notify_suspend()
	assert_true(main.session.suspend_written)
	assert_true(backend.files.has("suspend"))
	main.platform.notify_resume()
	assert_false(main.session.suspend_written)
	assert_false(backend.files.has("suspend"), "本进程写入的保护档恢复时清理")
	# 恢复后另有外部保护档出现：第二次恢复通知不得误删。
	var protected: SaveData = SaveData.capture(main.session.ctx.state, 100, &"suspend", &"port")
	var bytes: PackedByteArray = JSON.stringify(protected.to_dict()).to_utf8_buffer()
	backend.files["suspend"] = bytes
	main.platform.notify_resume()
	assert_eq(backend.files["suspend"], bytes, "不重复恢复、不误删")
	await main.prepare_shutdown()
	assert_eq(main.session.phase, GameFlow.Phase.QUIT)
