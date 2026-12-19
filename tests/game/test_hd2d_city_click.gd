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
	assert_true(CityMapRules.is_blocked(walk.map, Vector2i(13, 7)), "远处侧墙是房子")
	var camera: Camera3D = view.stage.camera()
	var side_wall: Vector2 = view.cell_screen_position(Vector2i(13, 7))
	var roof: Vector2 = view.cell_screen_position(Vector2i(12, 7))
	assert_ne(Hd2dCityClick.goal(view, side_wall), DOOR, "反馈 #5：点远处侧墙不再吸附到门")
	assert_ne(Hd2dCityClick.goal(view, roof), DOOR, "反馈 #5：点门上方屋顶不再吸附到门")
	var probe: Array[CityCommand] = []
	await _wait_input(view, probe)
	var doorway: Vector2 = camera.unproject_position(view.door_front(DOOR) + Vector3(0, 1.2, 0))
	_click(view, doorway)
	assert_eq(probe.size(), 1, "点门洞内框会走")
	var last: Vector2i = view.controls.path.back()
	assert_eq(last, DOOR, "走到这栋房子的门格，到了就进门")
	view.leave()


## 反馈 #5 偏轴透视回归：门洞位于画面左右边缘时，射线与门面竖直平面精确求交，
## 门内高处（±0.70m, y=1.9m 及 ±0.89m, y=1.2m）均准确命中，门外墙面（±1.15m, y=1.9m）与门上方不误触发进门。
func test_off_axis_doorway_ray_plane_hits_inside_only() -> void:
	var prev_size: Vector2i = get_tree().root.size
	get_tree().root.size = Vector2i(1920, 1080)
	var parts: Array = _fixture()
	var walk: CityWalkState = parts[1]
	var view: Hd2dCityView = parts[2]
	var camera: Camera3D = view.stage.camera()
	var base: Vector3 = view.door_front(DOOR)
	var viewport: Rect2 = view.get_viewport().get_visible_rect()
	for shift_x: int in [-6, 0, 6]:
		walk.camera = Vector2i(4, 3)
		walk.relative = Vector2i(DOOR.x + shift_x, DOOR.y + 4) - walk.camera
		view.refresh()
		for inside: Vector3 in [
			Vector3(-0.70, 1.9, 0.0),
			Vector3(0.0, 1.9, 0.0),
			Vector3(0.70, 1.9, 0.0),
			Vector3(-0.89, 1.2, 0.0),
			Vector3(0.89, 1.2, 0.0),
			Vector3(0.0, 0.0, 0.34)
		]:
			var pt: Vector2 = camera.unproject_position(base + inside)
			assert_true(viewport.has_point(pt), "偏移 %d 采样点 %s 应在屏幕内" % [shift_x, inside])
			assert_eq(Hd2dCityClick.goal(view, pt), DOOR, "偏移 %d 门内点 %s 应命中门" % [shift_x, inside])
		for outside: Vector3 in [
			Vector3(-1.15, 1.9, 0.0),
			Vector3(1.15, 1.9, 0.0),
			Vector3(0.0, 2.8, 0.0),
			Vector3(0.0, 0.0, 0.70)
		]:
			var pt: Vector2 = camera.unproject_position(base + outside)
			assert_true(viewport.has_point(pt), "偏移 %d 门外点 %s 应在屏幕内" % [shift_x, outside])
			assert_ne(
				Hd2dCityClick.goal(view, pt),
				DOOR,
				"偏移 %d 门外墙面/上方/过远门槛 %s 不应命中门" % [shift_x, outside]
			)
	view.leave()
	get_tree().root.size = prev_size


## 真实里斯本 3D 几何偏轴回归：同时覆盖石拱设施门（0 号门 41,59）与民居门（7 号门 69,49），
## 在 1920×1080 左右偏轴站位下，门内 ±0.70m 高 1.9m 准确命中，石框内可点击，框外墙面不吸进门。
func test_real_lisbon_off_axis_gate_and_house_doors() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	var path: String = directory.path_join("maps/city/000.json")
	if directory.is_empty() or not PackFiles.exists(path):
		pending("真实城市地图须设置 NEWKOUKAI2_DATA；缺数据不计为通过")
		return
	var prev_size: Vector2i = get_tree().root.size
	get_tree().root.size = Vector2i(1920, 1080)
	var parsed: Variant = JSON.parse_string(PackFiles.read_text(path))
	var row: Dictionary = parsed if parsed is Dictionary else {}
	var map: CityMapDef = CityMapDef.from_dict(row)
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	assert_true(session.reset_title())
	var walk: CityWalkState = CityWalkRules.enter(map, 0)
	session.ctx.services.city._walk = walk
	var stage: Node3D = HD2D_PORT.instantiate()
	add_child_autofree(stage)
	var view: Hd2dCityView = stage.get_node("View")
	view.configure(session, ArtResolver.new("user://missing-hd2d"), 1000.0)
	view.background_build = false
	view.idle_frames = false
	view.enter(0, walk)
	var camera: Camera3D = view.stage.camera()
	var viewport: Rect2 = view.get_viewport().get_visible_rect()
	# [门位, 左右偏轴的主角格]：含石拱门 (41,59) 与实测民居门 (69,49) 偏轴站位 (61,53)。
	for sample: Array in [
		[Vector2i(41, 59), [Vector2i(35, 63), Vector2i(47, 63)]],
		[Vector2i(69, 49), [Vector2i(61, 53), Vector2i(75, 53)]]
	]:
		var door: Vector2i = sample[0]
		var spots: Array = sample[1]
		var base: Vector3 = view.door_front(door)
		for hero_cell: Vector2i in spots:
			walk.camera = Vector2i(clampi(hero_cell.x - 12, 0, 72), clampi(hero_cell.y - 13, 0, 72))
			walk.relative = hero_cell - walk.camera
			view.refresh()
			for inside: Vector3 in [Vector3(-0.70, 1.9, 0.0), Vector3(0.70, 1.9, 0.0)]:
				var pt: Vector2 = camera.unproject_position(base + inside)
				if viewport.has_point(pt):
					assert_eq(
						Hd2dCityClick.goal(view, pt),
						door,
						"里斯本门 %s 从 %s 点内点 %s 应命中" % [door, hero_cell, inside]
					)
			var frame: Vector2 = view.geometry.houses.gate_frames.get(door, Vector2.ZERO)
			var wall: float = maxf(1.15, frame.x * 0.5 + 0.25)
			if frame.x > 2.3:
				var stone: Vector2 = camera.unproject_position(base + Vector3(1.15, 1.9, 0))
				if viewport.has_point(stone):
					assert_eq(Hd2dCityClick.goal(view, stone), door, "旧墙面采样点实际在石框内")
			for outside: Vector3 in [Vector3(-wall, 1.9, 0.0), Vector3(wall, 1.9, 0.0)]:
				var pt: Vector2 = camera.unproject_position(base + outside)
				if viewport.has_point(pt):
					assert_ne(
						Hd2dCityClick.goal(view, pt),
						door,
						"里斯本门 %s 从 %s 点墙面 %s 不应误吸进门" % [door, hero_cell, outside]
					)
	view.leave()
	get_tree().root.size = prev_size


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
	var probe: Array[CityCommand] = []
	await _wait_input(view, probe)
	var body: Vector2 = view.stage.camera().unproject_position(
		sprite.global_position + Vector3(0, 0.9, 0)
	)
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


## 1×1 碰撞 + DEC-MOVE-CONTINUOUS 附则 1：点门洞且门格上站着人时，门前一格不再被 3×3 占格封死，
## 主角直接走到门前并按 door_walkthrough 进门，不撞人侧滑也不出对白。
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
	view.refresh()
	var probe: Array[CityCommand] = []
	await _wait_input(view, probe)
	var doorway: Vector2 = view.stage.camera().unproject_position(
		view.door_front(DOOR) + Vector3(0, 1.2, 0)
	)
	_click(view, doorway)
	var steps: int = 0
	while probe.size() == 1 and steps < 30:
		var command: CityCommand = probe[0]
		assert_eq(command.action, &"move")
		var before: Vector2i = walk.position()
		var ahead: Vector2i = before + CityWalkRules.DIRECTIONS[command.value]
		if ahead != DOOR:
			assert_eq(CityActorRules.occupied(walk, ahead), 0, "门前路不进人物占格 %s" % ahead)
		assert_true(CityWalkRules.step(walk, command.value), "不撞人停步")
		assert_eq(walk.position(), ahead, "没有撞人侧滑")
		assert_eq(walk.prompt_selector, 0, "不弹撞人对白")
		steps += 1
		probe.clear()
		if walk.position() == DOOR:
			break
		await _wait_input(view, probe)
	assert_gt(steps, 0, "朝门走了过去")
	assert_eq(walk.position(), DOOR, "1×1 下按 door_walkthrough 顺利进门")
	view.leave()


## RCW-0181 + 1×1 碰撞：点门时门格本身走 door_walkthrough 放行；若门前非门格仍有人挡在路径上，
## short_of_crowd 仍截在进他占格之前；非门目标路线原样。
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
	assert_eq(
		Hd2dCityClick.short_of_crowd(view, DOOR, path),
		path,
		"1×1 下仅门格站人时门前一格空闲、门格按 door_walkthrough 放行"
	)
	var front_blocker: CityActor = CityActor.new()
	front_blocker.slot = 6
	front_blocker.type = 0
	front_blocker.position = DOOR + Vector2i(0, 1)
	walk.actors.append(front_blocker)
	var cut: Array[Vector2i] = Hd2dCityClick.short_of_crowd(view, DOOR, path)
	assert_eq(cut, path.slice(0, 3), "门前非门格站人：截在他占格之前")
	for cell: Vector2i in cut:
		assert_eq(CityActorRules.occupied(walk, cell), 0, "%s 不在人物占格里" % cell)
	var near: Array[Vector2i] = [DOOR + Vector2i(0, 1), DOOR]
	assert_true(Hd2dCityClick.short_of_crowd(view, DOOR, near).is_empty(), "门前非门格有人且已在跟前：不再迈步")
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


## 镜头区域过渡中（progress 介于 0 与 1 之间）按当前帧投影点人物，仍精准命中人物格。
func test_click_actor_during_camera_zoom_transition_hits_current_frame() -> void:
	var parts: Array = _fixture()
	var walk: CityWalkState = parts[1]
	var view: Hd2dCityView = parts[2]
	var zones: Array[Dictionary] = [
		{"rect": [0, 0, 12, 12], "zoom": 1.0, "seconds": 0.6},
		{"rect": [12, 10, 16, 16], "zoom": 2.4, "lead": 6.0, "seconds": 0.6},
	]
	view.geometry.houses.spec["camera_zones"] = zones
	view.zoom.configure(zones, view.stage.base_distance)
	view.zoom._geometry = view.geometry
	view.zoom.snap(Vector2(6, 6))
	var actor: CityActor = CityActor.new()
	actor.slot = 4
	actor.type = 1
	actor.position = walk.position() + Vector2i(5, 1)
	walk.actors = [actor]
	view.refresh()
	var probe: Array[CityCommand] = []
	await _wait_input(view, probe)
	# 手动推进半段过渡，确认此刻正处于镜头缩放途中。
	for _i: int in 12:
		view._process(1.0 / 60.0)
	assert_between(view.zoom.progress, 0.05, 0.95, "应处于镜头缩放过渡中")
	var sprite: Node3D = view.actors.get_node("Actor4")
	var body: Vector2 = view.stage.camera().unproject_position(
		sprite.global_position + Vector3(0, 0.9, 0)
	)
	_click(view, body)
	assert_eq(probe.size(), 1, "缩放途中按当帧投影点人物应立即响应")
	var last: Vector2i = view.controls.path.back()
	assert_eq(last, actor.position, "缩放途中点人物应准确走向人物格")
	view.leave()


## 非实景底图（planned_props 为假）保留传统 Props 节点，其可见道具格拾取仍返回原逻辑格。
func test_pick_cell_returns_legacy_props_node_cells() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	var path: String = directory.path_join("maps/city/000.json")
	if directory.is_empty() or not PackFiles.exists(path):
		pending("真实城市地图须设置 NEWKOUKAI2_DATA；缺数据不计为通过")
		return
	var parsed: Variant = JSON.parse_string(PackFiles.read_text(path))
	var row: Dictionary = parsed if parsed is Dictionary else {}
	var map: CityMapDef = CityMapDef.from_dict(row)
	map.map_id = 999  # 绕开实景街区补丁，专门验证传统 Props 节点路径。
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	assert_true(session.reset_title())
	var walk: CityWalkState = CityWalkRules.enter(map, 0)
	session.ctx.services.city._walk = walk
	var stage: Node3D = HD2D_PORT.instantiate()
	add_child_autofree(stage)
	var view: Hd2dCityView = stage.get_node("View")
	view.configure(session, ArtResolver.new("user://missing-data"), 0.0)
	view.enter(0, walk)
	await get_tree().process_frame
	var props: Node = view.stage.world.get_node_or_null("Geometry/CityGeometry/Props")
	assert_not_null(props, "底图视图应生成传统 Props 节点")
	if props == null:
		view.leave()
		return
	var camera: Camera3D = view.stage.camera()
	var checked: int = 0
	for prop: Node in props.get_children():
		var tokens: PackedStringArray = String(prop.name).split("_")
		var cell: Vector2i = Vector2i(int(tokens[-2]), int(tokens[-1]))
		if Hd2dPicker.on_screen(camera, Hd2dPicker.square_center(cell, view.cell_size)):
			assert_eq(view.pick_cell(view.cell_screen_position(cell)), cell, "底图道具格 %s" % cell)
			checked += 1
	assert_gt(checked, 0, "底图进港视口内应有可见传统道具格")
	view.leave()


func test_recessed_gate_frame_ray() -> void:
	var parts: Array = _fixture()
	var view: Hd2dCityView = parts[2]
	var walk: CityWalkState = parts[1]
	var geometry: Hd2dCityGeometry = Hd2dCityGeometry.new(walk.map)
	geometry.houses = Hd2dCityHouses.new(geometry, {})
	view.geometry = geometry
	geometry.houses.notch_backs[DOOR] = view.door_front(DOOR).z - 1.0
	geometry.houses.note_gate(DOOR, 2.8, 3.4)
	var camera: Camera3D = view.stage.camera()
	var base: Vector3 = view.door_front(DOOR)
	camera.look_at(base + Vector3.UP)
	for offset: Vector3 in [Vector3(0, 1.5, -0.95), Vector3(1.3, 1.9, 0)]:
		var point: Vector2 = camera.unproject_position(base + offset)
		assert_eq(Hd2dCityClick._door_at_point(view, point, false), DOOR, "凹口与石框")
	view.leave()


## 布里斯托尔道具店的门楣、门旁路人及离开挂牌后的真实站位。
func test_bristol_visible_opening_and_clear_road() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty() or not PackFiles.exists(directory.path_join("maps/city/030.json")):
		pending("布里斯托尔需要真实地图")
		return
	var data: GameData = GameData.load_from(directory)
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	assert_true(session.reset_title())
	var walk: CityWalkState = CityWalkRules.enter(data.city_map(30), 30)
	walk.camera = Vector2i(72, 60)
	walk.relative = Vector2i(85, 73) - walk.camera
	walk.actors.clear()
	session.ctx.services.city._walk = walk
	var previous: Vector2i = get_tree().root.size
	get_tree().root.size = Vector2i(1280, 720)
	var stage: Node3D = HD2D_PORT.instantiate()
	add_child_autofree(stage)
	var view: Hd2dCityView = stage.get_node("View")
	view.configure(session, ArtResolver.new(), 1000.0)
	view.background_build = false
	view.continuous_walk = false
	view.enter(30, walk)
	var camera: Camera3D = view.stage.camera()
	var door: Vector2i = Vector2i(85, 70)
	var base: Vector3 = view.door_front(door)
	var box: AABB = Hd2dCityClick.door_box(view, door, 0.35)
	var wall_heights: Array[float]
	var door_offsets: Array[Vector3]
	if view.geometry.houses.gate_frames.has(door):
		assert_almost_eq(box.end.y, 3.175, 0.01)
		assert_almost_eq(base.z - box.position.z, 1.0, 0.01)
		wall_heights = [3.3, 3.6, 3.9]
		door_offsets = [
			Vector3(0, 3.175, 0),
			Vector3(-1.5, 1.9, 0),
			Vector3(1.5, 1.9, 0),
			Vector3(0, 1.5, -0.95),
			Vector3(0, 0, 0.34)
		]
	else:
		# 烘焙模型房没有程序门廊的石框和凹口。
		assert_almost_eq(box.end.y, Hd2dCityClick.MIN_DOOR_SIZE.y, 0.01)
		assert_almost_eq(base.z - box.position.z, 0.0, 0.01)
		wall_heights = [2.7, 3.0, 3.3, 3.6, 3.9]
		door_offsets = [
			Vector3(0, 2.45, 0), Vector3(-0.85, 1.5, 0), Vector3(0.85, 1.5, 0), Vector3(0, 0, 0.34)
		]
	for height: float in wall_heights:
		var point: Vector2 = camera.unproject_position(base + Vector3.UP * height)
		assert_ne(Hd2dCityClick.goal(view, point), door, "门楣上实墙 %.1f" % height)
	for offset: Vector3 in door_offsets:
		var point: Vector2 = camera.unproject_position(base + offset)
		assert_eq(Hd2dCityClick.goal(view, point), door, "可见门框、凹口与门槛 %s" % offset)
	for side: int in [-1, 1]:
		var side_cell: Vector2i = door + Vector2i(side, 1)
		_stand(walk, view, side_cell)
		var foot: Vector2 = camera.unproject_position(
			view.feet_point(side_cell) + Vector3.UP * 0.05
		)
		assert_eq(Hd2dCityClick._actor_at(view, foot), side_cell)
		assert_eq(Hd2dCityClick.goal(view, foot), side_cell, "侧方路人脚部不被门槛抢占")
	view._focus(view.feet_point(Vector2i(87, 73)))
	view._settle_fades()
	var outline: bool = view.hero.xray_material.get_shader_parameter("outline")
	assert_false(outline, "开阔站位无描边")
	view.leave()
	get_tree().root.size = previous


## RCW-0281：从北墙走进空地，房子仍在恢复实心，主角的重绘和描边应立即撤掉。
func test_ghost_redraw_tracks_current_house_not_fade_tail() -> void:
	var parts: Array = _fixture()
	var view: Hd2dCityView = parts[2]
	var house: Hd2dCityHouses.House = Hd2dCityHouses.House.new()
	house.wx0 = 19.0
	house.wx1 = 24.0
	house.wz0 = 18.0
	house.wz1 = 23.0
	house.eave = 6.0
	view.geometry.houses.houses.assign([house])
	view._focus(Vector3(21.0, 0.0, 17.9))
	view._settle_fades()
	var xray: ShaderMaterial = view.hero.xray_material
	var outlined: bool = xray.get_shader_parameter(&"outline")
	assert_true(outlined, "贴北墙启用重绘")
	view._focus(Vector3(30.0, 0.0, 17.9))
	assert_true(view._house_fades.busy(), "旧建筑还在渐变")
	outlined = xray.get_shader_parameter(&"outline")
	assert_false(outlined, "空地立即关闭重绘和描边")
	view.leave()
