# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：主导 2026-10-27（用户要求只用鼠标能玩通）：HD-2D 城市左键点地面寻路、点房子或挂牌走到门口进门、
# 点人物走近交谈，去不了时在点处打红叉（Hd2dCityClick）。左键松开事件交给 TravelInput，走真实的
# target_selected → Hd2dCityView._target 链路。
extends GutTest

const HD2D_PORT: PackedScene = preload("res://game/scenes/hd2d/port.tscn")
## 合成地图里挡路的图块（左脚图块不小于 collision_meta[2]）。
const WALL: int = 9
const DOOR: Vector2i = Vector2i(12, 9)


func _fixture() -> Array:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	assert_true(session.reset_title())
	var walk: CityWalkState = CityWalkState.new()
	walk.map = CityMapDef.new()
	walk.map.width = 48
	walk.map.height = 48
	walk.map.tiles.resize(48 * 48)
	walk.map.tiles.fill(0)
	walk.map.collision_meta = [0, 4, 8, 12]
	# 门所在的房子：两脚行 6–9（站位格 5–8）挡路，门格（站位 12,9 → 两脚行 10）留空。
	_fill(walk.map, Rect2i(9, 6, 7, 4))
	# 一大片挡路的街区：中心离门远、离空地超过两格。
	_fill(walk.map, Rect2i(18, 17, 8, 8))
	walk.map.doors = [{"x": DOOR.x, "y": DOOR.y, "building_id": 3}]
	walk.port_id = 0
	walk.camera = Vector2i(4, 3)
	walk.relative = Vector2i(10, 10)
	session.ctx.services.city._walk = walk
	var stage: Node3D = HD2D_PORT.instantiate()
	add_child_autofree(stage)
	var view: Hd2dCityView = stage.get_node("View")
	view.configure(session, ArtResolver.new("user://missing-hd2d"), 1000.0)
	# 按步驱动：走到终点停下等输入时不交空闲帧（#783），用例逐步取指令；路径中途不发由
	# test_click_path_in_progress_sends_no_idle 单独锁住。
	view.idle_frames = false
	view.enter(0, walk)
	return [session, walk, view]


## 两脚行 rows 内的格都挡路（is_blocked 看站位格下一行的两脚图块）。
func _fill(map: CityMapDef, rows: Rect2i) -> void:
	for y: int in range(rows.position.y, rows.end.y):
		for x: int in range(rows.position.x, rows.end.x):
			map.tiles[y * map.width + x] = WALL


## 左键在 point 松开（TravelInput 只认松开）。
func _click(view: Hd2dCityView, point: Vector2) -> void:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.position = point
	event.global_position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = false
	view.controls._unhandled_input(event)


func _wait_input(view: Hd2dCityView, probe: Array[CityCommand]) -> void:
	var wait: Callable = func() -> void: probe.append(await view.request_input())
	wait.call()
	await get_tree().process_frame


func test_click_ground_walks_there() -> void:
	var parts: Array = _fixture()
	var walk: CityWalkState = parts[1]
	var view: Hd2dCityView = parts[2]
	var probe: Array[CityCommand] = []
	await _wait_input(view, probe)
	var target: Vector2i = walk.position() + Vector2i(3, 2)
	_click(view, view.cell_screen_position(target))
	assert_eq(probe.size(), 1, "点地面后发出第一步")
	assert_eq(probe[0].action, &"move")
	var last: Vector2i = view.controls.path.back()
	assert_eq(last, target, "寻路终点是点到的格")
	view.leave()


## #783：点选路径还没走完时（两步之间、主角在补间里），不插空闲帧；走到终点停下等玩家时才交。
func test_click_path_in_progress_sends_no_idle() -> void:
	var parts: Array = _fixture()
	var walk: CityWalkState = parts[1]
	var view: Hd2dCityView = parts[2]
	view.idle_frames = true
	view.set_process(false)
	var frame: float = CityActorRules.IDLE_FRAME_MODERN_MSEC / 1000.0
	var probe: Array[CityCommand] = []
	await _wait_input(view, probe)
	var target: Vector2i = walk.position() + Vector2i(3, 2)
	_click(view, view.cell_screen_position(target))
	var steps: int = 0
	while probe.size() == 1 and probe[0].action == &"move" and steps < 10:
		view._idle_frame(frame * 2.0)
		assert_lt(view._idle_msec, 0.0, "路径中途（第 %d 步交出后）不计时" % steps)
		CityWalkRules.step(walk, probe[0].value)
		steps += 1
		probe.clear()
		await _wait_input(view, probe)
		if walk.position() != target:
			view._idle_frame(frame * 2.0)
			assert_lt(view._idle_msec, 0.0, "两步之间等下一步时不计时")
	assert_eq(walk.position(), target, "走到了点的格")
	assert_eq(probe.size(), 0, "到终点后停下等玩家")
	view._idle_frame(frame)
	view._idle_frame(frame * 1.5)
	await get_tree().process_frame
	assert_eq(probe.size(), 1, "停下以后才交空闲帧")
	if probe.size() == 1:
		assert_eq(probe[0].action, &"idle")
	view.leave()


func test_click_house_walks_to_its_door() -> void:
	var parts: Array = _fixture()
	var walk: CityWalkState = parts[1]
	var view: Hd2dCityView = parts[2]
	assert_true(CityMapRules.is_blocked(walk.map, Vector2i(13, 7)), "点的是房子")
	var probe: Array[CityCommand] = []
	await _wait_input(view, probe)
	_click(view, view.cell_screen_position(Vector2i(13, 7)))
	assert_eq(probe.size(), 1, "点房子也会走")
	var last: Vector2i = view.controls.path.back()
	assert_eq(last, DOOR, "走到这栋房子的门格，到了就进门")
	view.leave()


func test_click_actor_walks_up_to_talk() -> void:
	var parts: Array = _fixture()
	var walk: CityWalkState = parts[1]
	var view: Hd2dCityView = parts[2]
	var actor: CityActor = CityActor.new()
	actor.slot = 4
	actor.type = 1
	actor.position = walk.position() + Vector2i(5, 1)
	var actors: Array[CityActor] = [actor]
	walk.actors = actors
	view.refresh()
	var sprite: Node3D = view.actors.get_node("Actor4")
	var body: Vector2 = view.stage.camera().unproject_position(
		sprite.global_position + Vector3(0, 0.9, 0)
	)
	var probe: Array[CityCommand] = []
	await _wait_input(view, probe)
	_click(view, body)
	assert_eq(probe.size(), 1, "点人物会走过去")
	var last: Vector2i = view.controls.path.back()
	assert_eq(last, actor.position, "朝人物走，进他身边一格就按原版碰人出提示")
	view.leave()


func test_click_unreachable_marks_refusal() -> void:
	var parts: Array = _fixture()
	var view: Hd2dCityView = parts[2]
	var probe: Array[CityCommand] = []
	await _wait_input(view, probe)
	var center: Vector2i = Vector2i(21, 19)
	_click(view, view.cell_screen_position(center))
	assert_eq(probe.size(), 0, "去不了就不动")
	assert_true(view.controls.path.is_empty())
	# A2 指引开着（HD 皮肤默认）时红叉挂在 Wayfinding 节点下，关着时直接挂在 world 下；两种都算。
	var marks: Array[Node] = view.stage.world.find_children("ClickRefused", "", true, false)
	assert_false(marks.is_empty(), "点处打红叉")
	view.leave()


## RC-042：路上站着人时寻路绕开他的占格（站位四周 3×3），不再直线撞上去侧滑、原地来回；
## 走了一步后人物挪进路径，按当前站位重算接着走。
func test_click_path_detours_around_people() -> void:
	var parts: Array = _fixture()
	var walk: CityWalkState = parts[1]
	var view: Hd2dCityView = parts[2]
	walk.daylight = true
	var start: Vector2i = walk.position()
	var target: Vector2i = start + Vector2i(6, 0)
	var blocker: CityActor = CityActor.new()
	blocker.slot = 0
	blocker.type = 0
	blocker.position = start + Vector2i(3, 0)
	walk.actors = [blocker]
	var probe: Array[CityCommand] = []
	await _wait_input(view, probe)
	_click(view, view.cell_screen_position(target))
	assert_eq(probe.size(), 1, "点地面后发出第一步")
	var path: Array[Vector2i] = view.controls.path.duplicate()
	var last: Vector2i = path.back()
	assert_eq(last, target, "终点仍是点到的格")
	for cell: Vector2i in path:
		assert_eq(CityActorRules.occupied(walk, cell), 0, "路径不进人物占格 %s" % cell)
	# 人物挪到下一格上：下一次取方向时按新站位重算，仍走到终点。
	blocker.position = path[0] + Vector2i(0, 0)
	var direction: int = view.controls.next_direction(start)
	assert_eq(direction, -1, "原路被挡，原路径作废")
	assert_true(view.controls.set_destination(start, target, view._passable), "按新站位能重算")
	for cell: Vector2i in view.controls.path:
		if cell != target:
			assert_eq(CityActorRules.occupied(walk, cell), 0, "新路径也不进人物占格 %s" % cell)
	view.leave()


## 点人物：所点人物自己的占格不算挡，能走到他跟前。
func test_click_person_reaches_them() -> void:
	var parts: Array = _fixture()
	var walk: CityWalkState = parts[1]
	var view: Hd2dCityView = parts[2]
	walk.daylight = true
	var person: CityActor = CityActor.new()
	person.slot = 1
	person.type = 0
	person.position = walk.position() + Vector2i(4, 1)
	walk.actors = [person]
	view._goal = person.position
	assert_true(
		view.controls.set_destination(walk.position(), person.position, view._passable), "能走到所点人物跟前"
	)
	view.stop_path()
	view.leave()


## 点门、门格上站着人（伊斯坦布尔造船厂开局即如此）：走到跟前停下等，不撞人侧滑，也不滑进别家的门。
func test_click_crowded_door_stops_short() -> void:
	var parts: Array = _fixture()
	var walk: CityWalkState = parts[1]
	var view: Hd2dCityView = parts[2]
	walk.daylight = true
	var keeper: CityActor = CityActor.new()
	keeper.slot = 2
	keeper.type = 0
	keeper.position = DOOR
	walk.actors = [keeper]
	var probe: Array[CityCommand] = []
	await _wait_input(view, probe)
	_click(view, view.cell_screen_position(Vector2i(13, 7)))
	var steps: int = 0
	while probe.size() == 1 and steps < 30:
		var command: CityCommand = probe[0]
		assert_eq(command.action, &"move")
		var before: Vector2i = walk.position()
		var ahead: Vector2i = before + CityWalkRules.DIRECTIONS[command.value]
		assert_eq(CityActorRules.occupied(walk, ahead), 0, "不朝人物占格迈步 %s" % ahead)
		CityWalkRules.step(walk, command.value)
		assert_eq(walk.position(), ahead, "没有撞人侧滑")
		steps += 1
		probe.clear()
		await _wait_input(view, probe)
	assert_gt(steps, 0, "朝门走了过去")
	assert_ne(walk.position(), DOOR, "门口有人，停在跟前")
	assert_true(view.controls.path.is_empty(), "停下等玩家再点")
	view.leave()


## RCW-0181：点门、门格上站着人时，连续移动的路线截在进他占格（门四周 3×3）之前，走到跟前停下不撞人；
## 门格没人或点的不是门，路线原样。
func test_crowded_door_path_stops_short_of_person() -> void:
	var parts: Array = _fixture()
	var walk: CityWalkState = parts[1]
	var view: Hd2dCityView = parts[2]
	var path: Array[Vector2i] = [
		DOOR + Vector2i(0, 4),
		DOOR + Vector2i(0, 3),
		DOOR + Vector2i(0, 2),
		DOOR + Vector2i(0, 1),
		DOOR
	]
	assert_eq(Hd2dCityClick.short_of_crowd(view, DOOR, path), path, "门格没人：路线原样")
	_stand(walk, view, DOOR)
	var cut: Array[Vector2i] = Hd2dCityClick.short_of_crowd(view, DOOR, path)
	assert_eq(cut, path.slice(0, 3), "门格上有人：停在他占格外")
	for cell: Vector2i in cut:
		assert_eq(CityActorRules.occupied(walk, cell), 0, "%s 不在人物占格里" % cell)
	var near: Array[Vector2i] = [DOOR + Vector2i(0, 1), DOOR]
	assert_true(Hd2dCityClick.short_of_crowd(view, DOOR, near).is_empty(), "已在跟前：不再迈步")
	var ground: Vector2i = DOOR + Vector2i(0, 1)
	assert_eq(Hd2dCityClick.short_of_crowd(view, ground, near), near, "点的不是门：路线原样")
	view.leave()


func _stand(walk: CityWalkState, view: Hd2dCityView, at: Vector2i) -> void:
	var person: CityActor = CityActor.new()
	person.slot = 5
	person.type = 0
	person.position = at
	var actors: Array[CityActor] = [person]
	walk.actors = actors
	view.refresh()


## 门前站着人、点在门面下半截（同时落在人身上）：门优先，目标是门格而不是那个人（主导 2026-11-13）。
func test_click_door_behind_person_prefers_door() -> void:
	var parts: Array = _fixture()
	var walk: CityWalkState = parts[1]
	var view: Hd2dCityView = parts[2]
	_stand(walk, view, DOOR + Vector2i(0, 1))
	var camera: Camera3D = view.stage.camera()
	var point: Vector2 = camera.unproject_position(view.door_front(DOOR) + Vector3(0, 0.6, 0))
	assert_eq(Hd2dCityClick._actor_at(view, point), DOOR + Vector2i(0, 1), "点处落在人身上（夹具前提）")
	assert_eq(Hd2dCityClick.goal(view, point), DOOR, "门优先：去门格")
	view.leave()


## RCW-0181：门前站着人、点在门面最下面一截（门槛，人腿挡着的地方）也是门优先，不触发路人对白。
func test_click_door_sill_behind_person_prefers_door() -> void:
	var parts: Array = _fixture()
	var walk: CityWalkState = parts[1]
	var view: Hd2dCityView = parts[2]
	_stand(walk, view, DOOR + Vector2i(0, 1))
	var camera: Camera3D = view.stage.camera()
	for lift: Vector3 in [Vector3(0, 0.1, 0), Vector3(0, 0, 0.5), Vector3(0.4, 0, 0.8)]:
		var point: Vector2 = camera.unproject_position(view.door_front(DOOR) + lift)
		assert_eq(
			Hd2dCityClick._actor_at(view, point), DOOR + Vector2i(0, 1), "%s 落在人身上（夹具前提）" % lift
		)
		assert_eq(Hd2dCityClick.goal(view, point), DOOR, "%s 门优先：去门格" % lift)
	view.leave()


## 人站在门旁、点的是他身上门面以外的地方：照旧走过去找他说话。
func test_click_person_beside_door_still_talks() -> void:
	var parts: Array = _fixture()
	var walk: CityWalkState = parts[1]
	var view: Hd2dCityView = parts[2]
	var at: Vector2i = DOOR + Vector2i(3, 1)
	_stand(walk, view, at)
	var sprite: Node3D = view.actors.get_node("Actor5")
	var body: Vector2 = view.stage.camera().unproject_position(
		sprite.global_position + Vector3(0.2, 0.9, 0)
	)
	assert_eq(Hd2dCityClick.goal(view, body), at, "点在门面外：目标是人物")
	view.leave()
