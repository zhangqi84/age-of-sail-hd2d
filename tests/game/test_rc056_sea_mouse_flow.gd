# 验收：无（RC-056，线 6 11-12 列为“只差自动化覆盖”：海上点水面、点名牌船不动，侧栏时灵时不灵）
# 修复：#690 点到选框外的海面按点击方向开到选框边上；#728 海上不在等输入时的点击先记下、下次等输入时补交；
# #1272 点到开不进去的格子时“找不到航路”的提示框不再被推到屏幕外（RC-287）。
# 这里用 HD 皮肤、真实内容、真实 main 与航海阶段流程（SeaPhaseFlow），从开局母港出港后用鼠标事件操作：
# 点选框外的开阔海面、船在走时再点一处、点侧栏“情报”、点陆地看提示再确认，核对船动、时间走、菜单开、流程不停。
extends UiWalkTest

## 等航海视图进入逐步输入的上限（秒）。
const READY_SECONDS: float = 20.0
## 等船动、时间走的上限（秒）。
const MOVE_SECONDS: float = 8.0

var _sea_result: FlowResult


## 测试自己起的流程（不经 GameMain 的流程循环）收尾时要展开：先标 flow_running，after_each 走生产关机的
## prepare_shutdown 放弃上下文、释放输入，让挂起的协程走完。否则协程停在已释放视图的信号上，连带整个会话
## 泄漏到进程退出，退出析构时偶发 abort（recursive_mutex lock failed，11-12 五次全量的 gut1 分片）。
func after_each() -> void:
	if is_instance_valid(main):
		await main.prepare_shutdown()
	await super()


func test_click_outside_pick_box_sails_toward_it() -> void:
	if not await _at_sea():
		return
	var view: Hd2dSeaView = _view()
	var aim: Vector2i = _outside_cell(view)
	assert_true(aim.x >= 0, "镜头里有选框外、方向上开得到的海面（夹具前提）")
	if aim.x < 0:
		return
	var start: Vector2i = _ship()
	var tick: int = _tick()
	await _click(view.cell_screen_position(aim))
	assert_true(await _until(func() -> bool: return _ship() != start), "点选框外的海面后船动了")
	assert_ne(_tick(), tick, "时间照走")
	var fleet: Fleet = session.ctx.state.player_fleet()
	var box: Rect2i = Rect2i(view.origin, Vector2i(Hd2dSeaView.PICK_SPAN, Hd2dSeaView.PICK_SPAN))
	assert_true(
		(
			box.has_point(Vector2i(fleet.target_x, fleet.target_y))
			or session.ctx.state.voyage.auto_navigation
		),
		"目标落在选框里（收到选框边上）"
	)


func test_click_while_ship_moving_is_kept_for_next_step() -> void:
	if not await _at_sea():
		return
	var view: Hd2dSeaView = _view()
	var cells: Array[Vector2i] = _inside_cells(view)
	assert_eq(cells.size(), 2, "选框里有两处开得到的海面（夹具前提）")
	if cells.size() < 2:
		return
	var first: Vector2 = view.cell_screen_position(cells[0])
	var second: Vector2 = view.cell_screen_position(cells[1])
	await _click(first, false)
	# 交出第一下以后航海流程在走这一步，视图不在等输入；这时点的第二下要先记下、下一次等输入时补交。
	assert_false(view.controls.waiting, "第一下交出后不在等输入（夹具前提）")
	await _click(second, false)
	var fleet: Fleet = session.ctx.state.player_fleet()
	var near_second: Callable = func() -> bool:
		var target: Vector2i = Vector2i(fleet.target_x, fleet.target_y)
		return target.distance_squared_to(cells[1]) < target.distance_squared_to(cells[0])
	assert_true(await _until(near_second), "船在走时点的第二下补交了，目标换到第二处")


func test_sidebar_and_land_prompt_keep_flow_going() -> void:
	if not await _at_sea():
		return
	var view: Hd2dSeaView = _view()
	var hud: GameHud = main.presentation.hud
	# A2 海上 B 版：平时只有“菜单”钮，先点开指令列再点第一项。
	await _click(hud.sea_menu.button.get_global_rect().get_center())
	assert_true(hud.command_buttons[0].visible, "点菜单钮展开指令列")
	await _click(hud.command_buttons[0].get_global_rect().get_center())
	assert_true(await _until(func() -> bool: return main.ui.active), "点指令列第一项打开菜单")
	_press(KEY_ESCAPE)
	assert_true(await _sea_ready(), "收起菜单后回到海上逐步输入")
	assert_true(
		await _until(func() -> bool: return not hud.command_buttons[0].visible),
		"菜单关掉后指令列跟着收起，海面让出来"
	)
	var land: Vector2i = _land_cell(view)
	assert_true(land.x >= 0, "选框里有陆地格（夹具前提）")
	if land.x < 0:
		return
	await _click(view.cell_screen_position(land))
	var box: GameTextBox = main.text_box
	assert_true(await _until(func() -> bool: return box.active), "点陆地后弹出找不到航路的提示")
	var rect: Rect2 = box._panel.get_global_rect()
	var screen: Rect2 = get_viewport().get_visible_rect()
	assert_true(screen.encloses(rect), "提示框 %s 整块在画面 %s 内（RC-287）" % [rect, screen])
	# 同玩家操作：点提示框（第一下补完打字，再点翻页），直到它收起。
	for attempt: int in 6:
		if not box.active:
			break
		await _click(box._panel.get_global_rect().get_center())
		for frame: int in 10:
			await get_tree().process_frame
	assert_false(box.active, "点提示框能把它关掉")
	assert_true(await _sea_ready(), "确认提示后回到海上逐步输入")
	var tick: int = _tick()
	assert_true(await _until(func() -> bool: return _tick() != tick), "之后时间照走，流程没停")


## 开局母港出港，等到海上逐步输入。
func _at_sea() -> bool:
	if not ready_to_walk():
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
	state.settings.sea_delay = 1
	var port: int = state.world.current_port_id
	assert_true(port >= 0, "开局在母港（夹具前提）")
	# 船队留在开局位置（母港外的泊位），与真实出港相同；摆到港口坐标会落在港口格里，2×2 开不出去。
	session.from_port = port
	# 真实游戏出港前在港内：HUD 先按港内排版（第五键“随身物”排到右下角），再出海，RC-287 的触发条件。
	var hud: GameHud = main.presentation.hud
	hud.set_phase(GameFlow.Phase.PORT)
	for frame: int in 3:
		await get_tree().process_frame
	session.phase = GameFlow.Phase.SEA
	session.sea_input_ready = true
	main.switch_stage(GameFlow.Phase.SEA)
	_run_sea()
	var entered: bool = await _sea_ready()
	assert_true(entered, "出港后进入海上逐步输入")
	return entered


func _run_sea() -> void:
	main.shutdown.flow_running = true
	_sea_result = await SeaPhaseFlow.run(session)
	main.shutdown.flow_running = false


func _view() -> Hd2dSeaView:
	var stage: Node = main.stage
	if not is_instance_valid(stage):
		return null
	return stage.get_node_or_null("View") as Hd2dSeaView


func _sea_ready() -> bool:
	return await _until(
		func() -> bool:
			# DEC-AUTOPILOT-PACE：航行中输入门只开一瞬，按流程是否停在海上逐步输入（补间中也算）判断。
			var view: Hd2dSeaView = _view()
			return view != null and main.interaction.is_waiting_step_input(),
		READY_SECONDS
	)


func _until(condition: Callable, seconds: float = MOVE_SECONDS) -> bool:
	var elapsed: float = 0.0
	while elapsed < seconds:
		if condition.call():
			return true
		await get_tree().process_frame
		elapsed += get_process_delta_time()
	return condition.call()


func _ship() -> Vector2i:
	var fleet: Fleet = session.ctx.state.player_fleet()
	return Vector2i(fleet.world_x, fleet.world_y)


func _tick() -> int:
	return session.ctx.state.calendar.tick


func _reachable(_view: Hd2dSeaView, cell: Vector2i) -> bool:
	return MoveRules.passable(data.world_map(), cell) and _first_heading(cell) <= 7


## 与自动航行同一判定：在舰队副本上选这个目标，返回第一步航向（8 表示寻路失败）；不动真实状态。
func _first_heading(cell: Vector2i) -> int:
	var state: GameState = session.ctx.state
	var copy: Fleet = Fleet.from_dict(state.player_fleet().to_dict())
	var control: VoyageControl = VoyageControl.new()
	AutoPilotRules.select_target(copy, control, cell, true)
	var graph: NpcGraph = AutoPilotRules.player_graph(data.npc_graph(), state.world.charted_nodes)
	return AutoPilotRules.next_heading(copy, control, graph, data.world_map())


## 镜头里、点得到的格（屏幕点在画面内且拾取回同一格）。
func _on_screen(view: Hd2dSeaView, cell: Vector2i) -> bool:
	var point: Vector2 = view.cell_screen_position(cell)
	return get_viewport().get_visible_rect().has_point(point) and view.pick_cell(point) == cell


## 选框外、镜头里的海面：按点击方向收到选框边上那一格开得到。
func _outside_cell(view: Hd2dSeaView) -> Vector2i:
	var box: Rect2i = Rect2i(view.origin, Vector2i(Hd2dSeaView.PICK_SPAN, Hd2dSeaView.PICK_SPAN))
	for ring: int in range(1, 4):
		for y: int in range(box.position.y - ring, box.end.y + ring):
			for x: int in range(box.position.x - ring, box.end.x + ring):
				var cell: Vector2i = Vector2i(x, y)
				if box.has_point(cell) or not _on_screen(view, cell):
					continue
				var edge: Vector2i = Hd2dSeaClick.toward_box(view._position, cell, box)
				if edge != view._position and _reachable(view, edge):
					return cell
	return Vector2i(-1, -1)


## 选框里离船三格以上、开得到的两处海面，方向尽量相反。
func _inside_cells(view: Hd2dSeaView) -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	for y: int in Hd2dSeaView.PICK_SPAN:
		for x: int in Hd2dSeaView.PICK_SPAN:
			var cell: Vector2i = view.origin + Vector2i(x, y)
			var offset: Vector2i = (cell - view._position).abs()
			if maxi(offset.x, offset.y) >= 3 and _on_screen(view, cell) and _reachable(view, cell):
				found.append(cell)
	if found.size() < 2:
		return found
	var first: Vector2i = found[0]
	var second: Vector2i = found[1]
	for cell: Vector2i in found:
		if cell.distance_squared_to(first) > second.distance_squared_to(first):
			second = cell
	return [first, second] as Array[Vector2i]


## 选框里、镜头里、自动航行寻路会失败的一格陆地（点了会弹“找不到航路”的提示）。
func _land_cell(view: Hd2dSeaView) -> Vector2i:
	var map: WorldMapDef = data.world_map()
	for y: int in Hd2dSeaView.PICK_SPAN:
		for x: int in Hd2dSeaView.PICK_SPAN:
			var cell: Vector2i = view.origin + Vector2i(x, y)
			if map.tile(cell) < 0x34 or cell == view._position or not _on_screen(view, cell):
				continue
			if _first_heading(cell) > 7:
				return cell
	return Vector2i(-1, -1)


## 鼠标左键按下、松开；settle 为真时再等几帧让航海流程接住。
func _click(point: Vector2, settle: bool = true) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		Input.parse_input_event(event)
	Input.flush_buffered_events()
	if settle:
		for frame: int in 3:
			await get_tree().process_frame


func _press(key: Key) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = pressed
		Input.parse_input_event(event)
	Input.flush_buffered_events()
