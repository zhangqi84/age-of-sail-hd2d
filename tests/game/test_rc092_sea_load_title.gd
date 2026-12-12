# 验收：无（RC-092 回归场景，需 NEWKOUKAI2_DATA）
# 用户 11-07 定：用新档在海上读档后返回标题，通过就按“只限 RC2 旧档”关闭。本场景按玩家操作走一遍：
# 新开进度停在港外海上 → 标题读档进海上 → 海上功能菜单存一个手动档 → 海上功能菜单读回这个档 →
# 齿轮“返回标题画面”点“是”，必须回到标题；再换一个新的 GameMain（等于重开进程）从标题读同一档，
# 齿轮返回标题也要成功。两种视图各走一遍。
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


func _scenario() -> void:
	if _directory().is_empty():
		pending("需要 NEWKOUKAI2_DATA")
		return
	var data: GameData = GameData.load_from(_directory())
	var platform: MemoryPlatform = MemoryPlatform.new()
	_new_sea_save(data, platform.backend)
	var main: GameMain = await _boot(data, platform)
	await _load_from_title(main, "slot_01")
	var controls: TravelInput = await _at_sea(main)
	if controls == null:
		return
	# 海上功能菜单存手动档到第 2 格。
	await _open_sea_options(main, controls)
	await _answer(main, &"app.sea_options", SEA_OPTIONS_SAVE)
	var save_index: int = _slot_index(main, false, "slot_02")
	assert_gte(save_index, 0)
	# 第 2 格是空档：直接写入，不再问（A2 城市 16）。
	await _answer(main, &"app.save", save_index)
	await _cancel(main, &"app.sea_options")
	for frame: int in 600:
		await get_tree().process_frame
		if main.ui.active and main.ui.menu_id in SEA_MENUS:
			break
	assert_true(main.ui.active)
	assert_has(SEA_MENUS, main.ui.menu_id)
	main.ui.submit(Choice.cancel())
	controls = await _at_sea(main)
	var store: SaveStore = SaveStore.new(platform.backend, data)
	var saved: SaveLoadResult = store.load("slot_02")
	assert_eq(saved.error, OK, "海上存下了手动档")
	if saved.error == OK:
		assert_eq(saved.data.resume_point, &"sea", "存成海上续航档")
	# 海上功能菜单读回这个档。
	await _open_sea_options(main, controls)
	await _answer(main, &"app.sea_options", SEA_OPTIONS_LOAD)
	await _answer(main, &"app.load", _slot_index(main, true, "slot_02"))
	await _answer(main, &"", YES)
	controls = await _at_sea(main)
	await _gear_return_title(main, "海上读档后齿轮返回标题，回到标题")
	# 重开进程：新的 GameMain 从标题读同一个海上档，再返回标题。
	await main.prepare_shutdown()
	main.queue_free()
	await get_tree().process_frame
	var again: GameMain = await _boot(data, platform)
	await _load_from_title(again, "slot_02")
	await _at_sea(again)
	await _gear_return_title(again, "重开后读同一海上档，齿轮返回标题，回到标题")


func test_hd2d_new_save_sea_load_returns_to_title() -> void:
	await _scenario()
