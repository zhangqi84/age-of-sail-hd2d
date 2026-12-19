# 验收：无（RC-416：海上鼠标点海面跨不过 720 格分段的接缝，x=720、1440 与东西缝 0↔2159 都卡）
# 原版把世界按 x÷720 分三段，任意点航行的 23×23 选框与 72 格寻路窗口都夹在当前段内（SeaViewRules、NpcRules）；
# 点到缝另一侧的海面时先收到缝边，再点就落在船位上打红叉，纯鼠标过不去（键盘与“出航”沿原航向能过）。
# 修复只动视图与输入：点到别的段时朝点击方向逐步航行（与键盘按住同一条 MoveRules 路径），
# 进了新段、目标落进新选框后照常走任意点航行；走不动时清掉并打红叉，跨段后几格内仍进不了选框就停。
# 发布配置、真实内容、真实 main 与航海流程（SeaPhaseFlow），点击经真实输入路径（RealInput）。
extends UiWalkTest

## 等逐步输入、等船跨过接缝的上限（秒）。
const READY_SECONDS: float = 20.0
const CROSS_SECONDS: float = 40.0

## 键盘那一拍的结果，给远目标那条对比（静态：两条用例各起一个 main）。
static var _keyboard_tick: Dictionary = {}

var _sea_result: FlowResult


func after_each() -> void:
	if is_instance_valid(main):
		await main.prepare_shutdown()
	await super()


## 孟加拉湾一带的 x=720 段缝：船贴在缝东侧，点西侧海面，船开过缝、最后进入任意点航行，不打红叉。
func test_click_west_across_720_seam() -> void:
	await _cross(720, -1)


## x=1440 段缝：船贴在缝西侧，点东侧海面。
func test_click_east_across_1440_seam() -> void:
	await _cross(1440, 1)


## 东西缝 0↔2159：船贴在 x=0 一侧，点西边（画面上 x 为负、绕回 2159 一带）。
func test_click_west_across_world_wrap() -> void:
	await _cross(0, -1)


## 船停在缝上，点缝另一侧：第一下就朝那边走，不打红叉。
func _cross(seam: int, side: int) -> void:
	var map: WorldMapDef = data.world_map() if data != null else null
	if not ready_to_walk() or map == null:
		return
	var row: int = _open_row(map, seam)
	assert_true(row >= 0, "缝 %d 两侧找到一段开阔水面" % seam)
	if row < 0:
		return
	# 2×2 船体：段内最右能停在段起点 + 718，往西的从缝东侧第一格出发。
	var start: int = posmod(seam if side < 0 else seam - 2, map.width)
	if not await _start_sea_at(Vector2i(start, row)):
		return
	var view: Hd2dSeaView = _view()
	# 镜头跟着夹在段内的选框走，缝常在画面边上：取缝另一侧画面里看得见的最远一格（最多 5 格）。
	var aimed: Vector2i = Vector2i(-1, -1)
	var point: Vector2 = Vector2.ZERO
	var screen: Rect2 = get_viewport().get_visible_rect().grow(-8.0)
	for reach: int in range(5, 1, -1):
		var cell: Vector2i = Vector2i(view._position.x + side * reach, row)
		if screen.has_point(view.cell_screen_position(cell)):
			aimed = cell
			point = view.cell_screen_position(cell)
			break
	assert_true(aimed.x != -1 or aimed.y != -1, "缝另一侧有格在画面里")
	if aimed.y < 0:
		return
	var refused: int = _refused(view)
	await RealInput.click(get_tree(), get_viewport(), point)
	var crossed: bool = await _until(
		func() -> bool: return _strip(_fleet().world_x, map) != _strip(start, map), CROSS_SECONDS
	)
	assert_true(crossed, "船跨过缝 %d（现在 x=%d）" % [seam, _fleet().world_x])
	assert_eq(_refused(view), refused, "跨缝途中不打红叉")
	var aimed_world: Vector2i = Vector2i(posmod(aimed.x, map.width), aimed.y)
	var steering: bool = await _until(
		func() -> bool:
			var fleet: Fleet = _fleet()
			return (
				NpcRules.position(fleet) == aimed_world
				or (
					session.ctx.state.voyage.auto_navigation
					and Vector2i(fleet.target_x, fleet.target_y) == aimed_world
				)
			),
		CROSS_SECONDS
	)
	assert_true(steering, "目标进了新选框后照常走任意点航行（或已到达）")


## 缝两侧各 6 格都可通行的一行（2×2 船体）；找不到为 −1。
func _open_row(map: WorldMapDef, seam: int) -> int:
	for y: int in range(40, map.height - 40):
		var open: bool = true
		for dx: int in range(-6, 7):
			var x: int = posmod(seam + dx, map.width)
			# 每段最右一列船停不住（MoveRules 跨段时直接跳过它；x=2159 的 2×2 船体出了地图），不查。
			if posmod(x, MoveRules.PART_WIDTH) == MoveRules.PART_WIDTH - 1:
				continue
			if not MoveRules.passable(map, Vector2i(x, y)):
				open = false
				break
		if open:
			return y
	return -1


func _strip(x: int, map: WorldMapDef) -> int:
	return IntOps.div_trunc(posmod(x, map.width), MoveRules.PART_WIDTH)


func _fleet() -> Fleet:
	return session.ctx.state.player_fleet()


func _view() -> Hd2dSeaView:
	return main.stage.get_node_or_null("View") as Hd2dSeaView


func _refused(view: Hd2dSeaView) -> int:
	var count: int = 0
	for node: Node in view.stage.find_children("ClickRefused*", "", true, false):
		count += 1
	return count


## idle 为 false 时一进海面就关掉无输入步（航海速度 0 时等输入也会按真实耗时自己走空拍，走几拍随负载变）。
func _start_sea_at(cell: Vector2i, idle: bool = true) -> bool:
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
	# 海上视窗原点按新船位重算（原版 SeaViewRules.initialize：夹在船所在的 720 格段内）。
	var world: WorldService = session.ctx.services.world as WorldService
	world.sea_origin = SeaViewRules.initialize(cell)
	state.settings.sea_delay = 0
	session.from_port = -1
	session.phase = GameFlow.Phase.SEA
	session.sea_input_ready = true
	main.switch_stage(GameFlow.Phase.SEA)
	if not idle and _view() != null:
		_view().idle_steps = false
	_run_sea()
	var ready: bool = await _until(
		func() -> bool: return _view() != null and main.interaction.is_waiting_step_input(),
		READY_SECONDS
	)
	assert_true(ready, "进入海上逐步输入")
	if ready:
		for frame: int in 10:
			await get_tree().process_frame
	return ready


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


## 键盘按住“西”走一拍：记下第一拍结算后的船位、格内分数与主随机数状态（GUT 按文件内顺序跑，先键盘后远目标）。
func test_equivalence_a_keyboard_step() -> void:
	_keyboard_tick = await _first_tick(func() -> void: _key_hold(KEY_LEFT, true))
	_key_hold(KEY_LEFT, false)
	assert_false(_keyboard_tick.is_empty(), "键盘走出了第一拍")


## 点缝西侧海面由远目标交出的第一步：与键盘那一拍完全相同（同一条 MoveRules 路径、随机取用一致）。
func test_equivalence_b_seam_step_matches_keyboard() -> void:
	var seam_tick: Dictionary = await _first_tick(
		func() -> void:
			var view: Hd2dSeaView = _view()
			var cell: Vector2i = view._position + Vector2i(-3, 0)
			await RealInput.click(get_tree(), get_viewport(), view.cell_screen_position(cell))
	)
	assert_false(seam_tick.is_empty(), "远目标走出了第一拍")
	if not seam_tick.is_empty():
		var moved: Vector4i = seam_tick["moved"]
		assert_ne(moved, Vector4i.ZERO, "这一拍船确实挪了（格或格内分数）")
	if _keyboard_tick.is_empty():
		pending("键盘那条没跑（单独跑本条时）")
		return
	assert_eq(seam_tick, _keyboard_tick, "与键盘走一拍完全相同")


## 同一个起点（720 段缝东侧）做 act，等日历走一拍，记下这一拍船挪了多少、主随机数取了哪些。
## 一进海面就关掉无输入步，两条用例都从新开局状态起步、中间不走空拍（原来进海面后才关，空拍数随真实耗时变，
## 日历、按日的风与补给、漂航船位都不同，速度跟着变，全量负载高时偶发红）；记起点前把船位与分数钉回起点，
## 起点的日历、风与洋流一并放进对比。
func _first_tick(act: Callable) -> Dictionary:
	var map: WorldMapDef = data.world_map() if data != null else null
	if not ready_to_walk() or map == null:
		return {}
	var row: int = _open_row(map, 720)
	if row < 0 or not await _start_sea_at(Vector2i(720, row), false):
		return {}
	for frame: int in 6:
		await get_tree().process_frame
	var state: GameState = session.ctx.state
	var fleet: Fleet = state.player_fleet()
	_pin_start(fleet, Vector2i(720, row))
	# 起点的日历与风、洋流也放进对比：两边起点不同时失败信息直接指出来，而不是只见位移不同。
	var voyage: VoyageControl = state.voyage
	var origin: Array[int] = [
		state.calendar.tick,
		voyage.wind_speed,
		voyage.wind_direction,
		voyage.current_speed,
		voyage.current_direction,
	]
	var start: Vector4i = Vector4i(fleet.world_x, fleet.world_y, fleet.fraction_x, fleet.fraction_y)
	var rng: GameRng = state.rng.main
	rng.set_trace(true)
	var mark: int = rng.trace().size()
	var before: int = state.calendar.tick
	await act.call()
	var ticked: bool = await _until(func() -> bool: return state.calendar.tick != before, 5.0)
	rng.set_trace(false)
	if not ticked:
		return {}
	var draws: Array[String] = []
	for entry: RngTraceEntry in rng.trace().slice(mark):
		draws.append("%s/%d" % [entry.tag, entry.bound])
	return {
		"moved": Vector4i(fleet.world_x, fleet.world_y, fleet.fraction_x, fleet.fraction_y) - start,
		"draws": draws,
		"origin": origin,
	}


## 船位与格内分数钉回起点（不走空拍时本就不动，钉一下防进海面时的补间改了分数）。
func _pin_start(fleet: Fleet, cell: Vector2i) -> void:
	fleet.world_x = cell.x
	fleet.world_y = cell.y
	fleet.fraction_x = 0
	fleet.fraction_y = 0


func _key_hold(code: Key, down: bool) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


## 边界①：朝目标的方向与左右两偏都不可通行时，清掉远目标、不交命令（不原地空转）。
func test_blocked_heading_clears_target() -> void:
	var map: WorldMapDef = data.world_map() if data != null else null
	if not ready_to_walk() or map == null:
		return
	var found: Array = _blocked_cell(map)
	assert_false(found.is_empty(), "找到一处朝某个正方向走不动的海面")
	if found.is_empty():
		return
	var cell: Vector2i = found[0]
	var heading: int = found[1]
	var view: Hd2dSeaView = _bare_view(cell)
	var seam: Hd2dSeaSeamClick = view.seam
	_arm(seam, view, cell + MoveRules.VECTORS[heading] * 30, map)
	assert_null(seam.next(view), "走不动不交命令")
	assert_false(seam.active(), "清掉远目标")


## 边界②：跨段后走了 AFTER_CROSS 格目标仍不在新选框里就停；连续 STALL_TICKS 拍不挪格也停。
func test_follow_stops_after_cross_limit_and_stall() -> void:
	var map: WorldMapDef = data.world_map() if data != null else null
	if not ready_to_walk() or map == null:
		return
	var row: int = _open_row(map, 720)
	if row < 0:
		return
	var view: Hd2dSeaView = _bare_view(Vector2i(714, row))
	var seam: Hd2dSeaSeamClick = view.seam
	# 起点在段 0、目标远在段 1 的选框之外：跨缝后每格交一步，第 AFTER_CROSS + 1 格停。
	_arm(seam, view, Vector2i(714 + 200, row), map)
	var issued: int = 0
	for x: int in range(715, 730):
		view._position = Vector2i(x, row)
		view.origin = Vector2i(0, row - 11)
		if seam.next(view) == null:
			break
		issued += 1
	assert_false(seam.active(), "跨段后几格内进不了选框就清掉")
	assert_lt(issued, 720 - 715 + Hd2dSeaSeamClick.AFTER_CROSS + 1, "不沿缝一直走")
	_arm(seam, view, Vector2i(714 + 200, row), map)
	var stalled: bool = false
	for tick: int in Hd2dSeaSeamClick.STALL_TICKS + 2:
		if seam.next(view) == null:
			stalled = true
			break
	assert_true(stalled, "连续不挪格就停")
	assert_false(seam.active())


func _bare_view(cell: Vector2i) -> Hd2dSeaView:
	var view: Hd2dSeaView = Hd2dSeaView.new()
	autofree(view)
	view.session = session
	view._position = cell
	view.origin = cell - Vector2i(11, 11)
	return view


func _arm(seam: Hd2dSeaSeamClick, view: Hd2dSeaView, goal: Vector2i, map: WorldMapDef) -> void:
	seam.clear()
	seam.target = Vector2i(posmod(goal.x, map.width), goal.y)
	seam._start_strip = Hd2dSeaSeamClick.strip(view._position.x, map)
	seam._last = view._position


## 一格可通行的海面，朝某个正方向（北东南西）与左右两偏都不可通行：[格, 方向]；找不到为空。
func _blocked_cell(map: WorldMapDef) -> Array:
	for y: int in range(40, map.height - 40, 3):
		for x: int in range(0, map.width, 3):
			var cell: Vector2i = Vector2i(x, y)
			if not MoveRules.passable(map, cell):
				continue
			for heading: int in [0, 2, 4, 6]:
				if not Hd2dSeaSeamClick.movable(map, cell, heading):
					return [cell, heading]
	return []


## #1904：开启自由转舵后，跨段首步仍由寻路直接接手，不把向西的远目标拆成掉头四步。
func test_equivalence_c_gradual_mode_preserves_seam_navigation() -> void:
	if not ready_to_walk():
		return
	var next: Dictionary = main.presentation.preferences.duplicate(true)
	next["sea_steering"] = true
	main.presentation._save_preferences(next)
	var seam_tick: Dictionary = await _first_tick(
		func() -> void:
			var view: Hd2dSeaView = _view()
			assert_true(view.controls.steering.enabled)
			session.ctx.state.player_fleet().heading = 2
			session.ctx.state.voyage.anchored = false
			view.refresh()
			view.controls.steering.aim = Vector2.UP
			var cell: Vector2i = view._position + Vector2i(-3, 0)
			await RealInput.click(get_tree(), get_viewport(), view.cell_screen_position(cell))
	)
	assert_false(seam_tick.is_empty())
	assert_eq(session.ctx.state.player_fleet().heading, 6)
	assert_eq(_view().controls.steering.aim, Vector2.ZERO)
	if not _keyboard_tick.is_empty():
		assert_eq(seam_tick, _keyboard_tick, "开启转舵不改变过缝位移与随机取用")
	next["sea_steering"] = false
	main.presentation._save_preferences(next)
	assert_false(_view().controls.steering.enabled)
