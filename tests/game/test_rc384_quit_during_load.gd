# 验收：无（RC-384 补：读档黑屏中点窗口 ×，实机时机抢不到，用例在加载遮罩盖着的那一刻注入关窗请求）
# 标题读档 → 加载遮罩盖住画面时收到关窗请求：退出问句盖在遮罩上、指针点得到“是”“否”。
# 点“是”：只退出一次，不穿到底下的菜单；点“否”：问句收起，读档照常走完进港，遮罩收起，
# 不留标题菜单、问句，城市里的界面照常接输入。需 NEWKOUKAI2_DATA。
extends HdReleaseTest


class MemoryPlatform:
	extends DesktopPlatformServices
	var backend: MemorySaveBackend = MemorySaveBackend.new()

	func storage() -> SaveBackend:
		return backend


const YES: int = 1

var _main: GameMain
var _quits: Array[int] = []


func after_each() -> void:
	if is_instance_valid(_main):
		await _main.prepare_shutdown()
	_main = null
	await super.after_each()


func _directory() -> String:
	return OS.get_environment("NEWKOUKAI2_DATA")


## 离线会话按正式开局提交第一位主角（停在出发港），写成港内手动档。
func _port_save(data: GameData, backend: SaveBackend) -> void:
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	assert_true(session.reset_title())
	var hero_id: int = data.selectable_heroes()[0]["id"]
	session.ctx.state.player.hero_id = hero_id
	session.ctx.state.meta.hero = hero_id
	NewGameFlow.commit(session)
	var store: SaveStore = SaveStore.new(backend, data)
	assert_eq(store.save("slot_01", SaveData.capture(session.ctx.state, 1, &"manual", &"port")), OK)


func _wait_menu(menu_id: StringName) -> void:
	for frame: int in 600:
		await get_tree().process_frame
		if _main.ui.active and (menu_id == &"" or _main.ui.menu_id == menu_id):
			return


func _slot_index(slot: String) -> int:
	var menu: SaveMenuSpec = SaveEntryFlow.build_menu(_main.session, true)
	for index: int in menu.slots.size():
		if menu.slots[index].slot == slot:
			return index
	return -1


## 启动到标题、读 slot_01，确认后等加载遮罩盖上，当场注入关窗请求；返回问句（没等到遮罩时为空）。
func _close_during_load() -> QuitPrompt:
	if _directory().is_empty():
		pending("需要 NEWKOUKAI2_DATA")
		return null
	var data: GameData = GameData.load_from(_directory())
	var platform: MemoryPlatform = MemoryPlatform.new()
	_port_save(data, platform.backend)
	_main = GameMain.new()
	_main.views = ViewSet.new()
	_main.content_directory = _directory()
	_main.injected_data = data
	_main.platform = platform
	add_child_autofree(_main)
	await _wait_menu(&"app.title")
	assert_eq(_main.ui.menu_id, &"app.title", "启动到标题")
	_quits.clear()
	_main.platform_hook.quit_callback = func() -> void: _quits.append(1)
	var index: int = _slot_index("slot_01")
	assert_gte(index, 0, "读档列表里有 slot_01")
	_main.ui.submit(Choice.answer(0))
	await _wait_menu(&"app.load")
	assert_eq(_main.ui.menu_id, &"app.load")
	_main.ui.submit(Choice.answer(index))
	await _wait_menu(&"")
	_main.ui.submit(Choice.answer(YES))
	var loading: Control = _main.presentation.loading
	for frame: int in 600:
		if loading.is_visible_in_tree():
			break
		await get_tree().process_frame
	assert_true(loading.is_visible_in_tree(), "读档时盖上加载遮罩")
	if not loading.is_visible_in_tree():
		return null
	_main.platform_hook.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	await wait_process_frames(2)
	var prompt: QuitPrompt = _main.presentation.quit_prompt
	assert_true(prompt.is_visible_in_tree(), "遮罩期间关窗先问")
	return prompt


## 指针落在问句按钮上（不被加载遮罩、底下的菜单截走）。
func _reachable(button: Button, words: String) -> void:
	var at: Vector2 = button.get_global_rect().get_center()
	var hit: Control = await RealInput.hovered(get_tree(), get_viewport(), at)
	assert_eq(hit, button, "%s：指针落在按钮上，实为 %s" % [words, hit])


func test_yes_during_load_quits_once_without_click_through() -> void:
	var prompt: QuitPrompt = await _close_during_load()
	if prompt == null:
		return
	await _reachable(prompt.yes_button(), "是")
	watch_signals(_main.ui)
	await RealInput.click_control(get_tree(), prompt.yes_button())
	await wait_process_frames(4)
	assert_eq(_quits.size(), 1, "点“是”退出一次")
	assert_signal_not_emitted(_main.ui, "answered", "点“是”不穿到底下的菜单")


func test_no_during_load_finishes_loading_into_port() -> void:
	var prompt: QuitPrompt = await _close_during_load()
	if prompt == null:
		return
	await _reachable(prompt.no_button(), "否")
	await RealInput.click_control(get_tree(), prompt.no_button())
	await wait_process_frames(2)
	assert_false(prompt.is_visible_in_tree(), "点“否”收起问句")
	var loading: Control = _main.presentation.loading
	for frame: int in 1200:
		if not loading.is_visible_in_tree() and _main.session.phase == GameFlow.Phase.PORT:
			break
		await get_tree().process_frame
	assert_eq(_quits.size(), 0, "点“否”不退出")
	assert_eq(_main.session.phase, GameFlow.Phase.PORT, "读档照常进港")
	assert_false(loading.is_visible_in_tree(), "加载遮罩收起")
	assert_ne(_main.ui.menu_id, &"app.title", "不留标题菜单")
	assert_ne(_main.ui.menu_id, &"app.load", "不留读档列表")
	assert_false(prompt.is_visible_in_tree(), "不留退出问句")
	# 再次关窗仍能问、能取消：问句状态没卡住。
	_main.platform_hook.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	await wait_process_frames(2)
	assert_true(prompt.is_visible_in_tree(), "进港后关窗照常问")
	await RealInput.click_control(get_tree(), prompt.no_button())
	await wait_process_frames(2)
	assert_false(prompt.is_visible_in_tree())
	assert_eq(_quits.size(), 0)
