# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：DEC-MOVE-CONTINUOUS（RC-095，用户 2026-10-28：“按一下方向键要立刻走动，松开要立刻停止，不能有延迟；
# 鼠标点一下要立刻往目标方向走，不能卡顿”）。game/movement 通用移动模块：按下当帧有位移、松手 3 帧内停住、
# 每格 0.3 秒、越过格界恰好报一次、斜着顶墙顺墙滑、差一点没对准门洞时推进去、鼠标路径拉直、1/60 格分数往返。
extends GutTest

const FRAME: float = 1.0 / 60.0


## 墙格表：在 walls 里的格为墙，另外 bounds 之外也是墙。
func _solid(walls: Dictionary, bounds: Rect2i = Rect2i(-50, -50, 100, 100)) -> Callable:
	return func(cell: Vector2i) -> bool: return walls.has(cell) or not bounds.has_point(cell)


func test_place_and_fraction_round_trip() -> void:
	var body: MoveBody = MoveBody.new()
	body.place(Vector2i(7, 3))
	assert_eq(body.cell(), Vector2i(7, 3))
	assert_eq(body.fraction(), Vector2i(30, 30), "缺省放在格心")
	body.place(Vector2i(7, 3), Vector2i(0, 59))
	assert_eq(body.cell(), Vector2i(7, 3))
	assert_eq(body.fraction(), Vector2i(0, 59), "1/60 格分数精确还原")
	assert_false(body.moving())


func test_press_moves_on_first_frame_and_release_stops_within_three() -> void:
	var body: MoveBody = MoveBody.new()
	body.place(Vector2i(0, 0))
	var solid: Callable = _solid({})
	var start: Vector2 = body.position
	body.step(FRAME, Vector2.RIGHT, solid)
	assert_gt(body.position.x, start.x, "按下当帧就有位移")
	for frame: int in 30:
		body.step(FRAME, Vector2.RIGHT, solid)
	assert_almost_eq(body.velocity.length(), body.max_speed, 0.001, "加到满速")
	var stops: int = 0
	while body.moving() and stops < 10:
		body.step(FRAME, Vector2.ZERO, solid)
		stops += 1
	assert_lte(stops, 3, "松手后 3 帧内速度为 0")
	body.step(FRAME, Vector2.UP, solid)
	assert_lt(body.velocity.y, 0.0, "再按从当前位置接着走")
	body.step(FRAME, Vector2.LEFT, solid)
	assert_lt(body.velocity.x, 0.0, "转向当帧生效")
	assert_almost_eq(body.velocity.y, 0.0, 0.0001)


func test_walking_n_cells_takes_n_times_step_seconds() -> void:
	var body: MoveBody = MoveBody.new()
	# 从格的左边缘起步：越过第 N 条格界正好走了 N 格。
	body.place(Vector2i(0, 0), Vector2i(0, 30))
	var solid: Callable = _solid({})
	var crossed: int = 0
	var frames: int = 0
	var cells: int = 6
	while crossed < cells and frames < 1000:
		crossed += body.step(FRAME, Vector2.RIGHT, solid).size()
		frames += 1
	# 起步匀加速 accel_time 秒，比满速起步多花一半加速时间（0.05 秒约 1.5 帧）；再加最多一帧的取整。
	var expected: float = (cells * 0.3 + body.accel_time * 0.5) / FRAME
	assert_almost_eq(float(frames), expected, 1.0, "连走 %d 格约 %d × 0.3 秒" % [cells, cells])


func test_each_boundary_reported_exactly_once_with_mid_cell_stops() -> void:
	var body: MoveBody = MoveBody.new()
	body.place(Vector2i(0, 0))
	var solid: Callable = _solid({})
	var reported: Array[Vector2i] = []
	for burst: int in 6:
		for frame: int in 13:
			reported.append_array(body.step(FRAME, Vector2.RIGHT, solid))
		for frame: int in 8:
			reported.append_array(body.step(FRAME, Vector2.ZERO, solid))
	var expected: int = body.cell().x
	assert_gt(expected, 3, "走了好几格，中途停在格子中间")
	assert_eq(reported.size(), expected, "每条格界恰好报一次，停下再起步不补交也不漏交")
	for crossing: Vector2i in reported:
		assert_eq(crossing, Vector2i.RIGHT)
	# 来回过同一条线：每次越过都报（规则逐格结算），方向相反。
	var back: Array[Vector2i] = []
	body.place(Vector2i(10, 0), Vector2i(57, 30))
	for frame: int in 3:
		back.append_array(body.step(FRAME, Vector2.RIGHT, solid))
	for frame: int in 12:
		back.append_array(body.step(FRAME, Vector2.LEFT, solid))
	assert_eq(back, [Vector2i.RIGHT, Vector2i.LEFT] as Array[Vector2i])


func test_diagonal_crossing_never_reports_through_wall_corner() -> void:
	# (1,0) 是墙：从 (0,0) 斜着往右下走进 (1,1)，必须先报向下、再报向右。
	var walls: Dictionary = {Vector2i(1, 0): true}
	var reported: Array[Vector2i] = []
	MoveBody._record(Vector2i(0, 0), Vector2i(1, 1), _solid(walls), reported)
	assert_eq(reported, [Vector2i.DOWN, Vector2i.RIGHT] as Array[Vector2i])
	reported.clear()
	MoveBody._record(Vector2i(0, 0), Vector2i(1, 1), _solid({}), reported)
	assert_eq(reported, [Vector2i.RIGHT, Vector2i.DOWN] as Array[Vector2i], "都能走时先横后竖")


func test_diagonal_into_wall_slides_along_it() -> void:
	# 第 0 行整行是墙；往右上斜走，顶住墙后沿墙继续往右，不卡住。
	var walls: Dictionary = {}
	for x: int in range(-20, 40):
		walls[Vector2i(x, 0)] = true
	var solid: Callable = _solid(walls)
	var body: MoveBody = MoveBody.new()
	body.place(Vector2i(2, 1))
	var wish: Vector2 = Vector2(1, -1).normalized()
	for frame: int in 60:
		body.step(FRAME, wish, solid)
	assert_gte(body.position.y, 1.0 + body.radius - 0.001, "不穿墙")
	assert_gt(body.position.x, 4.0, "沿墙往右滑")
	assert_almost_eq(body.velocity.y, 0.0, 0.001, "顶墙的分量不再累计")


func test_corner_assist_pushes_into_doorway() -> void:
	# 第 10 列是墙，只在 (10,5) 开一格门洞；主角偏上 0.25 格往右走，被推进门洞穿过去。
	var walls: Dictionary = {}
	for y: int in range(0, 12):
		if y != 5:
			walls[Vector2i(10, y)] = true
	var solid: Callable = _solid(walls)
	var body: MoveBody = MoveBody.new()
	body.place(Vector2i(8, 5), Vector2i(30, 15))
	for frame: int in 90:
		body.step(FRAME, Vector2.RIGHT, solid)
	assert_gt(body.position.x, 11.0, "穿过门洞")
	var far: MoveBody = MoveBody.new()
	far.place(Vector2i(8, 3))
	for frame: int in 90:
		far.step(FRAME, Vector2.RIGHT, solid)
	assert_lt(far.position.x, 10.0, "离门洞两格远时不推，顶在墙上")


func test_path_smoother_straightens_open_ground() -> void:
	var solid: Callable = _solid({})
	var cells: Array[Vector2i] = []
	for x: int in range(1, 6):
		cells.append(Vector2i(x, 0))
	for y: int in range(1, 6):
		cells.append(Vector2i(5, y))
	var points: PackedVector2Array = PathSmoother.smooth(Vector2(0.5, 0.5), cells, 0.3, solid)
	assert_eq(points.size(), 1, "空地上直接斜着走向终点，不走直角折线")
	assert_eq(points[0], Vector2(5.5, 5.5))
	# 中间有墙挡住直线时保留拐点。
	var walls: Dictionary = {}
	for x: int in range(0, 5):
		for y: int in range(1, 6):
			walls[Vector2i(x, y)] = true
	var bent: PackedVector2Array = PathSmoother.smooth(Vector2(0.5, 0.5), cells, 0.3, _solid(walls))
	assert_gt(bent.size(), 1, "绕墙时保留拐点")
	for index: int in range(1, bent.size()):
		assert_true(PathSmoother.clear(bent[index - 1], bent[index], 0.3, _solid(walls)))


func test_follower_reaches_goal_and_retargets() -> void:
	var solid: Callable = _solid({})
	var body: MoveBody = MoveBody.new()
	body.place(Vector2i(0, 0))
	var follower: PathFollower = PathFollower.new()
	follower.set_points(PackedVector2Array([Vector2(4.5, 0.5)]))
	var wish: Vector2 = follower.wish(body.position, body.max_speed * FRAME)
	body.step(FRAME, wish, solid)
	assert_gt(body.position.x, 0.5, "点下当帧起步")
	for frame: int in 30:
		body.step(FRAME, follower.wish(body.position, body.max_speed * FRAME), solid)
	follower.set_points(PackedVector2Array([Vector2(0.5, 3.5)]))
	body.step(FRAME, follower.wish(body.position, body.max_speed * FRAME), solid)
	assert_gt(body.velocity.y, 0.0, "中途再点当帧改道")
	for frame: int in 200:
		body.step(FRAME, follower.wish(body.position, body.max_speed * FRAME), solid)
	assert_false(follower.active(), "走到终点")
	assert_eq(body.cell(), Vector2i(0, 3))
	assert_false(body.moving(), "到点停下")


## 反馈第 2 批（DEC-CITY-RUN-18X）：斜向贴墙跑时切向保持接近满速滑行（不再被墙面法向分量吃掉速度）；
## 垂直顶墙仍正常停步、不穿墙。
func test_diagonal_wall_slide_keeps_full_tangential_speed() -> void:
	var walls: Dictionary = {}
	for x: int in range(-20, 60):
		walls[Vector2i(x, 0)] = true
	var solid: Callable = _solid(walls)
	var body: MoveBody = MoveBody.new()
	body.max_speed = Hd2dCityWalker.RUN_SPEED
	body.accel_time = 0.0
	body.place(Vector2i(2, 1), Vector2i(30, int(body.radius * 60.0) + 1))
	var start_x: float = body.position.x
	var wish: Vector2 = Vector2(1.0, -1.0).normalized()
	for frame: int in 60:
		body.step(FRAME, wish, solid)
	assert_gte(body.position.y, 1.0 + body.radius - 0.001, "不穿墙")
	assert_gt(body.position.x - start_x, body.max_speed * 0.95, "斜向贴墙 1 秒沿墙推进应接近满速（不因法向碰撞被拖慢）")
	assert_almost_eq(body.velocity.x, body.max_speed, 0.05, "切向速度保持满速")
	assert_almost_eq(body.velocity.y, 0.0, 0.001, "法向不滞留")
	# 垂直顶墙：仍正常停住不滑跑。
	var head_on: MoveBody = MoveBody.new()
	head_on.max_speed = Hd2dCityWalker.RUN_SPEED
	head_on.accel_time = 0.0
	head_on.place(Vector2i(2, 1), Vector2i(30, int(body.radius * 60.0) + 1))
	for frame: int in 10:
		head_on.step(FRAME, Vector2.UP, solid)
	assert_almost_eq(head_on.velocity.length(), 0.0, 0.001, "垂直正顶墙仍停步")
