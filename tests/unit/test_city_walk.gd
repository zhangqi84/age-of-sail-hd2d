# 需求：REQ-M05-CITY   验收：ACC-M05-CITY
extends GutTest


static func map_fixture() -> CityMapDef:
	var map: CityMapDef = CityMapDef.new()
	map.tiles.resize(96 * 96)
	map.tiles.fill(0)
	map.collision_meta = [0, 10, 20, 30]
	for building: int in 12:
		map.doors.append(
			{
				"building_id": building,
				"x": 30 if building == 3 else 255,
				"y": 30 if building == 3 else 255
			}
		)
	return map


## ACC-M05-CITY-C03、ACC-M05-CITY-C06
func test_two_foot_thresholds_and_first_door() -> void:
	var map: CityMapDef = map_fixture()
	var offset: int = 11 * 96 + 10
	for sample: Array in [
		[19, 9, false],
		[20, 9, true],
		[0, 10, true],
		[0, 19, true],
		[0, 20, false],
		[0, 29, false],
		[0, 30, true]
	]:
		map.tiles[offset] = sample[0]
		map.tiles[offset + 1] = sample[1]
		var expected: bool = sample[2]
		assert_eq(CityMapRules.is_blocked(map, Vector2i(10, 10)), expected)
	assert_true(CityMapRules.is_blocked(map, Vector2i(95, 10)))
	assert_true(CityMapRules.is_blocked(map, Vector2i(10, 95)))
	assert_eq(CityMapRules.door_at(map, Vector2i(255, 255)), 0)
	assert_eq(CityMapRules.door_at(map, Vector2i(12, 12)), -1)


## ACC-M05-CITY-C07、ACC-M05-CITY-C08、ACC-M05-CITY-C09、ACC-M05-CITY-C10
func test_entry_walk_scroll_slide_tie_and_phase() -> void:
	var map: CityMapDef = map_fixture()
	var state: CityWalkState = CityWalkRules.enter(map, 4099)
	assert_eq(state.camera, Vector2i(18, 17))
	assert_eq(state.relative, Vector2i(12, 14))
	assert_eq(state.position(), Vector2i(30, 31))
	assert_true(CityWalkRules.step(state, 1))
	assert_eq(state.position(), Vector2i(31, 31))
	assert_eq(state.phase, 0x280)
	assert_eq(state.frame, 3, "step传入旧相位，帧索引只翻转一次")
	assert_eq(CityWalkRules.hero_frame(0, 3), 7)
	assert_eq(CityWalkRules.hero_frame(0x280, 3), 6)
	state.relative = Vector2i(18, 14)
	assert_true(CityWalkRules.step(state, 1))
	assert_eq(state.camera.x, 19)
	assert_eq(state.relative.x, 18)
	# 北方被挡，两侧各距离2通路，平手选负side（东），只提交一格。
	state.camera = Vector2i.ZERO
	state.relative = Vector2i(10, 10)
	map.tiles[10 * 96 + 10] = 40
	map.tiles[10 * 96 + 11] = 40
	assert_true(CityWalkRules.step(state, 0))
	assert_eq(state.position(), Vector2i(11, 10))
	map.tiles.fill(40)
	var before: Vector2i = state.position()
	assert_false(CityWalkRules.step(state, 0))
	assert_eq(state.position(), before)
	assert_eq(state.frame, 0 if state.phase == 0 else 1)
	state.relative = Vector2i.ZERO
	assert_false(CityWalkRules.step(state, 0))


## ACC-M05-CITY-C07
func test_actors_stop_before_terrain_and_invalid_entry_rejected() -> void:
	var state: CityWalkState = CityWalkRules.enter(map_fixture(), 0)
	var actor: CityActor = CityActor.new()
	actor.slot = 0
	actor.position = Vector2i(30, 30)
	state.actors = [actor]
	# 进城后把门挪开：门格不算路人占格（DEC-MOVE-CONTINUOUS 附则 1），这里测普通格的原版碰撞。
	state.map.doors[3]["x"] = 40
	assert_false(CityWalkRules.step(state, 0))
	assert_eq(state.position(), Vector2i(30, 31))
	state.map.doors[3]["x"] = 255
	assert_null(CityWalkRules.enter(state.map, 0))


## ACC-M05-CITY-C09
func test_slide_direction_uses_actual_displacement() -> void:
	# 中文BBD6..BBF3：旁路以后以si/di重算方向，不再用按键方向。
	for left: bool in [true, false]:
		var map: CityMapDef = map_fixture()
		var walk: CityWalkState = CityWalkState.new()
		walk.map = map
		walk.relative = Vector2i(10, 10)
		map.tiles[10 * 96 + 10] = 40
		map.tiles[10 * 96 + 11] = 40
		if left:
			map.tiles[10 * 96 + 12] = 40
		assert_true(CityWalkRules.step(walk, 0))
		assert_eq(walk.direction, 3 if left else 1)
		assert_eq(walk.frame, 7 if left else 3)
	var plain: CityWalkState = CityWalkRules.enter(map_fixture(), 0)
	assert_true(CityWalkRules.step(plain, 2))
	assert_eq(plain.direction, 2)
	assert_eq(plain.frame, 5, "无旁路时南向旧相位0仍取帧5，不被实际位移重算多翻转")
	assert_eq(plain.phase, 0x280)
	assert_true(CityWalkRules.step(plain, 2))
	assert_eq(plain.direction, 2)
	assert_eq(plain.frame, 4, "无旁路时下一步南向仍取帧4，维持原先两帧交替")
	assert_eq(plain.phase, 0)
