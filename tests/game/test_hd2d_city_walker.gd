# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：DEC-MOVE-CONTINUOUS 第 2 期（RC-095，用户 2026-10-28：“按一下方向键要立刻走动，松开要立刻停止，不能有延迟；
# 鼠标点一下要立刻往目标方向走，不能卡顿”）。Hd2dCityWalker：按下当帧有位移、松手当帧速度归零，
# 越过格界才交一步给规则；顶墙推不动时每 0.3 秒交一步（原版碰壁旁路、撞人提示照旧）；规则走到别的格时画面拉过去。
extends GutTest

const FRAME: float = 1.0 / 60.0


func _open(_cell: Vector2i) -> bool:
	return false


func test_press_moves_first_frame_and_crossing_queues_one_step() -> void:
	var walker: Hd2dCityWalker = Hd2dCityWalker.new()
	walker.place(Vector2i(5, 5))
	var start: Vector2 = walker.shown()
	walker.update(FRAME, Vector2.RIGHT, _open, true)
	assert_gt(walker.shown().x, start.x, "按下当帧就有位移")
	assert_false(walker.pending(), "没越过格界不交步")
	var frames: int = 1
	while not walker.pending() and frames < 60:
		walker.update(FRAME, Vector2.RIGHT, _open, true)
		frames += 1
	assert_lte(frames, 12, "从格心走半格约 0.15 秒就越界")
	assert_eq(walker.next(), CityWalkRules.DIRECTIONS.find(Vector2i.RIGHT))
	assert_eq(walker.next(), -1, "一条格界只交一步")
	walker.settled(Vector2i(6, 5))
	assert_eq(walker.body.cell(), Vector2i(6, 5), "规则走到的格与画面一致，不拉动")


func test_release_stops_same_frame_and_blocked_input_freezes() -> void:
	var walker: Hd2dCityWalker = Hd2dCityWalker.new()
	walker.place(Vector2i(5, 5))
	for frame: int in 20:
		walker.update(FRAME, Vector2.DOWN, _open, true)
	var stops: int = 0
	while walker.body.moving() and stops < 10:
		walker.update(FRAME, Vector2.ZERO, _open, true)
		stops += 1
	assert_lte(stops, 1, "松手当帧速度归零")
	walker.update(FRAME, Vector2.DOWN, _open, false)
	assert_false(walker.body.moving(), "城市流程不在等输入（对话、菜单）时不走")


func test_pushing_into_wall_submits_bump_every_step_time() -> void:
	var walker: Hd2dCityWalker = Hd2dCityWalker.new()
	walker.place(Vector2i(5, 5))
	var wall: Callable = func(cell: Vector2i) -> bool: return cell.y == 4
	var frames: int = 0
	while not walker.pending() and frames < 120:
		walker.update(FRAME, Vector2.UP, wall, true)
		frames += 1
	assert_true(walker.pending(), "推不动时交一步，让规则做碰壁旁路")
	assert_between(frames * FRAME, 0.25, 0.45, "约一步的时间")
	assert_eq(walker.next(), CityWalkRules.DIRECTIONS.find(Vector2i.UP))
	# 规则旁路往右挪了一格：画面拉过去，显示偏差在一步的时间里渐消。
	walker.settled(Vector2i(6, 5))
	assert_eq(walker.body.cell(), Vector2i(6, 5))
	assert_lt(walker.shown().x, walker.body.position.x, "从原处滑过去，不瞬移")
	for frame: int in 30:
		walker.update(FRAME, Vector2.ZERO, wall, true)
	assert_almost_eq(walker.shown().x, walker.body.position.x, 0.001)


func test_click_path_follows_smoothed_points_and_keys_cancel_it() -> void:
	var walker: Hd2dCityWalker = Hd2dCityWalker.new()
	walker.place(Vector2i(0, 0))
	var cells: Array[Vector2i] = [Vector2i(1, 0), Vector2i(2, 0), Vector2i(2, 1), Vector2i(2, 2)]
	walker.follower.set_points(PathSmoother.smooth(walker.body.position, cells, 0.3, _open))
	walker.update(FRAME, Vector2.ZERO, _open, true)
	assert_gt(walker.body.velocity.x, 0.0, "点下当帧朝目标起步")
	assert_gt(walker.body.velocity.y, 0.0, "空地上斜着直走，不走直角折线")
	walker.update(FRAME, Vector2.LEFT, _open, true)
	assert_false(walker.follower.active(), "按方向键就放弃路径")
