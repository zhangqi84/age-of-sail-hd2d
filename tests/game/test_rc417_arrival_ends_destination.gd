# 验收：无（RC-417：任意点航行到达目标格后又自动重开“选择目的地”，时间停住、方向键只挪选格光标）
# 原版 CH368CC/368D3 到达后试入港，拒绝或没有港口时清自动航行并重开任意点选点。用户 2026-11-27 定“改成到达即结束”
# （DEC-MODERNIZE 交互改进）：到达后下锚停在目标格，回到普通海上输入。点海面与菜单“任意点”两个入口都核：
# 到达后底边选格提示收起、下一拍时间照走、按方向键船就开。
# 发布配置、真实内容、真实 main 与航海流程（SeaPhaseFlow），点击与按键经真实输入路径。
extends UiWalkTest

const READY_SECONDS: float = 20.0
const ARRIVE_SECONDS: float = 30.0

var _sea_result: FlowResult


func after_each() -> void:
	if is_instance_valid(main):
		await main.prepare_shutdown()
	await super()


## 菜单“任意点”入口（交互层排 destination 命令，与菜单“任意点”同一条 AutoPilotFlow.destination）：先打开选点，再点格；同一条到达逻辑，也到达即结束。
func test_menu_destination_arrival_returns_to_sea_input() -> void:
	# 航海速度用新开局默认 5。
	var goal: Vector2i = await _start(5)
	if goal.x < 0:
		return
	var view: Hd2dSeaView = _view()
	# 任意点航行命令经交互层排队，下一拍逐步输入时交给航海流程（VoyageFlow 的 destination，与航海菜单“任意点”同一个
	# AutoPilotFlow.destination；齿轮“返回标题”也走这条排队）。
	main.interaction.queue_step_action(&"destination")
	assert_true(await _until(func() -> bool: return view._pick != null, 4.0), "菜单入口打开选点")
	assert_eq(main.presentation.hud.sea_pick, &"voyage.destination", "选点时底边有提示")
	await RealInput.click(get_tree(), get_viewport(), view.cell_screen_position(goal))
	await _arrive_and_check(goal)


## 直接点海面（NAV-18）：开到点中的格就结束。
func test_click_sea_arrival_returns_to_sea_input() -> void:
	var goal: Vector2i = await _start()
	if goal.x < 0:
		return
	await RealInput.click(get_tree(), get_viewport(), _view().cell_screen_position(goal))
	await _arrive_and_check(goal)


func _arrive_and_check(goal: Vector2i) -> void:
	var view: Hd2dSeaView = _view()
	assert_true(
		await _until(func() -> bool: return NpcRules.position(_fleet()) == goal, ARRIVE_SECONDS),
		"开到目标格 %s（现在 %s）" % [goal, NpcRules.position(_fleet())]
	)
	assert_true(
		await _until(func() -> bool: return main.interaction.is_waiting_step_input(), 4.0),
		"到达后回到海上逐步输入"
	)
	assert_null(view._pick, "到达后不再重开选点")
	assert_eq(main.presentation.hud.sea_pick, &"", "底边选格提示收起")
	# 到达后下一拍的自动步才判到达、清自动航行（CH368CC），等它一拍。
	assert_true(
		await _until(func() -> bool: return not session.ctx.state.voyage.auto_navigation, 4.0),
		"自动航行已清"
	)
	for frame: int in 10:
		await get_tree().process_frame
	assert_null(view._pick, "清自动航行后也不重开选点")
	assert_eq(main.presentation.hud.sea_pick, &"", "底边选格提示没亮")
	assert_eq(NpcRules.position(_fleet()), goal, "下锚停在目标格")
	var clock: Dictionary = session.ctx.state.calendar.to_dict()
	assert_true(
		await _until(func() -> bool: return session.ctx.state.calendar.to_dict() != clock, 4.0),
		"下一拍时间照走"
	)
	assert_eq(NpcRules.position(_fleet()), goal, "时间走着船不漂")
	_key_hold(KEY_LEFT, true)
	var moved: bool = await _until(func() -> bool: return NpcRules.position(_fleet()) != goal, 4.0)
	_key_hold(KEY_LEFT, false)
	assert_true(moved, "按方向键船就开")
	assert_null(view._pick, "方向键不被选点吃掉")


## 船放在一片开阔水面上（航海速度 delay），返回同段东边 4 格的目标；准备不了返回 (−1, −1)。
func _start(delay: int = 0) -> Vector2i:
	var none: Vector2i = Vector2i(-1, -1)
	var map: WorldMapDef = data.world_map() if data != null else null
	if not ready_to_walk() or map == null:
		return none
	var row: int = _open_row(map, 726)
	assert_true(row >= 0, "找到一段开阔水面")
	if row < 0:
		return none
	var cell: Vector2i = Vector2i(722, row)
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
	state.world.current_port_id = -1
	var world: WorldService = session.ctx.services.world as WorldService
	world.sea_origin = SeaViewRules.initialize(cell)
	state.settings.sea_delay = delay
	# 先下锚停住：漂航时补间一拍接一拍，等输入只在帧内一闪，菜单命令交不进去（点海面会排队补交，不受影响）。
	state.voyage.anchored = true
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
	if not ready:
		return none
	for frame: int in 10:
		await get_tree().process_frame
	return cell + Vector2i(4, 0)


## 以 x0 为中心左右 8 格都可通行（2×2 船体）的一行，避开港口；找不到为 −1。
func _open_row(map: WorldMapDef, x0: int) -> int:
	for y: int in range(40, map.height - 40):
		var open: bool = true
		for dx: int in range(-8, 9):
			for dy: int in range(-2, 3):
				if not MoveRules.passable(map, Vector2i(x0 + dx, y + dy)):
					open = false
					break
			if not open:
				break
		if open:
			return y
	return -1


func _fleet() -> Fleet:
	return session.ctx.state.player_fleet()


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


## 真实按键：经 Input 分发，和玩家按键同一路径。
func _key_hold(code: Key, down: bool) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()
