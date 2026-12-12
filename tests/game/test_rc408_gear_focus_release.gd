# 验收：无（RC-408：鼠标点齿轮开设置、关掉后，焦点被还回齿轮，Tab 与第一下方向键被焦点导航吃掉）
# 修复：齿轮由鼠标、触屏点开时，关设置后不把焦点还给齿轮；键盘、手柄把焦点移到齿轮再确认打开的，仍还回齿轮。
# HD 皮肤、发布配置、真实内容、真实 main；海上走真实航海流程（SeaPhaseFlow），城市走真实城市流程（run_walk）；
# 点击与按键都经真实输入路径（RealInput、Input.parse_input_event）。
extends UiWalkTest

## 巴伦西亚港名文本键（按名找港口编号，不写死编号）。
const PORT_TEXT: String = "dos-zh:MAIN.EXE:byte:0004332C"
## 等逐步输入的上限（秒）。
const READY_SECONDS: float = 20.0

var _sea_result: FlowResult
var _city_done: bool = false


func after_each() -> void:
	if is_instance_valid(main):
		await main.prepare_shutdown()
	await super()


## 海上：鼠标点齿轮开设置、Esc 关掉，焦点不留在齿轮上，Tab 照常打开航海菜单。
func test_sea_mouse_gear_close_keeps_tab_for_sea_menu() -> void:
	if not await _start_sea():
		return
	await _mouse_gear_round("海上")
	_key(KEY_TAB)
	assert_true(await _until(func() -> bool: return main.ui.active, 4.0), "关设置后 Tab 打开航海菜单")


## 城市：鼠标点齿轮开设置、Esc 关掉，第一下方向键就交给行走（不被焦点导航吃掉）。
func test_city_mouse_gear_close_keeps_first_arrow_for_walk() -> void:
	if not await _start_city():
		return
	await _mouse_gear_round("城市")
	var controls: TravelInput = (main.interaction.city_view as Hd2dCityView).controls
	watch_signals(controls)
	_key_hold(KEY_UP, true)
	await _seconds(0.4)
	_key_hold(KEY_UP, false)
	await _seconds(0.2)
	assert_signal_emitted(controls, "answered", "关设置后第一下方向键交给城市行走")


## 键盘把焦点移到齿轮、按确认开设置，关掉后焦点仍回齿轮（手柄、键盘可直接继续，保持现状）。
func test_keyboard_gear_open_returns_focus_to_gear() -> void:
	if not await _start_sea():
		return
	var coordinator: GameUiCoordinator = main.presentation
	var gear: Button = coordinator.preference_button
	assert_ne(gear.focus_mode, Control.FOCUS_NONE, "海上齿轮可获焦点")
	gear.grab_focus()
	await get_tree().process_frame
	_key(KEY_ENTER)
	assert_true(await _until(func() -> bool: return coordinator.preferences_panel.visible), "回车开设置")
	_key(KEY_ESCAPE)
	assert_true(
		await _until(func() -> bool: return not coordinator.preferences_panel.visible), "Esc 关设置"
	)
	await get_tree().process_frame
	assert_eq(get_viewport().gui_get_focus_owner(), gear, "键盘打开的，关掉后焦点回齿轮")


func _mouse_gear_round(label: String) -> void:
	var coordinator: GameUiCoordinator = main.presentation
	await RealInput.press(self, coordinator.preference_button)
	assert_true(
		await _until(func() -> bool: return coordinator.preferences_panel.visible),
		"%s：点齿轮开设置" % label
	)
	_key(KEY_ESCAPE)
	assert_true(
		await _until(func() -> bool: return not coordinator.preferences_panel.visible),
		"%s：Esc 关设置" % label
	)
	await _seconds(0.3)
	assert_ne(
		get_viewport().gui_get_focus_owner(),
		coordinator.preference_button,
		"%s：鼠标点开的，关掉后焦点不留在齿轮上" % label
	)


func _start_sea() -> bool:
	if not ready_to_walk():
		return false
	var port: int = _port_by_name(PORT_TEXT)
	assert_true(port >= 0, "找到巴伦西亚")
	if port < 0:
		return false
	var state: GameState = session.ctx.state
	var fleet: FleetService = session.ctx.services.fleet
	var type_id: int = data.table(&"ship_types")[0]["id"]
	var uid: int = fleet.acquire_ship_at(type_id, 0)
	var inventory: ShipInventory = ShipRules.inventory(state, uid)
	inventory.captain_id = state.player.hero_id
	fleet.descriptor(uid).crew = state.ship(uid).crew_capacity
	inventory.water = 20
	inventory.food = 20
	var definition: PortDef = data.port(port)
	var player: Fleet = state.player_fleet()
	player.world_x = definition.world_x
	player.world_y = definition.world_y
	state.world.current_port_id = port
	session.from_port = port
	session.phase = GameFlow.Phase.SEA
	session.sea_input_ready = true
	main.switch_stage(GameFlow.Phase.SEA)
	_run_sea()
	var ready: bool = await _until(
		func() -> bool:
			return (
				main.stage.get_node_or_null("View") is Hd2dSeaView
				and main.interaction.is_waiting_step_input()
			),
		READY_SECONDS
	)
	assert_true(ready, "进入海上逐步输入")
	return ready


func _run_sea() -> void:
	main.shutdown.flow_running = true
	_sea_result = await SeaPhaseFlow.run(session)
	main.shutdown.flow_running = false


func _start_city() -> bool:
	if not ready_to_walk():
		return false
	var state: GameState = session.ctx.state
	state.calendar.tick = 30
	var port: int = state.world.current_port_id
	var walk: CityWalkState = CityWalkRules.enter(data.city_map(port), port)
	walk.daylight = true
	walk.actors = [] as Array[CityActor]
	session.ctx.services.city._walk = walk
	session.phase = GameFlow.Phase.PORT
	main.switch_stage(GameFlow.Phase.PORT)
	_run_city(port)
	var ready: bool = await _until(
		func() -> bool:
			var view: Hd2dCityView = main.interaction.city_view as Hd2dCityView
			return (
				view != null
				and view.controls != null
				and view.controls.waiting
				and not view.is_building()
			),
		READY_SECONDS
	)
	assert_true(ready, "进入城市逐步输入")
	return ready


func _run_city(port: int) -> void:
	_city_done = false
	main.shutdown.flow_running = true
	await session.ctx.services.city.run_walk(session.ctx, port)
	main.shutdown.flow_running = false
	_city_done = true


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


func _seconds(value: float) -> void:
	await get_tree().create_timer(value).timeout


## 真实按键：按下、松开经 Input 分发，和玩家按键同一路径。
func _key(code: Key) -> void:
	_key_hold(code, true)
	_key_hold(code, false)


func _key_hold(code: Key, down: bool) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _port_by_name(text_id: String) -> int:
	var state: GameState = session.ctx.state
	for identifier: int in state.ports.size():
		var location: PortLocation = NationDomain.location(state, identifier)
		if location != null and location.name_text_id == text_id:
			return identifier
	return -1
