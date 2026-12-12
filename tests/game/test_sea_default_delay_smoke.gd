# 需求：REQ-M13-INPUT   验收：ACC-M13-INPUT
# 出处：RC-403 同源补强（C2 根源治理）。RC-403 的崩溃只在航海速度 0（设置里最快一档）下出现，
# 而存量整机海上用例为了少等都把航海速度调成 1，0 这条路没人走。这里新开局默认设置（数据 initial_state）
# 与最快一档（0）各出港一次，在海上用真实点击与按键走一遍常用操作：Tab 航海菜单、F1 情报、齿轮设置、
# F12 设置、关窗退出确认答“否”。每一步之后核对时间照走、仍在接海上输入、没有引擎错误。
# 发布配置（UiWalkTest：HD 皮肤加 art_release 特性），跑真实的航海阶段流程（SeaPhaseFlow）。
extends UiWalkTest

## 巴伦西亚港名文本键（按名找港口编号，不写死编号）。
const PORT_TEXT: String = "dos-zh:MAIN.EXE:byte:0004332C"
## 等航海视图进入逐步输入的上限（秒）。
const READY_SECONDS: float = 20.0

var _sea_result: FlowResult


## 测试自己起的航海流程收尾时要展开：先标 flow_running，after_each 走生产关机的 prepare_shutdown 放弃上下文、
## 释放输入，让挂起的协程走完；否则协程泄漏到进程退出，退出析构时偶发崩溃（同 test_rc042_city_click_crowd）。
func after_each() -> void:
	if is_instance_valid(main):
		await main.prepare_shutdown()
	await super()


## 新开局默认设置（数据 initial_state 的航海速度）出海走一轮。
func test_new_game_default_settings_sea_common_actions() -> void:
	await _voyage(-1)


## 航海速度拉到最快（0，RC-403 触发条件）出海走一轮。
func test_fastest_sea_delay_sea_common_actions() -> void:
	await _voyage(0)


## delay 为 -1 时保持新开局默认值，否则改成 delay。
func _voyage(delay: int) -> void:
	if not ready_to_walk():
		return
	_fresh_state()
	var settings: SessionSettings = session.ctx.state.settings
	var initial: Dictionary = data.initial_state()
	var defaults: Dictionary = initial["settings"]
	assert_eq(settings.sea_delay, SessionSettings.from_dict(defaults).sea_delay, "新开局照数据默认值")
	if delay >= 0:
		settings.sea_delay = delay
	var port: int = _port_by_name(PORT_TEXT)
	assert_true(port >= 0, "找到巴伦西亚")
	if port < 0:
		return
	_put_at_sea(port)
	_start_sea()
	assert_true(await _sea_ready(), "巴伦西亚外海进入逐步输入")
	var errors: int = get_errors().size()
	var coordinator: GameUiCoordinator = main.presentation
	# ① Tab 打开航海菜单、F1 打开情报，各用 Esc 收起（还没开过任何面板）。
	await _menu_round("开局 Tab 航海菜单", KEY_TAB)
	await _menu_round("开局 F1 情报", KEY_F1)
	# ② 齿轮（真实点击）打开设置，Esc 关掉。
	await RealInput.press(self, coordinator.preference_button)
	await _seconds(0.3)
	assert_true(coordinator.preferences_panel.visible, "齿轮打开设置")
	await _paused_frames("齿轮设置")
	_key(KEY_ESCAPE)
	await _after("齿轮设置", func() -> bool: return not coordinator.preferences_panel.visible)
	# ③ 关过设置之后再开航海菜单（RC-408：鼠标点开齿轮再关设置后焦点不再留在齿轮上）。
	await _menu_round("关设置后 Tab 航海菜单", KEY_TAB)
	# ④ F12 打开设置，再按 F12 关掉。
	_key(KEY_F12)
	await _seconds(0.3)
	assert_true(coordinator.preferences_panel.visible, "F12 打开设置")
	await _paused_frames("F12 设置")
	_key(KEY_F12)
	await _after("F12 设置", func() -> bool: return not coordinator.preferences_panel.visible)
	# ⑤ 关窗：退出确认出现、海上暂停；真实点击“否”收起。
	main.platform_hook.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	await _seconds(0.3)
	var prompt: QuitPrompt = coordinator.quit_prompt
	assert_true(prompt.visible, "关窗先问")
	await _paused_frames("退出确认")
	await RealInput.press(self, prompt.no_button())
	await _after("退出确认", func() -> bool: return not prompt.visible)
	assert_eq(get_errors().size(), errors, "整轮没有引擎错误")


## 按键打开海上菜单（流程菜单），Esc 收起；打不开时记下焦点、输入门与指令列状态。
func _menu_round(label: String, code: Key) -> void:
	_key(code)
	var opened: bool = await _until(func() -> bool: return main.ui.active, 4.0)
	var view: Hd2dSeaView = _view()
	assert_true(
		opened,
		(
			"%s：打开（菜单 %s；焦点 %s；等输入 %s；指令列展开 %s）"
			% [
				label,
				main.ui.menu_id,
				get_viewport().gui_get_focus_owner(),
				view.controls.waiting if view != null and view.controls != null else "-",
				main.presentation.hud.sea_menu.open,
			]
		)
	)
	if not opened:
		return
	_key(KEY_ESCAPE)
	await _after(label, func() -> bool: return not main.ui.active)


## 开局状态：按新游戏流程提交，给主角一艘船、配满船员和水粮；设置保持新开局默认值。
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
	var fleet: FleetService = session.ctx.services.fleet
	var type_id: int = data.table(&"ship_types")[0]["id"]
	var uid: int = fleet.acquire_ship_at(type_id, 0)
	var inventory: ShipInventory = ShipRules.inventory(state, uid)
	inventory.captain_id = state.player.hero_id
	var ship: Ship = state.ship(uid)
	fleet.descriptor(uid).crew = ship.crew_capacity
	inventory.water = 20
	inventory.food = 20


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
	_sea_result = null
	_run_sea()


func _run_sea() -> void:
	main.shutdown.flow_running = true
	_sea_result = await SeaPhaseFlow.run(session)
	main.shutdown.flow_running = false


## 暂停中：时间停住，且进程照常出帧（RC-403 原症状：同一帧无限重挂空拍，卡死后崩溃）。
func _paused_frames(label: String) -> void:
	var paused: Dictionary = _clock()
	var frames: int = Engine.get_process_frames()
	await _seconds(0.6)
	assert_eq(_clock(), paused, "%s：暂停时时间停" % label)
	assert_gt(Engine.get_process_frames() - frames, 3, "%s：暂停时照常出帧" % label)


## 收起之后：界面已收、仍在接海上输入、时间照走。
func _after(label: String, closed: Callable) -> void:
	assert_true(await _until(closed), "%s：收起" % label)
	assert_true(await _sea_ready(), "%s：收起后回到海上逐步输入" % label)
	var resumed: Dictionary = _clock()
	await _seconds(1.0)
	assert_ne(_clock(), resumed, "%s：收起后时间照走" % label)


func _until(done: Callable, limit: float = 2.0) -> bool:
	var elapsed: float = 0.0
	while elapsed < limit:
		var now: bool = done.call()
		if now:
			return true
		await get_tree().process_frame
		elapsed += get_process_delta_time()
	var last: bool = done.call()
	return last


func _view() -> Hd2dSeaView:
	var stage: Node = main.stage
	if not is_instance_valid(stage):
		return null
	return stage.get_node_or_null("View") as Hd2dSeaView


func _sea_ready() -> bool:
	var elapsed: float = 0.0
	while elapsed < READY_SECONDS:
		if _view() != null and main.interaction.is_waiting_step_input():
			return true
		await get_tree().process_frame
		elapsed += get_process_delta_time()
	(
		gut
		. p(
			(
				"海上未就绪：流程结果 %s；阶段 %s；菜单 %s/%s；诊断 %s"
				% [
					_sea_result.kind if _sea_result != null else "未返回",
					session.phase,
					main.ui.active,
					main.ui.menu_id,
					Diagnostics.history().slice(-8),
				]
			)
		)
	)
	return false


func _clock() -> Dictionary:
	var state: GameState = session.ctx.state
	var fleet: Fleet = state.player_fleet()
	return {"calendar": state.calendar.to_dict(), "x": fleet.world_x, "y": fleet.world_y}


func _seconds(value: float) -> void:
	await get_tree().create_timer(value).timeout


## 真实按键：按下、松开经 Input 分发，和玩家按键同一路径。
func _key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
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
