# 需求：REQ-M05-CITY   验收：ACC-M05-CITY
# 出处：产品差异 DEC-MOVE-CONTINUOUS 附则 1（RC-105、RCW-0050，用户 2026-10-29 选 A）：门格不算路人的占格。路人站在门边、门格落在它
# 站位四周 3×3 里时，主角照样走进门；只免这一格，路人位置、路人更新与随机数取用都不变。
extends GutTest

const DOOR: Vector2i = Vector2i(30, 30)


func _walk() -> CityWalkState:
	var map: CityMapDef = CityMapDef.new()
	map.tiles.resize(96 * 96)
	map.tiles.fill(0)
	map.collision_meta = [0, 10, 20, 30]
	map.doors.append({"building_id": 3, "x": DOOR.x, "y": DOOR.y})
	var walk: CityWalkState = CityWalkRules.enter(map, 0)
	walk.camera = Vector2i(20, 20)
	walk.relative = DOOR - walk.camera + Vector2i.DOWN
	var actor: CityActor = CityActor.new()
	actor.slot = 0
	actor.position = DOOR
	walk.actors = [actor]
	return walk


## ACC-M05-CITY-C11
func test_hero_enters_door_cell_occupied_by_pedestrian() -> void:
	var walk: CityWalkState = _walk()
	assert_ne(CityActorRules.occupied(walk, DOOR), 0, "门格确实被路人 1×1 占据")
	walk.prompt_counter = 10
	assert_true(CityWalkRules.step(walk, CityWalkRules.DIRECTIONS.find(Vector2i.UP)))
	assert_eq(walk.position(), DOOR, "直接走进门格，不旁路")
	assert_eq(walk.prompt_selector, 0, "不出撞人提示")
	assert_eq(CityMapRules.door_at(walk.map, walk.position()), 3)
	assert_eq(walk.actors[0].position, DOOR, "路人仍在原地")


## ACC-M05-CITY-C11
func test_non_door_cell_still_collides_with_pedestrian() -> void:
	var walk: CityWalkState = _walk()
	walk.actors[0].position = DOOR + Vector2i(-1, 0)
	walk.relative += Vector2i.LEFT
	walk.prompt_counter = 10
	assert_false(CityWalkRules.step(walk, CityWalkRules.DIRECTIONS.find(Vector2i.UP)))
	assert_ne(walk.prompt_selector, 0, "门格以外同格仍触发撞人提示")


## ACC-M05-CITY-C13
func test_actor_update_draws_unchanged_after_walking_through() -> void:
	var walked: CityWalkState = _walk()
	CityWalkRules.step(walked, CityWalkRules.DIRECTIONS.find(Vector2i.UP))
	var placed: CityWalkState = _walk()
	placed.relative = DOOR - placed.camera
	var first: GameRng = GameRng.create_main(12345)
	var second: GameRng = GameRng.create_main(12345)
	for tick: int in 20:
		CityActorRules.update(walked, walked.map, first)
		CityActorRules.update(placed, placed.map, second)
		assert_eq(first.seed_state, second.seed_state, "随机数取用次数与顺序不变")
		assert_eq(walked.actors[0].position, placed.actors[0].position, "路人更新照旧")
