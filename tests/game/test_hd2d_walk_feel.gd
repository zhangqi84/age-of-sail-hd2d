# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：行走专项 B1（用户 2026-11-10：“人物精灵走动的效果太差”；local/plan-2026-11-10-整体改进规划.md 二 B）。
# 换帧频率上限、步幅倍数、上下起伏与等分帧（Hd2dCharacter）；斜走朝向滞回（Hd2dCityWalker）；
# 路人起停缓动、落后加速追上不瞬移（Hd2dCityStroll）。
extends GutTest

const DT: float = 1.0 / 60.0


func after_each() -> void:
	Hd2dCharacter.walk_cycle_cap_hz = 1.6
	Hd2dCharacter.walk_stride_scale = 1.0
	Hd2dCharacter.walk_bob_px = 1
	Hd2dCharacter.walk_even_frames = true
	Hd2dCityWalker.facing_hysteresis = 1.5
	Hd2dCityStroll.smooth = true


## 缺省为用户选定的方案丙（2026-11-10）。
func test_defaults_are_scheme_bing() -> void:
	assert_almost_eq(Hd2dCharacter.walk_cycle_cap_hz, 1.6, 0.0001)
	assert_eq(Hd2dCharacter.walk_stride_scale, 1.0)
	assert_eq(Hd2dCharacter.walk_bob_px, 1)
	assert_true(Hd2dCharacter.walk_even_frames)
	assert_almost_eq(Hd2dCityWalker.facing_hysteresis, 1.5, 0.0001)
	assert_true(Hd2dCityStroll.smooth)


func _character() -> Hd2dCharacter:
	var made: Hd2dCharacter = Hd2dCharacter.new()
	made.setup(null, "", null)
	made.play(Hd2dSpriteAnimator.WALK, &"right")
	return made


## 设了上限时一帧最多推进 上限 × 每循环像素 × 秒；没给秒数（逐格补间等旧调用）时不限。
func test_cycle_cap_limits_animation_distance_per_second() -> void:
	Hd2dCharacter.walk_cycle_cap_hz = 1.6
	var sprite: Hd2dCharacter = _character()
	var per_cycle: float = sprite.animator.distance_per_cycle_px
	sprite.advance(1000.0, DT)
	assert_almost_eq(sprite.animator.distance_px, 1.6 * per_cycle * DT, 0.0001)
	sprite.advance(1.0, DT)
	assert_almost_eq(sprite.animator.distance_px, 1.6 * per_cycle * DT + 1.0, 0.0001, "慢于上限不限")
	sprite.advance(500.0)
	assert_almost_eq(sprite.animator.distance_px, 1.6 * per_cycle * DT + 501.0, 0.0001)
	sprite.free()


func test_no_cap_when_zero() -> void:
	Hd2dCharacter.walk_cycle_cap_hz = 0.0
	var sprite: Hd2dCharacter = _character()
	sprite.advance(1000.0, DT)
	assert_almost_eq(sprite.animator.distance_px, 1000.0, 0.0001)
	sprite.free()


## 正斜向保持先前的朝向，不来回翻面；另一轴明显更快或原朝向轴不再前进时才换。
func test_diagonal_facing_keeps_previous_axis() -> void:
	Hd2dCityWalker.facing_hysteresis = 1.5
	var walker: Hd2dCityWalker = Hd2dCityWalker.new()
	var up: int = CityWalkRules.DIRECTIONS.find(Vector2i(0, -1))
	var right: int = CityWalkRules.DIRECTIONS.find(Vector2i(1, 0))
	walker.body.velocity = Vector2(0.0, -3.0)
	assert_eq(walker.facing(), up)
	walker.body.velocity = Vector2(2.4, -2.3)
	assert_eq(walker.facing(), up, "斜走略偏右仍朝上")
	walker.body.velocity = Vector2(2.3, -2.4)
	assert_eq(walker.facing(), up)
	walker.body.velocity = Vector2(3.0, -1.0)
	assert_eq(walker.facing(), right, "右明显更快才换")
	walker.body.velocity = Vector2(2.3, -2.4)
	assert_eq(walker.facing(), right, "换过之后同样保持")
	walker.body.velocity = Vector2(0.0, 3.0)
	assert_eq(walker.facing(), CityWalkRules.DIRECTIONS.find(Vector2i(0, 1)), "掉头立刻换")


func test_diagonal_facing_without_hysteresis_follows_major_axis() -> void:
	Hd2dCityWalker.facing_hysteresis = 0.0
	var walker: Hd2dCityWalker = Hd2dCityWalker.new()
	walker.body.velocity = Vector2(0.0, -3.0)
	walker.facing()
	walker.body.velocity = Vector2(2.4, -2.3)
	assert_eq(walker.facing(), CityWalkRules.DIRECTIONS.find(Vector2i(1, 0)))


## 路人落后很多格（队列超过 CATCHUP_AFTER）时加速追上，不瞬移；起步从慢到快，走到队尾刹停在最后一格。
func test_stroll_catches_up_without_teleport() -> void:
	Hd2dCityStroll.smooth = true
	var sprite: Hd2dCharacter = _character()
	var stroll: Hd2dCityStroll = Hd2dCityStroll.new(sprite)
	for x: int in range(1, 9):
		stroll.push(Vector3(x, 0, 0), &"right")
	var walk: float = 1.0 / Hd2dCityStroll.CELL_S
	var fastest: float = walk * Hd2dCityStroll.CATCHUP_MAX
	var snap: Callable = func(point: Vector3) -> Vector3: return point
	var last: Vector3 = stroll.position
	var first: float = -1.0
	var frames: int = 0
	while stroll.walking() and frames < 600:
		stroll.advance(DT, 1.0, 0.0, snap)
		var moved: float = last.distance_to(stroll.position)
		if first < 0.0:
			first = moved
		assert_lt(moved, fastest * DT + 0.0001, "一帧不超过追赶上限")
		last = stroll.position
		frames += 1
	assert_eq(stroll.aligned, 0, "不瞬移")
	assert_almost_eq(stroll.position.x, 8.0, 0.0001, "停在最后一格")
	assert_lt(first, walk * DT, "起步先慢")
	assert_lt(frames, roundi(8.0 / walk / DT), "落后时比散步快")
	sprite.free()


## 队列不超过 CATCHUP_AFTER 格时一律按散步速度走，不加速（用户 2026-11-26 定路人 1.67 米/秒）。
func test_stroll_keeps_walk_pace_while_queue_is_short() -> void:
	Hd2dCityStroll.smooth = true
	var sprite: Hd2dCharacter = _character()
	var stroll: Hd2dCityStroll = Hd2dCityStroll.new(sprite)
	for x: int in range(1, Hd2dCityStroll.CATCHUP_AFTER + 1):
		stroll.push(Vector3(x, 0, 0), &"right")
	var walk: float = 1.0 / Hd2dCityStroll.CELL_S
	var snap: Callable = func(point: Vector3) -> Vector3: return point
	var last: Vector3 = stroll.position
	var fastest: float = 0.0
	var frames: int = 0
	while stroll.walking() and frames < 600:
		stroll.advance(DT, 1.0, 0.0, snap)
		fastest = maxf(fastest, last.distance_to(stroll.position) / DT)
		last = stroll.position
		frames += 1
	assert_almost_eq(fastest, walk, 0.001, "队列不超过 CATCHUP_AFTER 格：到过散步速度，但不超过")
	assert_almost_eq(stroll.position.x, float(Hd2dCityStroll.CATCHUP_AFTER), 0.0001)
	sprite.free()


func test_stroll_without_smooth_aligns_when_far_behind() -> void:
	Hd2dCityStroll.smooth = false
	var sprite: Hd2dCharacter = _character()
	var stroll: Hd2dCityStroll = Hd2dCityStroll.new(sprite)
	for x: int in range(1, 9):
		stroll.push(Vector3(x, 0, 0), &"right")
	assert_eq(stroll.aligned, 8 - Hd2dCityStroll.BACKLOG)
	sprite.free()
