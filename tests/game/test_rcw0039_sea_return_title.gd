# 验收：无（RCW-0039 回归：海上读档后从齿轮菜单返回标题，确认后仍停在海图；需 NEWKOUKAI2_DATA）
# 用真实数据按正式开局造一个停在港外海上的手动档，从标题读回；在输入门关着（自动航行两步之间）时
# 确认齿轮菜单的“返回标题画面”，不能补发取消把功能菜单开开关关，门一开就回到标题。
extends HdReleaseTest


class MemoryPlatform:
	extends DesktopPlatformServices
	var backend: MemorySaveBackend = MemorySaveBackend.new()

	func storage() -> SaveBackend:
		return backend


## 记下 LeaveGame 推进视口的取消动作（每次按下记一条）。
class CancelRecorder:
	extends Node
	var count: int = 0

	func _input(event: InputEvent) -> void:
		var action: InputEventAction = event as InputEventAction
		if action != null and action.action == &"app_cancel" and action.pressed:
			count += 1


var _mains: Array[GameMain] = []


func after_each() -> void:
	for main: GameMain in _mains:
		if is_instance_valid(main):
			await main.prepare_shutdown()
	_mains.clear()
	await super.after_each()


func _directory() -> String:
	return OS.get_environment("NEWKOUKAI2_DATA")


## 离线会话按正式开局提交第一位主角，把舰队移到出发港外一格的海上，写成“海上续航”的手动档。
func _sea_save(data: GameData, backend: SaveBackend) -> void:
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


func _answer(main: GameMain, choice: Choice) -> void:
	for frame: int in 300:
		await get_tree().process_frame
		if main.ui.active:
			break
	main.ui.submit(choice)


## early 为真：确认返回标题后不去重开视图的输入门，只按引擎时间等下一次逐步输入自己把 return_title 取走。
## 这是服务器上（帧慢）必现的时序：等的那 30 帧里航行的这一 tick 已走完，回到标题、海上视图连同
## controls 一起释放，再读 controls 就是访问已释放对象。
func _test_views(early: bool = false) -> void:
	if _directory().is_empty():
		pending("需要 NEWKOUKAI2_DATA")
		return
	var data: GameData = GameData.load_from(_directory())
	var platform: MemoryPlatform = MemoryPlatform.new()
	_sea_save(data, platform.backend)
	var main: GameMain = GameMain.new()
	_mains.append(main)
	main.views = ViewSet.new()
	main.content_directory = _directory()
	main.injected_data = data
	main.platform = platform
	add_child_autofree(main)
	var menu: SaveMenuSpec
	for frame: int in 300:
		await get_tree().process_frame
		if main.session != null and main.ui.active and main.ui.menu_id == &"app.title":
			break
	menu = SaveEntryFlow.build_menu(main.session, true)
	var slot_index: int = -1
	for index: int in menu.slots.size():
		if menu.slots[index].slot == "slot_01":
			slot_index = index
	assert_gte(slot_index, 0, "标题读档列表里有这个海上档")
	await _answer(main, Choice.answer(0))
	await _answer(main, Choice.answer(slot_index))
	await _answer(main, Choice.answer(1))
	for frame: int in 600:
		await get_tree().process_frame
		if main.session.phase == GameFlow.Phase.SEA and main.interaction.is_waiting_step_input():
			break
	assert_eq(main.session.phase, GameFlow.Phase.SEA, "读档后在海上")
	var controls: TravelInput = main.presentation.view.get("controls")
	assert_not_null(controls)
	if controls == null:
		return
	# 海上自动航行两步之间：输入门关着、逐步输入种类为空。此时确认返回标题，不能补发取消
	# （会被记下、补交成“打开功能菜单”，菜单开了又被取消关掉，来回转圈交不上）。
	var recorder: CancelRecorder = CancelRecorder.new()
	add_child_autofree(recorder)
	controls.waiting = false
	main.interaction._set_step_input(&"")
	var leave: LeaveGame = main.presentation.leave_game
	leave.ask_title()
	await RealInput.press(self, main.presentation.quit_prompt.yes_button())
	for frame: int in 30:
		await get_tree().process_frame
	assert_eq(recorder.count, 0, "不在菜单、对话里时不补发取消")
	var waited: float = 0.0
	while early and main.session.phase != GameFlow.Phase.TITLE and waited < 5.0:
		await get_tree().process_frame
		waited += get_process_delta_time()
	# 这几十帧里下一次逐步输入可能已经把 return_title 取走：回到标题后海上视图与 controls 已释放，不再读它。
	if main.session.phase != GameFlow.Phase.TITLE and is_instance_valid(controls):
		assert_false(early, "不重开输入门，下一次逐步输入也会把 return_title 取走")
		assert_eq(controls._queued, &"", "没有排进“打开功能菜单”")
		assert_false(main.ui.active, "没有弹出功能菜单")
		main.interaction._set_step_input(&"sea")
		# 下一步输入门重新打开：交上 return_title，回到标题。
		controls.waiting = true
	# 按引擎时间等：航行中这一 tick 的补间走完（抛锚时一整个周期），下一次逐步输入取走排好的 return_title。
	waited = 0.0
	while main.session.phase != GameFlow.Phase.TITLE and waited < 5.0:
		await get_tree().process_frame
		waited += get_process_delta_time()
	assert_eq(main.session.phase, GameFlow.Phase.TITLE, "海上读档后确认返回标题，回到标题")
	assert_eq(recorder.count, 0, "回标题全程不补发取消")


## 排好的 return_title 由下一次海上逐步输入直接取走，不等视图的输入门。
## 界面节点挂进场景树、随用例自动释放：只 new 不进树再手动 free，构造里建的子资源会在退出时报泄漏
## （8 个 ObjectDB、2 个 CanvasItem RID、3 个资源，分片进程因此非零退出）。
func test_queued_step_action_is_taken_by_next_sea_input() -> void:
	var host: GameUi = GameUi.new()
	var box: GameTextBox = GameTextBox.new()
	add_child_autofree(host)
	add_child_autofree(box)
	var interaction: GameInteraction = GameInteraction.new(host, box)
	interaction.sea_view = add_child_autofree(SeaViewBase.new())
	interaction.clock = func() -> int: return 0
	interaction.queue_step_action(&"return_title")
	var command: SeaCommand = await interaction.sea_input()
	assert_eq(command.action, &"return_title")
	interaction.queue_step_action(&"return_title")
	interaction.queue_step_action(&"")
	assert_eq(interaction._queued_step_action, &"", "空串清掉排队命令")


func test_hd2d_sea_after_loading_returns_to_title() -> void:
	await _test_views()


## 服务器必现的那条时序（主导 2026-11-15）：不重开输入门，下一次逐步输入先到、海上视图先释放。
## HD-2D 视图的航行 tick 会自己走到下一次逐步输入。
func test_hd2d_sea_returns_to_title_when_next_step_comes_first() -> void:
	await _test_views(true)
