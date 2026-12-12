# 需求：REQ-M05-CITY   验收：ACC-M05-CITY
extends GutTest


## ACC-M05-CITY-C11
func test_all_published_city_actor_initial_positions() -> void:
	var path: String = "res://core/rules/city/city_actor_rules.gd"
	assert_true(ResourceLoader.exists(path))
	if not ResourceLoader.exists(path):
		return
	var script: GDScript = load(path)
	var oracle: Dictionary = JSON.parse_string(
		PackFiles.read_text("res://tests/oracles/city/actors.json")
	)
	for city: Dictionary in oracle["cities"]:
		var map: CityMapDef = CityMapDef.new()
		var doors: Array = city["doors"]
		map.doors.assign(doors)
		var actors: Array = script.call("initial_actors", map, false)
		assert_eq(actors.size(), 8)
		for expected: Dictionary in city["actors"]:
			var slot: int = expected["slot"]
			var actor: RefCounted = actors[slot]
			var position: Vector2i = actor.get("position")
			var x: int = expected["x"]
			var y: int = expected["y"]
			assert_eq(position, Vector2i(x, y))
			var kind: int = actor.get("direction") if slot < 4 else actor.get("type")
			var expected_kind: int = expected["type_or_direction"]
			assert_eq(kind, expected_kind)


## ACC-M05-CITY-C12
func test_special_actor_four_gates_and_exact_harbor_offsets() -> void:
	var map: CityMapDef = fixture()
	var relations: Array[bool] = [false, true, false, false, false, false, false]
	var pos: Vector2i = Vector2i(30, 31)
	assert_true(CityActorRules.hostile_at_harbor(map, pos, 12, 5, 1, relations))
	assert_true(CityActorRules.hostile_at_harbor(map, pos, 59, 5, 1, relations))
	assert_false(CityActorRules.hostile_at_harbor(map, pos, 11, 5, 1, relations))
	assert_false(CityActorRules.hostile_at_harbor(map, pos, 60, 5, 1, relations))
	assert_false(CityActorRules.hostile_at_harbor(map, pos, 12, 6, 1, relations))
	assert_false(CityActorRules.hostile_at_harbor(map, pos, 12, 5, 0, relations))
	assert_false(CityActorRules.hostile_at_harbor(map, pos + Vector2i.RIGHT, 12, 5, 1, relations))
	var normal: Array[CityActor] = CityActorRules.initial_actors(map)
	var special: Array[CityActor] = CityActorRules.initial_actors(map, true)
	assert_eq(special[4].position, Vector2i(28, 32))
	assert_eq(special[5].position, Vector2i(30, 33))
	assert_eq(special[6].position, Vector2i(32, 32))
	assert_eq(normal[6].position, Vector2i(255, 255))
	for slot: int in range(4, 7):
		assert_eq(special[slot].selector(), 7)
	assert_eq(special[7].position, normal[7].position)
	assert_eq(special[7].type, 3)


## ACC-M05-CITY-C13
func test_night_reinitializes_without_draws_fixed_only_draws_in_view() -> void:
	var walk: CityWalkState = CityWalkRules.enter(fixture(), 0)
	walk.actors = CityActorRules.initial_actors(walk.map)
	walk.actors[0].position = Vector2i(9, 9)
	walk.daylight = false
	var rng: TestSequenceRng = TestSequenceRng.new([])
	CityActorRules.update(walk, walk.map, rng)
	assert_eq(rng.bounds.size(), 0)
	assert_eq(walk.actors[0].position, Vector2i(18, 21))
	walk.daylight = true
	# 仅slot4可见；所有NPC抽R10=1/R3=1，位置不变且无占位冲突。
	walk.camera = Vector2i(10, 10)
	walk.relative = Vector2i(1, 1)
	walk.actors[4].position = Vector2i(15, 15)
	walk.actors[5].position = Vector2i(80, 80)
	walk.actors[7].position = Vector2i(80, 70)
	rng = TestSequenceRng.new([1, 1, 1, 1, 1, 1, 1, 1, 1])
	CityActorRules.update(walk, walk.map, rng)
	assert_eq(rng.bounds, [2, 10, 3, 10, 3, 10, 3, 10, 3])
	assert_eq(walk.actors[4].frame, 17)


## ACC-M05-CITY-C13
func test_actor_sequential_occupancy_rejection_direction_and_frame() -> void:
	var walk: CityWalkState = CityWalkRules.enter(fixture(), 0)
	walk.camera = Vector2i.ZERO
	walk.relative = Vector2i(20, 20)
	var first: CityActor = CityActor.new()
	first.slot = 0
	first.position = Vector2i(10, 10)
	first.direction = 1
	var second: CityActor = CityActor.new()
	second.slot = 1
	second.position = Vector2i(13, 10)
	second.direction = 3
	walk.actors = [first, second]
	var rng: TestSequenceRng = TestSequenceRng.new([1, 0, 1, 0, 2])
	CityActorRules.update(walk, walk.map, rng)
	assert_eq(first.position, Vector2i(11, 10))
	assert_eq(second.position, Vector2i(13, 10), "later NPC sees first committed position")
	assert_eq(second.direction, 0)
	assert_eq(second.frame, 14, "frame uses candidate west, before rejection turn north")
	assert_eq(rng.bounds, [10, 3, 10, 3, 3])


## ACC-M05-CITY-C14
func test_prompt_counter_ten_exits_before_terrain_nine_advances_without_prompt() -> void:
	var walk: CityWalkState = CityWalkRules.enter(fixture(), 0)
	var actor: CityActor = CityActor.new()
	actor.slot = 0
	actor.position = Vector2i(30, 29)
	walk.actors = [actor]
	# 进城后把门挪开：门格不算路人占格（DEC-MOVE-CONTINUOUS 附则 1），这里测普通格的原版碰撞。
	walk.map.doors[3]["x"] = 40
	walk.map.tiles.fill(40)
	walk.direction = 2
	walk.frame = 5
	walk.phase = 0
	assert_false(CityWalkRules.step(walk, 0))
	assert_eq(walk.direction, 2)
	assert_eq(walk.frame, 5)
	assert_eq(walk.phase, 0, "中文B959直跳BC61，提示不进入B2E0翻相位")
	assert_eq(walk.prompt_selector, 1)
	assert_eq(walk.prompt_slot, 0, "RC-072：记下触发提示的人物槽号")
	assert_eq(walk.prompt_counter, 0)
	assert_eq(walk.position(), Vector2i(30, 31))
	walk.prompt_counter = 9
	assert_false(CityWalkRules.step(walk, 0))
	assert_eq(walk.prompt_selector, 0)
	assert_eq(walk.prompt_slot, -1, "没有提示时清掉说话人")
	assert_eq(walk.prompt_counter, 10)
	assert_eq(walk.phase, CityWalkRules.PHASE_BIT, "9次门继续碰撞绘制尾部")
	walk.map.tiles.fill(0)
	walk.prompt_counter = 9
	assert_true(CityWalkRules.step(walk, 0))
	assert_eq(walk.position(), Vector2i(31, 31), "actor collision follows same side-distance path")
	walk.actors.clear()
	walk.prompt_counter = 9
	CityWalkRules.step(walk, 0)
	assert_eq(walk.prompt_counter, 10, "empty-selector also increments")


## ACC-M05-CITY-C14
func test_actor_blocks_only_east_side_so_hero_slides_west() -> void:
	var walk: CityWalkState = CityWalkRules.enter(fixture(), 0)
	walk.camera = Vector2i.ZERO
	walk.relative = Vector2i(10, 10)
	walk.prompt_counter = 9
	# 北方两格地形使两边原本等距；人物只占东侧，不触发正前方提示。
	walk.map.tiles[10 * 96 + 10] = 40
	walk.map.tiles[10 * 96 + 11] = 40
	var actor: CityActor = CityActor.new()
	actor.position = Vector2i(12, 10)
	actor.slot = 0
	walk.actors = [actor]
	assert_true(CityWalkRules.step(walk, 0))
	assert_eq(walk.position(), Vector2i(9, 10), "BA01/BAB4侧格人物应放弃该侧")


## ACC-M05-CITY-C14
func test_ahead_actor_continues_search_but_ahead_outside_city_abandons_side() -> void:
	var walk: CityWalkState = CityWalkRules.enter(fixture(), 0)
	var actor: CityActor = CityActor.new()
	actor.slot = 0
	actor.position = Vector2i(11, 8)
	walk.actors = [actor]
	# 前格(11,9)命中，侧格(11,10)不命中；搜到d=3才绕开人物。
	assert_eq(CityWalkRules._distance(walk, Vector2i(10, 10), Vector2i.UP, Vector2i.RIGHT), 3)
	walk.actors.clear()
	assert_eq(
		CityWalkRules._distance(walk, Vector2i(94, 10), Vector2i.RIGHT, Vector2i.UP),
		CityWalkRules.SEARCH_LIMIT
	)


func fixture() -> CityMapDef:
	var map: CityMapDef = CityMapDef.new()
	map.tiles.resize(96 * 96)
	map.tiles.fill(0)
	map.collision_meta = [0, 10, 20, 30]
	for id: int in 12:
		map.doors.append({"building_id": id, "x": 20 + id * 10, "y": 20})
	map.doors[3]["x"] = 30
	map.doors[3]["y"] = 30
	return map


## 缺口 #12：中文2FD9:8993 敌港守卫夜间撤回门边，4..7 号与常规布置一致。
func test_withdraw_harbor_guards_restores_regular_door_posts() -> void:
	var map: CityMapDef = fixture()
	var normal: Array[CityActor] = CityActorRules.initial_actors(map)
	var actors: Array[CityActor] = CityActorRules.initial_actors(map, true)
	actors[0].position = Vector2i(1, 1)
	CityActorRules.withdraw_harbor_guards(map, actors)
	for slot: int in range(4, 8):
		assert_eq(actors[slot].position, normal[slot].position, "槽 %d" % slot)
		assert_eq(actors[slot].type, normal[slot].type)
		assert_eq(actors[slot].frame, normal[slot].frame)
	assert_eq(actors[0].position, Vector2i(1, 1), "0..3 号不动")
