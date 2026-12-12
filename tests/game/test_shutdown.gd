# 需求：REQ-M11-APP   验收：ACC-M11-APP、ACC-M13-AUDIO、ACC-X-SAVE-RECOVER
extends GutTest


func test_shutdown_unwinds_title_without_wait_rng_or_new_phase() -> void:
	var main: GameMain = GameMain.new()
	main.injected_data = GameData.load_from(SyntheticData.write_package())
	add_child_autofree(main)
	for frame: int in 4:
		await get_tree().process_frame
	assert_true(main.ui.active)
	var rng: GameRng = main.session.ctx.rng.main
	rng.set_trace(true)
	var before: int = rng.seed_state
	await main.prepare_shutdown()
	assert_eq(rng.seed_state, before)
	assert_true(rng.trace().is_empty())
	assert_not_null(main.session.ctx.state)
	assert_eq(main.session.phase, GameFlow.Phase.QUIT)
	assert_false(main.ui.active)
	assert_true(main.shutdown.ready_to_quit)
	await main.prepare_shutdown()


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
	return main


func enter_city(main: GameMain) -> void:
	for frame: int in 4:
		await get_tree().process_frame
	# 合成模板的未知海上原点不是可存范围；仅此夹具补合法值。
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


func assert_preserved(main: GameMain) -> void:
	var state: GameState = main.session.ctx.state
	var before: String = JSON.stringify(state.to_dict(), "", true)
	var rng: GameRng = state.rng.main
	rng.set_trace(true)
	var backend: MemorySaveBackend = (main.platform as MemoryPlatform).backend
	var suspended: PackedByteArray = backend.files.get("suspend", PackedByteArray())
	await main.prepare_shutdown()
	assert_same(main.session.ctx.state, state)
	assert_eq(JSON.stringify(state.to_dict(), "", true), before)
	assert_true(rng.trace().is_empty())
	var after_suspend: PackedByteArray = backend.files.get("suspend", PackedByteArray())
	assert_eq(after_suspend, suspended)
	assert_false(main.shutdown.flow_running)
	assert_eq(main.session.phase, GameFlow.Phase.QUIT)


func test_city_wait_close_keeps_written_protection_and_live_state() -> void:
	var main: GameMain = new_main()
	await enter_city(main)
	assert_true(
		main.interaction.is_waiting_step_input(),
		(
			"phase=%s kind=%s active=%s running=%s walk=%s diag=%s"
			% [
				main.session.phase,
				main.ui._kind,
				main.ui.active,
				main.shutdown.flow_running,
				main.session.ctx.services.city.get_walk_state(),
				Diagnostics.history().slice(-6)
			]
		)
	)
	main.platform.notify_suspend()
	assert_true((main.platform as MemoryPlatform).backend.files.has("suspend"))
	await assert_preserved(main)


func test_startup_continue_prompt_close_is_not_decline_and_preserves_file() -> void:
	var main: GameMain = GameMain.new()
	main.injected_data = GameData.load_from(SyntheticData.write_package())
	var platform: MemoryPlatform = MemoryPlatform.new()
	main.platform = platform
	var state: GameState = GameState.template_state(main.injected_data)
	var stored: SaveData = SaveData.capture(state, 100, &"suspend", &"port")
	platform.backend.files["suspend"] = JSON.stringify(stored.to_dict()).to_utf8_buffer()
	add_child_autofree(main)
	for frame: int in 120:
		await get_tree().process_frame
		if main.ui.active and main.ui._kind == &"confirm":
			break
	assert_eq(main.ui._kind, &"confirm")
	assert_true(main.session.suspend_checked)
	await assert_preserved(main)
	assert_true(platform.backend.files.has("suspend"))


func test_loading_close_does_not_construct_a_session() -> void:
	var main: GameMain = new_main()
	await main.prepare_shutdown()
	await get_tree().process_frame
	assert_null(main.session)
	assert_false(main.shutdown.flow_running)


func test_missing_content_close_does_not_schedule_boot_retry() -> void:
	var main: GameMain = GameMain.new()
	main.content_directory = "user://missing-close-test"
	main.platform = MemoryPlatform.new()
	var failures: Array[int] = []
	main.boot_failed.connect(func() -> void: failures.append(1))
	add_child_autofree(main)
	for frame: int in 12:
		await get_tree().process_frame
		if main.ui.active:
			break
	assert_eq(failures.size(), 1)
	assert_true(main.ui.active)
	await main.prepare_shutdown()
	for frame: int in 3:
		await get_tree().process_frame
	assert_eq(failures.size(), 1)
	assert_null(main.session)


func test_corrupt_suspend_failure_text_close_does_not_restart_title() -> void:
	var main: GameMain = GameMain.new()
	main.injected_data = GameData.load_from(SyntheticData.write_package())
	var platform: MemoryPlatform = MemoryPlatform.new()
	platform.backend.files["suspend"] = "invalid-json".to_utf8_buffer()
	main.platform = platform
	add_child_autofree(main)
	for frame: int in 20:
		await get_tree().process_frame
		if main.text_box.active:
			break
	assert_true(main.text_box.active)
	await assert_preserved(main)
	assert_false(main.ui.active)
	assert_false(main.text_box.active)


func test_facility_menu_close_preserves_old_protection_and_state() -> void:
	var main: GameMain = new_main()
	await enter_city(main)
	assert_true(main.interaction.is_waiting_step_input())
	var menus: Array[StringName] = []
	main.ui.menu_requested.connect(func(spec: MenuSpec) -> void: menus.append(spec.id))
	var city: Hd2dCityView = main.interaction.city_view as Hd2dCityView
	city.controls.answered.emit(&"move", 0)
	for frame: int in 120:
		await get_tree().process_frame
		if main.ui.active:
			break
	assert_true(main.ui.active)
	assert_true(menus.has(&"facility.harbor"))
	assert_false(main.interaction.is_waiting_step_input())
	var backend: MemorySaveBackend = (main.platform as MemoryPlatform).backend
	var protected: SaveData = SaveData.capture(main.session.ctx.state, 100, &"suspend", &"port")
	backend.files["suspend"] = JSON.stringify(protected.to_dict()).to_utf8_buffer()
	main.platform.notify_suspend()
	assert_false(main.session.suspend_written)
	var ctx: FlowContext = main.session.ctx
	var clock: Callable = main.interaction.clock
	var state: GameState = ctx.state
	var before: String = JSON.stringify(state.to_dict(), "", true)
	var protected_bytes: PackedByteArray = backend.files["suspend"]
	state.rng.main.set_trace(true)
	# 只走关窗的退出准备：prepare_shutdown 还会展开挂起的流程（测试收尾用），这里要验的是展开之前。
	await main.shutdown.prepare()
	assert_false(main.shutdown.graceful)
	assert_same(main.session.ctx, ctx)
	assert_eq(main.interaction.clock, clock)
	assert_eq(JSON.stringify(state.to_dict(), "", true), before)
	assert_eq(backend.files["suspend"], protected_bytes)
	assert_true(state.rng.main.trace().is_empty())
	assert_true(main.ui.active)
	# 测试框架仍在运行；断言完后仅终止已核有 owner 门的设施外壳。
	main.session.phase = GameFlow.Phase.QUIT
	ctx.state = null
	main.ui.submit(Choice.cancel())
	await get_tree().process_frame


func test_preferences_pause_is_a_protected_city_wait_and_unwinds() -> void:
	var main: GameMain = new_main()
	await enter_city(main)
	var city: Hd2dCityView = main.interaction.city_view as Hd2dCityView
	city.set_input_paused(true)
	assert_true(city.controls.paused)
	assert_false(city.controls.waiting)
	assert_true(main.interaction.is_waiting_step_input())
	main.platform.notify_suspend()
	assert_true(main.session.suspend_written)
	await assert_preserved(main)
	assert_true(main.shutdown.graceful)


func test_city_animation_wait_is_protected_and_unwinds() -> void:
	var main: GameMain = new_main()
	await enter_city(main)
	var city: Hd2dCityView = main.interaction.city_view as Hd2dCityView
	# 选择向右移动：这一步先结算，再由下一次 request_input 等待动画。
	city.controls.waiting = false
	city.controls.answered.emit(&"move", 1)
	await get_tree().process_frame
	assert_true(main.interaction.is_waiting_step_input())
	assert_false(city.controls.waiting)
	main.platform.notify_suspend()
	assert_true(main.session.suspend_written)
	await assert_preserved(main)
	assert_true(main.shutdown.graceful)


## ACC-X-SAVE-RECOVER
## #207 返回键（主导已定）：城市逐步输入是最外层，先询问；确认后与桌面关闭相同先写挂起保护再退出。
func test_android_back_notification_writes_city_suspend_before_safe_quit_callback() -> void:
	var main: GameMain = new_main()
	await enter_city(main)
	assert_true(main.interaction.is_waiting_step_input())
	var backend: MemorySaveBackend = (main.platform as MemoryPlatform).backend
	assert_false(backend.files.has("suspend"))
	var ctx: FlowContext = main.session.ctx
	var state: GameState = ctx.state
	var before: String = JSON.stringify(state.to_dict(), "", true)
	state.rng.main.set_trace(true)
	var callbacks: Array[bool] = []
	main.platform_hook.quit_callback = func() -> void:
		# 只记录真实通知的同步调用顺序，不退出GUT场景树。
		callbacks.append(backend.files.has("suspend") and main.session.suspend_written)
	main.platform_hook.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	assert_true(main.presentation.quit_prompt.visible, "最外层返回键先询问是否退出")
	assert_eq(callbacks, [] as Array[bool], "询问期间不得退出")
	assert_false(backend.files.has("suspend"), "询问期间不写挂起档")
	# 再按一次返回键等于“否”：关闭询问，回到城市输入。
	main.platform_hook.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	assert_false(main.presentation.quit_prompt.visible)
	assert_eq(callbacks, [] as Array[bool])
	assert_true(main.interaction.is_waiting_step_input())
	main.platform_hook.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await RealInput.press(self, main.presentation.quit_prompt.yes_button())
	assert_eq(callbacks, [true], "退出回调发生时挂起保护必须已经写完")
	assert_true(backend.files.has("suspend"))
	assert_same(main.session.ctx, ctx)
	assert_same(ctx.state, state)
	assert_eq(JSON.stringify(state.to_dict(), "", true), before)
	assert_true(state.rng.main.trace().is_empty())
	assert_true(main.interaction.is_waiting_step_input())
	await assert_preserved(main)


## ACC-X-SAVE-RECOVER
## #207：设施菜单里返回键等于“取消”，不询问、不退出、不覆盖合法边界的旧保护档。
func test_android_back_notification_in_facility_cancels_menu_and_keeps_old_suspend() -> void:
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
	var protected: SaveData = SaveData.capture(main.session.ctx.state, 100, &"suspend", &"port")
	var old_bytes: PackedByteArray = JSON.stringify(protected.to_dict()).to_utf8_buffer()
	backend.files["suspend"] = old_bytes
	var callbacks: Array[bool] = []
	main.platform_hook.quit_callback = func() -> void: callbacks.append(true)
	var menu: StringName = main.ui.menu_id
	main.platform_hook.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	assert_false(main.presentation.quit_prompt.visible, "菜单中返回键不询问退出")
	assert_eq(callbacks, [] as Array[bool])
	assert_false(main.session.suspend_written, "设施菜单不得覆盖合法边界的旧保护档")
	assert_eq(backend.files["suspend"], old_bytes)
	for frame: int in 120:
		await get_tree().process_frame
		if main.interaction.is_waiting_step_input():
			break
	assert_true(main.interaction.is_waiting_step_input(), "取消设施菜单%s后回到城市输入" % menu)
	assert_eq(backend.files["suspend"], old_bytes)
	await assert_preserved(main)


## 港内“行动 → 功能 → 储存档案/取出存档”，等到存读档列表打开。
func open_city_save_list(main: GameMain, row: int) -> void:
	var city: Hd2dCityView = main.interaction.city_view as Hd2dCityView
	city.controls.answered.emit(&"side_menu", 3)
	for answer: int in [5, row]:
		for frame: int in 120:
			await get_tree().process_frame
			if main.ui.active and not main.ui.is_save_list_open():
				break
		main.ui.submit(Choice.answer(answer))
	for frame: int in 120:
		await get_tree().process_frame
		if main.ui.is_save_list_open():
			break


## ACC-X-SAVE-RECOVER-C11
## DEC-CITY-SAVE：港内存档、读档列表停着时关窗，先按挂起规则写保护档（resume_point=city，记城内站位），
## 再像海上存档列表一样展开等待链退出；不改状态、不取随机。
func test_city_save_list_close_writes_city_protection_and_unwinds() -> void:
	for row: int in [1, 2]:
		var main: GameMain = new_main()
		await enter_city(main)
		var walk: CityWalkState = main.session.ctx.services.city.get_walk_state()
		assert_not_null(walk)
		if walk == null:
			return
		var position: Vector2i = walk.position()
		await open_city_save_list(main, row)
		assert_true(main.ui.is_save_list_open(), "第 %d 项列表已打开" % row)
		assert_true(main.session.manual_save_open)
		main.platform.notify_suspend()
		var backend: MemorySaveBackend = (main.platform as MemoryPlatform).backend
		assert_true(backend.files.has("suspend"))
		var store: SaveStore = SaveStore.new(backend)
		var loaded: SaveLoadResult = store.load("suspend")
		assert_eq(loaded.error, OK)
		if loaded.error == OK:
			assert_eq(loaded.data.kind, &"suspend")
			assert_eq(loaded.data.resume_point, &"city")
			var mark: Dictionary = loaded.data.city
			var camera_x: int = mark["camera_x"]
			var camera_y: int = mark["camera_y"]
			var relative_x: int = mark["relative_x"]
			var relative_y: int = mark["relative_y"]
			assert_eq(Vector2i(camera_x + relative_x, camera_y + relative_y), position)
		await assert_preserved(main)
		assert_true(main.shutdown.graceful, "存读档列表是安全点，展开等待链退出")
