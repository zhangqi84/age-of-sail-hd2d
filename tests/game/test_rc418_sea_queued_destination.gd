# 验收：无（RC-418：海上漂航时按任意点航行键，键盘 5 或手柄 X，按下那一刻视图多半不在等输入，命令被丢掉）
# 原因：海上不在等输入时只补交名单里的命令（RC-056 #728：取消、停船、海图与侧栏键），任意点航行不在名单里。
# 漂航时补间一拍接一拍，等输入只在拍与拍之间一瞬，按键几乎都落在补间里。
# 修复：任意点航行也进补交名单，只记按下、不记松开。这里在漂航中真实按键与手柄键，核对选点打开；只松开不算。
# 发布配置、真实内容、真实 main 与航海流程（SeaPhaseFlow），按键经 Input.parse_input_event。
extends UiWalkTest

const READY_SECONDS: float = 20.0
## 按下后等选点打开的上限（秒）：漂航一拍约 step + 0.5 秒，补交在下一次等输入时交。
const OPEN_SECONDS: float = 3.0

var _sea_result: FlowResult


func after_each() -> void:
	if is_instance_valid(main):
		await main.prepare_shutdown()
	await super()


## 键盘 5：漂航中按一下，下一次等输入时补交，打开任意点选点。
func test_keyboard_destination_while_drifting_opens_pick() -> void:
	if not await _start_drifting():
		return
	await _wait_tweening()
	_key(KEY_5, true)
	_key(KEY_5, false)
	assert_true(
		await _until(func() -> bool: return _view()._pick != null, OPEN_SECONDS), "键盘 5 打开选点"
	)
	assert_eq(main.presentation.hud.sea_pick, &"voyage.destination", "底边选格提示亮")


## 手柄 X：同一条补交。
func test_controller_destination_while_drifting_opens_pick() -> void:
	if not await _start_drifting():
		return
	await _wait_tweening()
	_button(JOY_BUTTON_X, true)
	_button(JOY_BUTTON_X, false)
	assert_true(
		await _until(func() -> bool: return _view()._pick != null, OPEN_SECONDS), "手柄 X 打开选点"
	)


## 只来一个松开（例如按下时在别的界面上）：不补交，不开选点。
func test_release_alone_is_not_queued() -> void:
	if not await _start_drifting():
		return
	await _wait_tweening()
	_key(KEY_5, false)
	assert_false(
		await _until(func() -> bool: return _view()._pick != null, OPEN_SECONDS), "只松开不开选点"
	)


## 漂航：不下锚、有航向，航海速度用新开局默认 5；船在开阔水面上。
func _start_drifting() -> bool:
	var map: WorldMapDef = data.world_map() if data != null else null
	if not ready_to_walk() or map == null:
		return false
	var row: int = _open_row(map, 760)
	assert_true(row >= 0, "找到一段开阔水面")
	if row < 0:
		return false
	var cell: Vector2i = Vector2i(760, row)
	var state: GameState = session.ctx.state
	var fleet: FleetService = session.ctx.services.fleet
	var type_id: int = data.table(&"ship_types")[0]["id"]
	var uid: int = fleet.acquire_ship_at(type_id, 0)
	var inventory: ShipInventory = ShipRules.inventory(state, uid)
	inventory.captain_id = state.player.hero_id
	fleet.descriptor(uid).crew = state.ship(uid).crew_capacity
	inventory.water = 60
	inventory.food = 60
	var player: Fleet = state.player_fleet()
	player.world_x = cell.x
	player.world_y = cell.y
	player.heading = 2
	state.voyage.anchored = false
	state.world.current_port_id = -1
	var world: WorldService = session.ctx.services.world as WorldService
	world.sea_origin = SeaViewRules.initialize(cell)
	state.settings.sea_delay = 5
	session.from_port = -1
	session.phase = GameFlow.Phase.SEA
	session.sea_input_ready = true
	main.switch_stage(GameFlow.Phase.SEA)
	_run_sea()
	var ready: bool = await _until(
		func() -> bool: return _view() != null and main.interaction.is_waiting_step_input(),
		READY_SECONDS
	)
	assert_true(ready, "进入海上逐步输入")
	return ready


## 等到视图正在补间（不在等输入）：按键落在这时才是 RC-418 的情形。
func _wait_tweening() -> void:
	var tweening: bool = await _until(func() -> bool: return not _view().controls.waiting, 4.0)
	assert_true(tweening, "漂航中有不在等输入的时刻")


## 以 x0 为中心、东边 12 格内都可通行（2×2 船体）的一行，漂航几拍不碰岸；找不到为 −1。
func _open_row(map: WorldMapDef, x0: int) -> int:
	for y: int in range(40, map.height - 40):
		var open: bool = true
		for dx: int in range(-2, 13):
			for dy: int in range(-2, 3):
				if not MoveRules.passable(map, Vector2i(x0 + dx, y + dy)):
					open = false
					break
			if not open:
				break
		if open:
			return y
	return -1


func _view() -> Hd2dSeaView:
	return main.stage.get_node_or_null("View") as Hd2dSeaView


func _run_sea() -> void:
	main.shutdown.flow_running = true
	_sea_result = await SeaPhaseFlow.run(session)
	main.shutdown.flow_running = false


func _until(done: Callable, limit: float) -> bool:
	var elapsed: float = 0.0
	while elapsed < limit:
		var now: bool = done.call()
		if now:
			return true
		await get_tree().process_frame
		elapsed += get_process_delta_time()
	var last: bool = done.call()
	return last


func _key(code: Key, down: bool) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _button(button: JoyButton, down: bool) -> void:
	var event: InputEventJoypadButton = InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()
