# 验收：无（RC-302，RCW-0039 RC9 复测：suspend 冷恢复回海上，点海面航行后齿轮“返回标题画面”点“是”仍留海图）
# RC-092 复发路径：海上写下挂起保护档 suspend → 新进程启动时选“继续上次的游戏” → 回到海上 → 点海面
# （这一格找不到航路时停船并弹“找不到通往目的港的航路。”等确认）→ 打开设置 → 齿轮“返回标题画面”点“是”，
# 必须回到标题。以前返回标题逐层发取消键，文字页不认取消，试满次数放弃，停在海图上。
# 另测任意点选格中返回标题。
extends HdReleaseTest


class MemoryPlatform:
	extends DesktopPlatformServices
	var backend: MemorySaveBackend = MemorySaveBackend.new()

	func storage() -> SaveBackend:
		return backend


const SEA_MENU_OPTIONS: int = 5
const SEA_OPTIONS_SAVE: int = 1
const SEA_OPTIONS_LOAD: int = 2
const YES: int = 1
const SEA_MENUS: Array[StringName] = [&"sea.29", &"sea.46"]

var _mains: Array[GameMain] = []


func after_each() -> void:
	for main: GameMain in _mains:
		if is_instance_valid(main):
			await main.prepare_shutdown()
	_mains.clear()
	await super.after_each()


func _directory() -> String:
	return OS.get_environment("NEWKOUKAI2_DATA")


## 离线会话按正式开局提交第一位主角，舰队放到出发港外一格的海上，写成海上手动档（新档）。
func _new_sea_save(data: GameData, backend: SaveBackend) -> void:
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	assert_true(session.reset_title())
	var hero_id: int = data.selectable_heroes()[0]["id"]
	session.ctx.state.player.hero_id = hero_id
	session.ctx.state.meta.hero = hero_id
	NewGameFlow.commit(session)
	var state: GameState = session.ctx.state
	var port: PortDef = data.port(state.world.current_port_id)
	var fleet: Fleet = state.player_fleet()
	fleet.world_x = port.world_x
	fleet.world_y = port.world_y
	state.world.current_port_id = -1
	var store: SaveStore = SaveStore.new(backend, data)
	assert_eq(store.save("slot_01", SaveData.capture(state, 1, &"manual", &"sea")), OK)


func _boot(data: GameData, platform: MemoryPlatform) -> GameMain:
	var main: GameMain = GameMain.new()
	_mains.append(main)
	main.views = ViewSet.new()
	main.content_directory = _directory()
	main.injected_data = data
	main.platform = platform
	add_child_autofree(main)
	for frame: int in 300:
		await get_tree().process_frame
		if main.session != null and main.ui.active and main.ui.menu_id == &"app.title":
			break
	assert_eq(main.ui.menu_id, &"app.title", "启动到标题")
	return main


## 等界面弹出指定菜单（空串表示任意，例如是/否框）再交答案。
func _answer(main: GameMain, menu_id: StringName, value: int) -> void:
	for frame: int in 600:
		await get_tree().process_frame
		if main.ui.active and (menu_id == &"" or main.ui.menu_id == menu_id):
			break
	assert_true(main.ui.active, "等到 %s" % menu_id)
	if menu_id != &"":
		assert_eq(main.ui.menu_id, menu_id)
	main.ui.submit(Choice.answer(value))


func _cancel(main: GameMain, menu_id: StringName) -> void:
	for frame: int in 600:
		await get_tree().process_frame
		if main.ui.active and main.ui.menu_id == menu_id:
			break
	assert_eq(main.ui.menu_id, menu_id)
	main.ui.submit(Choice.cancel())


func _slot_index(main: GameMain, loading: bool, slot: String) -> int:
	var menu: SaveMenuSpec = SaveEntryFlow.build_menu(main.session, loading)
	for index: int in menu.slots.size():
		if menu.slots[index].slot == slot:
			return index
	return -1


## 等到海上、视图在等逐步输入。
func _at_sea(main: GameMain) -> TravelInput:
	for frame: int in 900:
		await get_tree().process_frame
		if (
			main.session.phase == GameFlow.Phase.SEA
			and main.interaction.is_waiting_step_input()
			and not main.ui.active
		):
			break
	assert_eq(main.session.phase, GameFlow.Phase.SEA, "在海上")
	var controls: TravelInput = main.presentation.view.get("controls")
	assert_not_null(controls)
	# DEC-AUTOPILOT-PACE：航行中无输入步当帧交出，输入门只开一瞬；关掉无输入步，让视图停下等输入，用例照旧直接交命令。
	main.presentation.view.set("idle_steps", false)
	# 按引擎时间等这一 tick 的补间走完（抛锚时也有一整个周期的补间），无头帧很短，不按帧数等。
	var waited: float = 0.0
	while controls != null and not controls.waiting and waited < 5.0:
		await get_tree().process_frame
		waited += get_process_delta_time()
	return controls


func _load_from_title(main: GameMain, slot: String) -> void:
	var index: int = _slot_index(main, true, slot)
	assert_gte(index, 0, "标题读档列表里有 %s" % slot)
	await _answer(main, &"app.title", 0)
	await _answer(main, &"app.load", index)
	await _answer(main, &"", YES)


## 海上菜单：航行中是 sea.29，抛锚时是 sea.46，“设置”都在第 6 项。
## HD2D 视图在补间动画里 waiting 仍为真，这时交的命令没人接，菜单不出来：没弹出就再交一次。
func _open_sea_options(main: GameMain, controls: TravelInput) -> void:
	for attempt: int in 5:
		for frame: int in 300:
			if controls.waiting:
				break
			await get_tree().process_frame
		controls.submit(&"menu", 0)
		for frame: int in 120:
			await get_tree().process_frame
			if main.ui.active and main.ui.menu_id in SEA_MENUS:
				break
		if main.ui.active and main.ui.menu_id in SEA_MENUS:
			break
	assert_true(main.ui.active, "海上菜单弹出")
	assert_has(SEA_MENUS, main.ui.menu_id)
	main.ui.submit(Choice.answer(SEA_MENU_OPTIONS))


## 齿轮“返回标题画面”点“是”，必须回到标题。
func _gear_return_title(main: GameMain, why: String) -> void:
	var errors: int = get_errors().size()
	main.presentation.leave_game.ask_title()
	await RealInput.press(self, main.presentation.quit_prompt.yes_button())
	for frame: int in 600:
		await get_tree().process_frame
		if main.session.phase == GameFlow.Phase.TITLE:
			break
	assert_eq(main.session.phase, GameFlow.Phase.TITLE, why)
	assert_eq(get_errors().size(), errors, "返回标题过程中没有新报错")
	for frame: int in 300:
		await get_tree().process_frame
		if main.ui.active and main.ui.menu_id == &"app.title":
			break
	assert_eq(main.ui.menu_id, &"app.title", "标题菜单重新出现")


## 海上写挂起保护档（与关窗、Cmd+Q 同一个 suspend 槽），舰队在出发港外。
func _suspend_at_sea(data: GameData, backend: SaveBackend) -> void:
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	assert_true(session.reset_title())
	var hero_id: int = data.selectable_heroes()[0]["id"]
	session.ctx.state.player.hero_id = hero_id
	session.ctx.state.meta.hero = hero_id
	NewGameFlow.commit(session)
	var state: GameState = session.ctx.state
	var port: PortDef = data.port(state.world.current_port_id)
	var fleet: Fleet = state.player_fleet()
	fleet.world_x = port.world_x
	fleet.world_y = port.world_y
	state.world.current_port_id = -1
	var store: SaveStore = SaveStore.new(backend, data)
	assert_eq(store.save("suspend", SaveData.capture(state, 1, &"suspend", &"sea")), OK)


## 点海面：选框里离舰队至少 4 格的一格可航海面，与 Hd2dSeaView._target 同一出口（destination）。
func _click_sea(main: GameMain, controls: TravelInput) -> bool:
	var voyage: VoyageService = main.session.ctx.services.voyage
	var fleet: Fleet = main.session.ctx.state.player_fleet()
	var here: Vector2i = Vector2i(fleet.world_x, fleet.world_y)
	var view: Node = main.presentation.view
	var box: Rect2i = Rect2i()
	if view.get("origin") != null:
		var origin: Vector2i = view.get("origin")
		box = Rect2i(origin, Vector2i(WorldService.MAP_PICK_CELLS, WorldService.MAP_PICK_CELLS))
	# 由远到近试选框里的可航海面，找到第一格就点。
	for radius: int in range(8, 2, -1):
		for dy: int in range(-radius, radius + 1):
			for dx: int in range(-radius, radius + 1):
				if maxi(absi(dx), absi(dy)) != radius:
					continue
				var cell: Vector2i = here + Vector2i(dx, dy)
				if box.has_area() and not box.has_point(cell):
					continue
				if not voyage.is_passable(cell):
					continue
				view.set("_queued_pick", cell)
				controls.waiting = false
				controls.answered.emit(&"destination", 0)
				return true
	return false


func _scenario() -> void:
	if _directory().is_empty():
		pending("需要 NEWKOUKAI2_DATA")
		return
	var data: GameData = GameData.load_from(_directory())
	var platform: MemoryPlatform = MemoryPlatform.new()
	_suspend_at_sea(data, platform.backend)
	var main: GameMain = await _boot_resume(data, platform)
	if main == null:
		return
	var controls: TravelInput = await _at_sea(main)
	if controls == null:
		return
	var start: int = main.session.ctx.state.calendar.tick
	assert_true(_click_sea(main, controls), "点到一格可航海面")
	# 点海面后要么在航行（时刻在走），要么停船弹提示等确认；按真实时间等，最多 8 秒。
	for tenth: int in 80:
		await get_tree().create_timer(0.1).timeout
		if main.session.ctx.state.calendar.tick != start or main.text_box.active:
			break
	assert_true(
		main.session.ctx.state.calendar.tick != start or main.text_box.active, "点海面后在航行或等提示"
	)
	# 这时打开设置（暂停），再从齿轮返回标题。
	main.ui.preferences_requested.emit()
	for frame: int in 10:
		await get_tree().process_frame
	await _gear_return_title(main, "suspend 冷恢复后点海面再齿轮返回标题，回到标题")


## 启动到标题前先问“继续上次的游戏？”，答“是”读回挂起档。
func _boot_resume(data: GameData, platform: MemoryPlatform) -> GameMain:
	var main: GameMain = GameMain.new()
	_mains.append(main)
	main.views = ViewSet.new()
	main.content_directory = _directory()
	main.injected_data = data
	main.platform = platform
	add_child_autofree(main)
	for frame: int in 300:
		await get_tree().process_frame
		if main.session != null and main.ui.active:
			break
	assert_true(main.ui.active, "启动后先问继续")
	assert_ne(main.ui.menu_id, &"app.title", "有挂起档时先问继续，不直接出标题")
	main.ui.submit(Choice.answer(YES))
	return main


func test_hd2d_suspend_resume_sail_returns_to_title() -> void:
	await _scenario()


## RCW-0039 实机：点海面航行到达选定点后，原版重开任意点选格（CH368CC；RC-417 起到达即结束、不再重开，
## 但菜单“任意点”打开选格不选仍是同一状态），舰队停着、时刻不走，
## 这时齿轮返回标题。选格时 waiting 为真但不收命令，以前排好的返回标题一直交不上。
func _pick_scenario() -> void:
	if _directory().is_empty():
		pending("需要 NEWKOUKAI2_DATA")
		return
	var data: GameData = GameData.load_from(_directory())
	var platform: MemoryPlatform = MemoryPlatform.new()
	_suspend_at_sea(data, platform.backend)
	var main: GameMain = await _boot_resume(data, platform)
	if main == null:
		return
	var controls: TravelInput = await _at_sea(main)
	if controls == null:
		return
	# 打开任意点选格、不选格（与到达后重开选格同一状态）。
	controls.waiting = false
	controls.answered.emit(&"destination", 0)
	for frame: int in 120:
		await get_tree().process_frame
		if controls.is_map_mode():
			break
	assert_true(controls.is_map_mode(), "停在任意点选格")
	main.ui.preferences_requested.emit()
	for frame: int in 10:
		await get_tree().process_frame
	await _gear_return_title(main, "任意点选格中齿轮返回标题，回到标题")


func test_hd2d_pick_mode_returns_to_title() -> void:
	await _pick_scenario()
