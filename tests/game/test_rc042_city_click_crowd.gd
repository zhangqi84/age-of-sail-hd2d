# 验收：无（RC-042，线 6 11-11 列为“只差自动化覆盖”：城市点门时门前有人，主角原地来回走不到）
# 修复：#666 点选寻路把人物占格当障碍，绕开后进门；门前非门格站着人堵路时停在占格外，不撞人侧滑进别家的门。
# 这里用 HD 皮肤、真实内容、真实 main 与城市逐步流程（CityService.run_walk），在开局港放一个不走动的挡路人物，
# 用鼠标事件点门，核对主角绕开后进了所点的门；门口站着人时停在跟前、不进任何门、流程回到等输入。
extends UiWalkTest

## 等城市视图进入逐步输入的上限（秒）。
const READY_SECONDS: float = 20.0
## 等主角走到门口的上限（秒，城市每格约 0.3 秒）。
const WALK_SECONDS: float = 20.0
## 挡路人物用不走动的槽位（CityActorRules.update 只让 0..3 号走动）。
const STANDING_SLOT: int = 15
## 起点在门正下方的格数。
const START_ROWS: int = 6

var _exit: CityExit
var _done: bool = false


## 测试自己起的流程（不经 GameMain 的流程循环）收尾时要展开：先标 flow_running，after_each 走生产关机的
## prepare_shutdown 放弃上下文、释放输入，让挂起的协程走完。否则协程停在已释放视图的信号上，连带整个会话
## 泄漏到进程退出，退出析构时偶发 abort（recursive_mutex lock failed，11-12 五次全量的 gut1 分片）。
func after_each() -> void:
	if is_instance_valid(main):
		await main.prepare_shutdown()
	await super()


## 门前那条直路上站着人：绕开他，进所点的门。
func test_click_door_detours_around_person_and_enters() -> void:
	if not ready_to_walk():
		return
	var setup: Dictionary = _find_setup(3, true)
	assert_false(setup.is_empty(), "开局港有门：正下方直路通、挡路后仍绕得过去（夹具前提）")
	if setup.is_empty():
		return
	var door: Vector2i = setup["door"]
	var building: int = setup["building"]
	var start: Vector2i = setup["start"]
	var blocker: Vector2i = setup["blocker"]
	if not await _start(start, blocker):
		return
	var view: Hd2dCityView = _view()
	var point: Vector2 = _door_point(view, door)
	assert_true(point.x >= 0.0, "屏幕上有点了会去这扇门的位置（夹具前提）")
	if point.x < 0.0:
		return
	await _click(point)
	# 点下去时规划的路线就要绕开人物占格（原来直线规划，走到人物跟前撞人侧滑）。
	var route: Array[Vector2i] = view.controls.path.duplicate()
	assert_false(route.is_empty(), "点门后有路线")
	var crossed: Array[Vector2i] = []
	for cell: Vector2i in route:
		if cell == blocker:
			crossed.append(cell)
	assert_eq(crossed, [] as Array[Vector2i], "路线不进人物 %s 的 1×1 占格" % blocker)
	assert_true(await _until(func() -> bool: return _done, WALK_SECONDS), "绕开人物走到门口进门")
	if not _done:
		gut.p("主角停在 %s，门 %s" % [_walk().position(), door])
		return
	assert_eq(_exit.kind, CityExit.Kind.BUILDING, "城市流程以进门结束")
	assert_eq(_exit.building_id, building, "进的是所点的门")
	assert_false(main.text_box.active, "没有撞人弹出台词")


## 门前一格（非门格）站着人堵死唯一通道：不撞人侧滑进别家的门，停下回到等输入（门格本身走 door_walkthrough 放行）。
func test_click_crowded_door_stops_short() -> void:
	if not ready_to_walk():
		return
	var setup: Dictionary = _find_setup(1, false)
	assert_false(setup.is_empty(), "开局港有门：正下方直路通（夹具前提）")
	if setup.is_empty():
		return
	var door: Vector2i = setup["door"]
	var blocker: Vector2i = setup["blocker"]
	var start: Vector2i = setup["start"]
	if not await _start(start, blocker):
		return
	var view: Hd2dCityView = _view()
	var point: Vector2 = _door_point(view, door)
	assert_true(point.x >= 0.0, "屏幕上有点了会去这扇门的位置（夹具前提）")
	if point.x < 0.0:
		return
	await _click(point)
	# 走不进人物占格：或当场拒绝不动，或走到跟前停下；都不能撞人侧滑、来回。
	assert_true(await _settled(view), "停下回到等输入，没有原地来回")
	assert_false(_done, "没有进任何门")
	var here: Vector2i = _walk().position()
	assert_ne(here, blocker, "停在人物占格外（%s，人物 %s）" % [here, blocker])
	assert_eq(here.x, start.x, "没有被侧滑推离门前直路")
	assert_false(main.text_box.active, "没有撞人弹出台词")


## 在开局港找一扇门：门正下方 START_ROWS 格是直路（地形可走、没有别的门）；
## 挡路人物站在门下 rows 格。detour 为真时还要求挡路后仍有不踩人物占格、不穿别家门的路。
func _find_setup(rows: int, detour: bool) -> Dictionary:
	var port: int = session.ctx.state.world.current_port_id
	var map: CityMapDef = data.city_map(port)
	if map == null:
		return {}
	for entry: Dictionary in map.doors:
		var building: int = entry["building_id"]
		var x: int = entry["x"]
		var y: int = entry["y"]
		var door: Vector2i = Vector2i(x, y)
		if building == 3 or x > 90 or y + START_ROWS > 90:
			continue
		var straight: bool = true
		for row: int in range(1, START_ROWS + 1):
			var cell: Vector2i = door + Vector2i(0, row)
			if CityMapRules.is_blocked(map, cell) or CityMapRules.door_at(map, cell) >= 0:
				straight = false
		if not straight:
			continue
		var blocker: Vector2i = door + Vector2i(0, rows)
		var start: Vector2i = door + Vector2i(0, START_ROWS)
		if detour and not _reachable(map, start, door, blocker):
			continue
		return {"building": building, "door": door, "start": start, "blocker": blocker}
	return {}


## 不踩 blocker 四周 3×3、不穿别家门，从 start 走得到 door。
func _reachable(map: CityMapDef, start: Vector2i, door: Vector2i, blocker: Vector2i) -> bool:
	var seen: Dictionary[Vector2i, bool] = {start: true}
	var queue: Array[Vector2i] = [start]
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_front()
		if cell == door:
			return true
		for direction: Vector2i in CityWalkRules.DIRECTIONS:
			var next: Vector2i = cell + direction
			if seen.has(next) or next.x < 0 or next.y < 0 or next.x >= 94 or next.y >= 94:
				continue
			seen[next] = true
			var gap: Vector2i = (next - blocker).abs()
			if CityMapRules.is_blocked(map, next) or (gap.x <= 1 and gap.y <= 1):
				continue
			if next != door and CityMapRules.door_at(map, next) >= 0:
				continue
			queue.append(next)
	return false


## 白天进城站在 start，城里只有 blocker 处一个不走动的人物；跑真实城市流程，等到逐步输入。
func _start(start: Vector2i, blocker: Vector2i) -> bool:
	var state: GameState = session.ctx.state
	state.calendar.tick = 30
	var port: int = state.world.current_port_id
	var map: CityMapDef = data.city_map(port)
	var walk: CityWalkState = CityWalkRules.enter(map, port)
	walk.daylight = true
	walk.camera = Vector2i(clampi(start.x - 12, 0, 72), clampi(start.y - 13, 0, 72))
	walk.relative = start - walk.camera
	var actor: CityActor = CityActor.new()
	actor.slot = STANDING_SLOT
	actor.type = 1
	actor.position = blocker
	walk.actors = [actor] as Array[CityActor]
	# 已在这个港的行走状态：run_walk 不再重新进城（不跑进港剧情、不重放初始人物）。
	session.ctx.services.city._walk = walk
	session.phase = GameFlow.Phase.PORT
	main.switch_stage(GameFlow.Phase.PORT)
	_run_city(port)
	var ready: bool = await _until(
		func() -> bool:
			var view: Hd2dCityView = _view()
			return (
				view != null
				and view.controls != null
				and view.controls.waiting
				and not view.is_building()
			),
		READY_SECONDS
	)
	assert_true(ready, "进入城市逐步输入")
	if ready:
		for frame: int in 5:
			await get_tree().process_frame
	return ready


func _run_city(port: int) -> void:
	_done = false
	main.shutdown.flow_running = true
	_exit = await session.ctx.services.city.run_walk(session.ctx, port)
	main.shutdown.flow_running = false
	_done = true


## 点了会去这扇门的屏幕点：优先点门洞内框中心（与反馈 #5 统一收窄门框一致），再试门格本身。
func _door_point(view: Hd2dCityView, door: Vector2i) -> Vector2:
	var screen: Rect2 = get_viewport().get_visible_rect()
	var camera: Camera3D = view.stage.camera()
	var front: Vector3 = view.door_front(door)
	for lift: Vector3 in [Vector3(0, 1.2, 0), Vector3(0, 0.8, 0), Vector3(0, 1.8, 0)]:
		var face_point: Vector2 = camera.unproject_position(front + lift)
		if screen.has_point(face_point) and Hd2dCityClick.goal(view, face_point) == door:
			return face_point
	var cell_point: Vector2 = view.cell_screen_position(door)
	if screen.has_point(cell_point) and Hd2dCityClick.goal(view, cell_point) == door:
		return cell_point
	return Vector2(-1, -1)


func _view() -> Hd2dCityView:
	return main.interaction.city_view as Hd2dCityView


func _walk() -> CityWalkState:
	return session.ctx.services.city.get_walk_state()


## 在 WALK_SECONDS 内等到：视图在等输入、主角站位连续 1 秒不变。
func _settled(view: Hd2dCityView) -> bool:
	var elapsed: float = 0.0
	var still: float = 0.0
	var last: Vector2i = _walk().position()
	while elapsed < WALK_SECONDS:
		await get_tree().process_frame
		var delta: float = get_process_delta_time()
		elapsed += delta
		var here: Vector2i = _walk().position()
		if here == last and view.controls.waiting and not _done:
			still += delta
			if still >= 1.0:
				return true
		else:
			still = 0.0
		last = here
	return false


func _until(condition: Callable, seconds: float) -> bool:
	var elapsed: float = 0.0
	while elapsed < seconds:
		if condition.call():
			return true
		await get_tree().process_frame
		elapsed += get_process_delta_time()
	return condition.call()


## 鼠标左键按下、松开，再等几帧让城市流程接住。
func _click(point: Vector2) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		Input.parse_input_event(event)
	Input.flush_buffered_events()
	for frame: int in 3:
		await get_tree().process_frame
