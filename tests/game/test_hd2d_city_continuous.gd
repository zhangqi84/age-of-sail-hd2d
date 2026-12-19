# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：DEC-MOVE-CONTINUOUS 第 2 期（RC-095，用户 2026-10-28：“按一下方向键要立刻走动，松开要立刻停止，不能有延迟；
# 鼠标点一下要立刻往目标方向走，不能卡顿”）。HD-2D 城市视图开连续移动：按住方向键当帧主角就有位移，越过格界
# 才向城市流程交一步；松开 3 帧内停住；点地面当帧朝目标起步，空地上斜着直走。走真实的 TravelInput → 视图链路。
extends GutTest

const HD2D_PORT: PackedScene = preload("res://game/scenes/hd2d/port.tscn")
const FRAME: float = 1.0 / 60.0

var _was_default_run: bool = true


func before_each() -> void:
	Hd2dCityView.continuous_default = true
	_was_default_run = TravelInput.default_run
	# 本文件的步数、用时按跑速写；走跑切换另见 test_city_walk_run。
	TravelInput.default_run = true


func after_each() -> void:
	Hd2dCityView.continuous_default = false
	TravelInput.default_run = _was_default_run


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
	walk.port_id = 0
	walk.camera = Vector2i(4, 3)
	walk.relative = Vector2i(10, 10)
	session.ctx.services.city._walk = walk
	var stage: Node3D = HD2D_PORT.instantiate()
	add_child_autofree(stage)
	var view: Hd2dCityView = stage.get_node("View")
	view.configure(session, ArtResolver.new("user://missing-hd2d"), 1.0)
	view.enter(0, walk)
	assert_true(view.continuous_walk)
	return [session, walk, view]


func _key(view: Hd2dCityView, keycode: Key, pressed: bool) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = keycode
	event.physical_keycode = keycode
	event.pressed = pressed
	view.controls._unhandled_input(event)


func _wait_input(view: Hd2dCityView, probe: Array[CityCommand]) -> void:
	var wait: Callable = func() -> void: probe.append(await view.request_input())
	wait.call()
	await get_tree().process_frame


func test_held_key_moves_first_frame_and_crossing_answers_one_step() -> void:
	var parts: Array = _fixture()
	var walk: CityWalkState = parts[1]
	var view: Hd2dCityView = parts[2]
	var probe: Array[CityCommand] = []
	await _wait_input(view, probe)
	var start: Vector3 = view.hero.position
	_key(view, KEY_RIGHT, true)
	assert_eq(probe.size(), 0, "按下时不再一下交整格")
	view._walk_frame(FRAME)
	assert_gt(view.hero.position.x, start.x, "按下当帧主角就有位移")
	var frames: int = 1
	while probe.is_empty() and frames < 60:
		view._walk_frame(FRAME)
		frames += 1
	assert_eq(probe.size(), 1, "越过格界交一步")
	assert_eq(probe[0].action, &"move")
	assert_eq(probe[0].value, CityWalkRules.DIRECTIONS.find(Vector2i.RIGHT))
	assert_lte(frames, 12, "从格心走半格约 0.15 秒")
	assert_eq(walk.fraction.x, view.walker.body.fraction().x, "格内分数同步到行走状态")
	view.leave()


func test_release_stops_same_frame() -> void:
	var parts: Array = _fixture()
	var view: Hd2dCityView = parts[2]
	var probe: Array[CityCommand] = []
	await _wait_input(view, probe)
	_key(view, KEY_DOWN, true)
	for frame: int in 5:
		view._walk_frame(FRAME)
	assert_true(view.walker.body.moving())
	_key(view, KEY_DOWN, false)
	var stops: int = 0
	while view.walker.body.moving() and stops < 10:
		view._walk_frame(FRAME)
		stops += 1
	assert_lte(stops, 1, "松手当帧速度归零")
	var resting: Vector3 = view.hero.position
	view._walk_frame(FRAME)
	assert_eq(view.hero.position, resting, "停在格中间不再滑")
	view.leave()


func test_click_ground_starts_toward_target_same_frame() -> void:
	var parts: Array = _fixture()
	var walk: CityWalkState = parts[1]
	var view: Hd2dCityView = parts[2]
	var probe: Array[CityCommand] = []
	await _wait_input(view, probe)
	var target: Vector2i = walk.position() + Vector2i(4, 3)
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.position = view.cell_screen_position(target)
	event.global_position = event.position
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = false
	view.controls._unhandled_input(event)
	assert_true(view.walker.follower.active(), "点下就有路点")
	var start: Vector3 = view.hero.position
	view._walk_frame(FRAME)
	assert_gt(view.hero.position.x, start.x, "当帧起步")
	assert_gt(view.hero.position.z, start.z, "空地上斜着朝目标走，不先走完一条直边")
	view.leave()


## 城市流程的替身：等视图交来的移动，走一步规则，再发 city.moved。
func _pump(view: Hd2dCityView, walk: CityWalkState, running: Array[bool]) -> void:
	while running[0]:
		var command: CityCommand = await view.request_input()
		if command.action != &"move":
			continue
		var event: GameEvent = GameEvent.new()
		event.type = &"city.moved"
		event.data = {"moved": CityWalkRules.step(walk, command.value)}
		view.on_event(event)


## 走到停下：返回 [单帧最大位移（米）, 走动中精灵背向位移的帧数]。
func _walk_until_stopped(view: Hd2dCityView) -> Array:
	var largest: float = 0.0
	var opposed: int = 0
	var last: Vector3 = view.hero.position
	for frame: int in 300:
		view._walk_frame(FRAME)
		var delta: Vector3 = view.hero.position - last
		last = view.hero.position
		var moved: Vector2 = Vector2(delta.x, delta.z)
		largest = maxf(largest, moved.length())
		# 朝向可能是 8 方向（若昂 run 有斜向帧）：按 DIRECTIONS8 下标换成单位向量（0 上，顺时针每 45°）。
		var index: int = Hd2dSpriteAnimator.DIRECTIONS8.find(view.hero.animator.direction)
		var heading: Vector2 = Vector2(sin(index * PI / 4.0), -cos(index * PI / 4.0))
		if moved.length() > 0.001 and heading.dot(moved) < -0.001:
			opposed += 1
		if not view.walker.follower.active() and not view.walker.body.moving():
			break
	return [largest, opposed]


## 点选正好 45° 时圆心穿过格角，同一帧越过两条格界：第一步结算时圆心已在下一格，
## 不能把主角拉回格心、丢掉路径（用户 11-05：“点击人物右上方……整体向右上方平移”）。
func test_exact_diagonal_click_crosses_cell_corners_without_snapping() -> void:
	var parts: Array = _fixture()
	var walk: CityWalkState = parts[1]
	var view: Hd2dCityView = parts[2]
	var running: Array[bool] = [true]
	_pump(view, walk, running)
	await get_tree().process_frame
	var goal: Vector2i = walk.position() + Vector2i(6, -6)
	view._goal = goal
	assert_true(view.controls.set_destination(walk.position(), goal, view._passable))
	var cells: Array[Vector2i] = view.controls.path.duplicate()
	view.controls.stop_path()
	var body: MoveBody = view.walker.body
	view.walker.follower.set_points(
		PathSmoother.smooth(body.position, cells, body.radius, view._not_passable)
	)
	var result: Array = _walk_until_stopped(view)
	running[0] = false
	assert_eq(body.cell(), goal, "走到点的那一格，中途不丢路径")
	assert_eq(walk.position(), goal, "规则与画面同格")
	var frame_limit: float = body.max_speed * FRAME * view.cell_size * 1.5
	var largest: float = result[0]
	var opposed: int = result[1]
	assert_lt(largest, frame_limit, "没有整格、半格的瞬移")
	assert_eq(opposed, 0, "走动时精灵不背向位移")
	view.leave()


## 先向左走，再点右上方；掉帧时一步能迈过路点，不能掉头往回走（用户 11-06：往右上走时播了
## 面朝左的走路动画）。全程检查朝向。
func test_left_then_click_upper_right_never_turns_back_on_slow_frames() -> void:
	var walker: Hd2dCityWalker = Hd2dCityWalker.new()
	walker.place(Vector2i(20, 20))
	var open: Callable = func(_cell: Vector2i) -> bool: return false
	walker.follower.set_points(PackedVector2Array([Vector2(15.5, 20.5)]))
	for frame: int in 10:
		walker.update(FRAME, Vector2.ZERO, open, true)
	assert_eq(walker.facing(), CityWalkRules.DIRECTIONS.find(Vector2i.LEFT), "先在向左走")
	var at: Vector2 = walker.body.position
	var turn: Vector2 = at + Vector2(3.25, -0.2)
	var goal: Vector2 = turn + Vector2(1.0, -6.0)
	walker.follower.set_points(PackedVector2Array([turn, goal]))
	var left: int = CityWalkRules.DIRECTIONS.find(Vector2i.LEFT)
	var down: int = CityWalkRules.DIRECTIONS.find(Vector2i.DOWN)
	for frame: int in 60:
		var slow: bool = frame % 3 == 2
		walker.update(0.14 if slow else FRAME, Vector2.ZERO, open, true)
		assert_ne(walker.facing(), left, "第 %d 帧不朝左" % frame)
		assert_ne(walker.facing(), down, "第 %d 帧不朝下" % frame)
		if not walker.follower.active():
			break
	assert_false(walker.follower.active(), "走到终点")
	assert_almost_eq(walker.body.position.distance_to(goal), 0.0, 0.1, "停在目标上")


## 点选路径上规则走岔（路人挡路、侧滑）：画面收到规则的格，收的时候是走过去，不站着平移。
func test_click_walk_pulled_by_rules_walks_back_facing_the_pull() -> void:
	var walker: Hd2dCityWalker = Hd2dCityWalker.new()
	walker.place(Vector2i(10, 10))
	var open: Callable = func(_cell: Vector2i) -> bool: return false
	walker.follower.set_points(PackedVector2Array([Vector2(14.5, 10.5)]))
	while not walker.pending():
		walker.update(FRAME, Vector2.ZERO, open, true)
	assert_eq(walker.next(), CityWalkRules.DIRECTIONS.find(Vector2i.RIGHT))
	assert_true(walker.settling(Vector2i(10, 9)), "点选路径走岔交给 settled")
	walker.settled(Vector2i(10, 9))
	assert_false(walker.follower.active(), "走岔后停下")
	assert_eq(walker.facing(), CityWalkRules.DIRECTIONS.find(Vector2i.LEFT), "朝收回去的方向")


## 键盘走岔不交给 settled，视图照旧当场摆正。
func test_key_walk_pulled_by_rules_stays_with_the_view() -> void:
	var walker: Hd2dCityWalker = Hd2dCityWalker.new()
	walker.place(Vector2i(10, 10))
	var open: Callable = func(_cell: Vector2i) -> bool: return false
	while not walker.pending():
		walker.update(FRAME, Vector2.RIGHT, open, true)
	walker.next()
	assert_true(walker.settling(Vector2i(11, 10)), "到的是下一步的格")
	assert_false(walker.settling(Vector2i(10, 9)), "走岔由视图摆正")


## 键盘斜走同样穿过格角：照走不回拉。
func test_diagonal_keys_cross_cell_corners_without_snapping() -> void:
	var parts: Array = _fixture()
	var walk: CityWalkState = parts[1]
	var view: Hd2dCityView = parts[2]
	var running: Array[bool] = [true]
	_pump(view, walk, running)
	await get_tree().process_frame
	var start: Vector2i = walk.position()
	_key(view, KEY_UP, true)
	_key(view, KEY_RIGHT, true)
	var largest: float = 0.0
	var last: Vector3 = view.hero.position
	for frame: int in 60:
		view._walk_frame(FRAME)
		largest = maxf(largest, view.hero.position.distance_to(last))
		last = view.hero.position
	_key(view, KEY_UP, false)
	_key(view, KEY_RIGHT, false)
	running[0] = false
	var travelled: Vector2i = walk.position() - start
	assert_gte(travelled.x, 2, "一秒斜走两格多")
	assert_eq(travelled.x, -travelled.y, "斜走不被拉回")
	assert_lt(largest, view.walker.body.max_speed * FRAME * view.cell_size * 1.5)
	view.leave()


func test_enter_drops_leftover_steps() -> void:
	# 线 2 规则审查 #777：同一帧越过两条格界、第一步就进门时，第二步留在 walker 队列里；
	# 回城落点恰好是这一格也不能多交一步。
	var parts: Array = _fixture()
	var walk: CityWalkState = parts[1]
	var view: Hd2dCityView = parts[2]
	var cell: Vector2i = walk.position()
	view.walker._steps.append([0, cell])
	assert_true(view.walker.pending(), "进门前留下一步")
	view.enter(0, walk)
	assert_false(view.walker.pending(), "回城时 walker 队列清空")
	assert_eq(view.walker.body.cell(), cell, "主角摆在落点")
	assert_almost_eq(view.hero.position, view.feet_point(cell), Vector3.ONE * 0.01, "画面在落点")
	view.leave()


func test_door_cell_next_to_pedestrian_is_not_blocked() -> void:
	# RC-105 + 1×1 碰撞：门格上站人时仍走得进（CityWalkRules.door_walkthrough）；普通格仅人物所在格算占格，邻格放行。
	var parts: Array = _fixture()
	var walk: CityWalkState = parts[1]
	var view: Hd2dCityView = parts[2]
	var door: Vector2i = walk.position() + Vector2i(0, -2)
	walk.map.doors.append({"building_id": 5, "x": door.x, "y": door.y})
	var actor: CityActor = CityActor.new()
	actor.slot = 0
	actor.position = door
	walk.actors = [actor]
	assert_false(view._blocked(door), "门格不算路人占格")
	actor.position = door + Vector2i(1, 0)
	assert_true(view._blocked(door + Vector2i(1, 0)), "普通格同格照旧算占格")
	assert_false(view._blocked(door + Vector2i(1, 1)), "1×1 碰撞：路人旁边的普通邻格不算占格")
	view.leave()


func test_standing_hero_sends_idle_frames() -> void:
	# #783：主角站着等输入、没有方向输入和点选路径时，每 CityActorRules.IDLE_FRAME_MODERN_MSEC 毫秒交一次 idle。
	var parts: Array = _fixture()
	var view: Hd2dCityView = parts[2]
	# 计时由用例逐帧推进，不受无头帧长影响。
	view.set_process(false)
	var probe: Array[CityCommand] = []
	await _wait_input(view, probe)
	assert_true(view.controls.waiting, "在等输入")
	var frame: float = CityActorRules.IDLE_FRAME_MODERN_MSEC / 1000.0
	view._idle_frame(frame * 5.0)
	assert_eq(view._idle_msec, 0.0, "刚开始等输入的那一帧不计入（帧长里多半是等待之前的事）")
	view._idle_frame(frame * 0.9)
	await get_tree().process_frame
	assert_eq(probe.size(), 0, "不到一个空闲帧不交")
	view._idle_frame(frame * 0.2)
	await get_tree().process_frame
	assert_eq(probe.size(), 1, "满一个空闲帧交一次")
	if probe.size() == 1:
		assert_eq(probe[0].action, &"idle", "交的是空闲帧")
		assert_false(probe[0].cancelled, "空闲帧不算取消")
	view.leave()


func test_idle_frames_pause_while_walking_or_paused() -> void:
	var parts: Array = _fixture()
	var view: Hd2dCityView = parts[2]
	# 计时由用例逐帧推进，不受无头帧长影响。
	view.set_process(false)
	var probe: Array[CityCommand] = []
	await _wait_input(view, probe)
	var frame: float = CityActorRules.IDLE_FRAME_MODERN_MSEC / 1000.0
	view.controls.paused = true
	view._idle_frame(frame * 2.0)
	assert_lt(view._idle_msec, 0.0, "开面板（暂停）时不计时")
	view.controls.paused = false
	view.controls.waiting = true
	view._idle_frame(frame)
	view._idle_frame(frame * 0.5)
	assert_gt(view._idle_msec, 0.0, "站着时计时")
	_key(view, KEY_RIGHT, true)
	view._idle_frame(frame * 2.0)
	assert_lt(view._idle_msec, 0.0, "按着方向键时计时清零、不交空闲帧")
	_key(view, KEY_RIGHT, false)
	view.walker.follower.set_points(PackedVector2Array([Vector2(30.0, 30.0)]))
	view._idle_frame(frame * 2.0)
	assert_lt(view._idle_msec, 0.0, "点选路径走动时不交")
	view.walker.follower.clear()
	view.idle_frames = false
	view._idle_frame(frame * 2.0)
	assert_lt(view._idle_msec, 0.0, "关掉空闲帧时不交")
	await get_tree().process_frame
	assert_eq(probe.size(), 0, "以上都没有交空闲帧")
	view.leave()
