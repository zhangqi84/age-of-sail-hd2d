# 需求：REQ-M13-INPUT   验收：ACC-M13-INPUT
# 出处：RC-076（RCW-0013 子事件）：海上打开齿轮设置、关掉后时间停住，海面点击与侧栏菜单都没反应。
# #718 修了关设置后计时丢拍、暂停期间输入门被旧值盖回；RC5 只在尼科西亚复测过。
# 这里按 Codex 报告里的其他港补无头用例：汉堡、巴伦西亚、坎迪亚出港后在海上用齿轮打开设置、按 Esc 关掉，
# 核对时间照走、海上仍能交出命令；再写保护档（恢复档）、读回后在海上重复一遍（恢复档路径）。
# 用 HD 皮肤和真实内容，跑真实的航海阶段流程（SeaPhaseFlow），不替换规则结果。
extends UiWalkTest

## Codex 报告里出事的港（港名文本键，按名找港口编号，不写死编号）。
const PORTS: Dictionary = {
	"dos-zh:MAIN.EXE:byte:000435AA": "汉堡",
	"dos-zh:MAIN.EXE:byte:0004332C": "巴伦西亚",
	"dos-zh:MAIN.EXE:byte:000433F2": "坎迪亚",
}
## 等航海视图进入逐步输入的上限（秒）。
const READY_SECONDS: float = 20.0

var _sea_result: FlowResult


func test_hamburg() -> void:
	await _port_round("dos-zh:MAIN.EXE:byte:000435AA")


func test_valencia() -> void:
	await _port_round("dos-zh:MAIN.EXE:byte:0004332C")


func test_candia() -> void:
	await _port_round("dos-zh:MAIN.EXE:byte:000433F2")


## 每港一个用例：各自新建主场景，上一港的输入与航海流程不会串到下一港。
func _port_round(text_id: String) -> void:
	if not ready_to_walk():
		return
	var label: String = PORTS[text_id]
	var port: int = _port_by_name(text_id)
	assert_true(port >= 0, "找到%s" % label)
	if port < 0:
		return
	_fresh_state()
	_put_at_sea(port)
	var builds: int = Hd2dSeaTerrain.threaded_builds
	await _check_preferences_round(label)
	# 无头时海上区块与共用资源在主线程建，不向 WorkerThreadPool 派渲染资源构建（偶发 signal 11 的根因）。
	assert_eq(Hd2dSeaTerrain.threaded_builds, builds, "%s：无头时不在后台建渲染资源" % label)


func test_preferences_close_after_loading_suspend_save() -> void:
	if not ready_to_walk():
		return
	var port: int = _port_by_name("dos-zh:MAIN.EXE:byte:0004332C")
	assert_true(port >= 0, "找到巴伦西亚")
	if port < 0:
		return
	_fresh_state()
	_put_at_sea(port)
	_start_sea()
	assert_true(await _sea_ready(), "巴伦西亚外海进入逐步输入")
	# 生产启动把 interaction.step_input_changed 接到 session.set_step_input（main.gd）；走查底座没接，这里补上同一结果。
	session.set_step_input(&"sea")
	# 与平台挂起、关窗时相同：海上逐步输入时写保护档（恢复档）。
	assert_eq(SuspendFlow.write_protect(session, &"sea"), OK, "海上写恢复档")
	var written: Dictionary = session.ctx.state.calendar.to_dict()
	# 读恢复档：同 SuspendFlow.offer 答“继续”后的采用路径，再回到海上阶段。
	var loaded: SaveLoadResult = session.save_store.load("suspend")
	assert_eq(loaded.error, OK, "恢复档可读")
	if loaded.error != OK:
		return
	assert_true(SaveEntryFlow.adopt_loaded(session, loaded), "采用恢复档")
	assert_eq(session.resume_point, &"sea", "恢复到海上")
	assert_eq(session.ctx.state.calendar.to_dict(), written, "读回的日期就是写档时")
	session.from_port = -1
	await _check_preferences_round("巴伦西亚（读恢复档后）")


## 开局状态：按新游戏流程提交，给主角一艘船、配满船员和水粮。
func _fresh_state() -> void:
	session.adopt(GameState.new_game(data, 0))
	var state: GameState = session.ctx.state
	var hero: Dictionary = data.selectable_heroes()[0]
	var hero_id: int = hero["id"]
	state.player.hero_id = hero_id
	state.meta.hero = hero_id
	NewGameFlow.commit(session)
	state.player.money = 50000
	main.presentation.attach_session(session)
	main.combat_host.configure(
		session, main.interaction, main.ui, ArtResolver.new(main.content_directory)
	)
	# 开局主角没有船（同 test_ui_walk_combat）：按造船厂获得路径给一艘最便宜的船，主角任船长、配满船员与水粮。
	var fleet: FleetService = session.ctx.services.fleet
	var type_id: int = data.table(&"ship_types")[0]["id"]
	var uid: int = fleet.acquire_ship_at(type_id, 0)
	var inventory: ShipInventory = ShipRules.inventory(state, uid)
	inventory.captain_id = state.player.hero_id
	var ship: Ship = state.ship(uid)
	fleet.descriptor(uid).crew = ship.crew_capacity
	inventory.water = 20
	inventory.food = 20
	# 海上速度取最快一档，等候无输入步不必太久。
	state.settings.sea_delay = 1


## 从 port 出港：船队在港口坐标、停在该港，航海流程按真实出港路径（VoyageService.depart）离港。
func _put_at_sea(port: int) -> void:
	var state: GameState = session.ctx.state
	var definition: PortDef = data.port(port)
	var fleet: Fleet = state.player_fleet()
	fleet.world_x = definition.world_x
	fleet.world_y = definition.world_y
	state.world.current_port_id = port
	session.from_port = port


func _start_sea() -> void:
	session.phase = GameFlow.Phase.SEA
	session.sea_input_ready = true
	main.switch_stage(GameFlow.Phase.SEA)
	# 不等航海流程结束：用例只看它在设置开关前后是否照常推进；main 释放时随之丢弃。
	_sea_result = null
	_run_sea()


func _run_sea() -> void:
	_sea_result = await SeaPhaseFlow.run(session)


## 一轮：时间在走 → 齿轮打开设置（时间停）→ Esc 关掉 → 时间照走、海上输入仍能交出命令。
func _check_preferences_round(label: String) -> void:
	# 每轮都重新进航海流程：换开局或读恢复档后，上一轮的流程已因上下文更换退出。
	_start_sea()
	assert_true(await _sea_ready(), "%s：进入海上逐步输入" % label)
	var before: Dictionary = _clock()
	await _seconds(1.0)
	assert_ne(_clock(), before, "%s：开设置前时间在走" % label)
	var coordinator: GameUiCoordinator = main.presentation
	await RealInput.press(self, coordinator.preference_button)
	await _seconds(0.2)
	assert_true(coordinator.preferences_panel.visible, "%s：齿轮打开设置" % label)
	var paused: Dictionary = _clock()
	await _seconds(0.8)
	assert_eq(_clock(), paused, "%s：设置开着时时间停" % label)
	_press_escape()
	await _seconds(0.2)
	assert_false(coordinator.preferences_panel.visible, "%s：Esc 关掉设置" % label)
	var closed: Dictionary = _clock()
	await _seconds(1.5)
	assert_ne(_clock(), closed, "%s：关掉设置后时间照走（RC-076 原症状：停住）" % label)
	var view: Hd2dSeaView = _view()
	assert_not_null(view, "%s：海上视图还在" % label)
	if view == null:
		return
	assert_true(await _sea_ready(), "%s：关设置后仍在接海上输入" % label)
	# 侧栏“航海菜单”：交出命令后航海流程打开菜单（原症状：菜单不展开）。
	# 侧栏按钮的真实入口：航行中输入门只开一瞬，按键排队到下一次逐步输入（DEC-AUTOPILOT-PACE）。
	view.request_sidebar(&"menu")
	await _seconds(0.5)
	assert_true(main.ui.active, "%s：关设置后侧栏菜单能展开" % label)
	_press_escape()
	await _seconds(0.3)
	assert_false(main.ui.active, "%s：Esc 收起菜单" % label)
	assert_true(await _sea_ready(), "%s：收起菜单后回到海上逐步输入" % label)
	var resumed: Dictionary = _clock()
	await _seconds(1.5)
	assert_ne(_clock(), resumed, "%s：收起菜单后时间照走" % label)


func _view() -> Hd2dSeaView:
	var stage: Node = main.stage
	if not is_instance_valid(stage):
		return null
	return stage.get_node_or_null("View") as Hd2dSeaView


## 等到海上视图在等逐步输入（真实航海循环在跑）。
func _sea_ready() -> bool:
	var elapsed: float = 0.0
	while elapsed < READY_SECONDS:
		var view: Hd2dSeaView = _view()
		# DEC-AUTOPILOT-PACE：航行中输入门只开一瞬，按流程是否停在海上逐步输入（补间中也算）判断。
		if view != null and main.interaction.is_waiting_step_input():
			return true
		await get_tree().process_frame
		elapsed += get_process_delta_time()
	var view: Hd2dSeaView = _view()
	(
		gut
		. p(
			(
				"海上未就绪：流程结果 %s；阶段 %s；菜单 %s/%s；视图 %s；等待 %s；诊断 %s"
				% [
					_sea_result.kind if _sea_result != null else "未返回",
					session.phase,
					main.ui.active,
					main.ui.menu_id,
					view,
					view.controls.waiting if view != null and view.controls != null else "-",
					Diagnostics.history().slice(-8),
				]
			)
		)
	)
	return false


func _clock() -> Dictionary:
	var state: GameState = session.ctx.state
	var fleet: Fleet = state.player_fleet()
	return {
		"calendar": state.calendar.to_dict(),
		"x": fleet.world_x,
		"y": fleet.world_y,
	}


func _seconds(value: float) -> void:
	await get_tree().create_timer(value).timeout


func _press_escape() -> void:
	for pressed: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = KEY_ESCAPE
		event.physical_keycode = KEY_ESCAPE
		event.pressed = pressed
		Input.parse_input_event(event)
	Input.flush_buffered_events()


func _port_by_name(text_id: String) -> int:
	var state: GameState = session.ctx.state
	for identifier: int in state.ports.size():
		var location: PortLocation = NationDomain.location(state, identifier)
		if location != null and location.name_text_id == text_id:
			return identifier
	return -1
