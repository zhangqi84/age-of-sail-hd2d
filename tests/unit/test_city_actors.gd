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
	assert_eq(walk.actors[0].position, Vector2i(17, 21), "夜间零随机重置并清离门前 2 格")
	assert_gt(
		CityActorRules.nearest_door_distance(walk.map, walk.actors[0].position),
		CityActorRules.DOOR_KEEP_OUT_RADIUS
	)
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
	second.position = Vector2i(12, 10)
	second.direction = 3
	walk.actors = [first, second]
	var rng: TestSequenceRng = TestSequenceRng.new([1, 0, 1, 0, 2])
	CityActorRules.update(walk, walk.map, rng)
	assert_eq(first.position, Vector2i(11, 10))
	assert_eq(second.position, Vector2i(12, 10), "later NPC sees first committed position (1x1)")
	assert_eq(second.direction, 0)
	assert_eq(second.frame, 15, "frame uses candidate west, before rejection turn north")
	assert_eq(rng.bounds, [10, 3, 10, 3, 3])


## ACC-M05-CITY-C14
func test_prompt_counter_ten_exits_before_terrain_nine_advances_without_prompt() -> void:
	var walk: CityWalkState = CityWalkRules.enter(fixture(), 0)
	var actor: CityActor = CityActor.new()
	actor.slot = 0
	actor.position = Vector2i(30, 30)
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
	actor.position = Vector2i(11, 9)
	walk.actors = [actor]
	# 1×1 精格碰撞：前格(11,9)命中，侧格(11,10)不命中；搜到d=2即绕开人物。
	assert_eq(CityWalkRules._distance(walk, Vector2i(10, 10), Vector2i.UP, Vector2i.RIGHT), 2)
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


## DEC-CITY-ACTOR-1X1-DOOR-CLEARANCE：NPC 碰撞体由 3×3 缩为 1×1，邻格不拦人，同格照常命中。
func test_actor_collision_is_1x1_not_3x3() -> void:
	var walk: CityWalkState = CityWalkRules.enter(fixture(), 0)
	walk.daylight = true
	var actor: CityActor = CityActor.new()
	actor.slot = 0
	actor.position = Vector2i(15, 15)
	walk.actors = [actor]
	assert_ne(CityActorRules.occupied(walk, Vector2i(15, 15)), 0, "同格命中")
	for dy: int in [-1, 0, 1]:
		for dx: int in [-1, 0, 1]:
			if dx == 0 and dy == 0:
				continue
			assert_eq(
				CityActorRules.occupied(walk, Vector2i(15 + dx, 15 + dy)),
				0,
				"1×1 碰撞：周围邻格 (%d,%d) 不占格" % [15 + dx, 15 + dy]
			)


## DEC-CITY-ACTOR-1X1-DOOR-CLEARANCE：进城清门区把 0..3 号漫步路人挪出所有有效门 2 格外，
## 4..7 号站位人物与补给港 (0,0) 占位路人保持不动。
func test_clear_door_zones_evacuates_walkers_only_and_skips_placeholder() -> void:
	var map: CityMapDef = fixture()
	var actors: Array[CityActor] = CityActorRules.initial_actors(map)
	var before_stand: Array[Vector2i] = []
	for slot: int in range(4, 8):
		before_stand.append(actors[slot].position)
	var hero: Vector2i = Vector2i(30, 31)
	CityActorRules.clear_door_zones(map, actors, hero)
	for slot: int in 4:
		var pos: Vector2i = actors[slot].position
		assert_gt(
			CityActorRules.nearest_door_distance(map, pos),
			CityActorRules.DOOR_KEEP_OUT_RADIUS,
			"槽 %d 挪到所有建筑门 2 格之外：%s" % [slot, pos]
		)
		assert_false(CityMapRules.is_blocked(map, pos), "槽 %d 落在可走空地" % slot)
		assert_ne(pos, hero, "不覆盖主角")
	for slot: int in range(4, 8):
		assert_eq(actors[slot].position, before_stand[slot - 4], "站位人物槽 %d 不动" % slot)
	# 补给港 (0,0) 占位门：跟着占位门站在左上角的路人不动（RC-254 仍可过滤隐藏）。
	var supply: CityMapDef = CityMapDef.new()
	supply.tiles.resize(96 * 96)
	supply.tiles.fill(0)
	supply.collision_meta = [0, 10, 20, 30]
	supply.doors = [
		{"building_id": 0, "x": 0, "y": 0},
		{"building_id": 1, "x": 0, "y": 0},
		{"building_id": 2, "x": 0, "y": 0},
		{"building_id": 3, "x": 40, "y": 40},
		{"building_id": 4, "x": 0, "y": 0}
	]
	var supply_actors: Array[CityActor] = CityActorRules.initial_actors(supply)
	var slot2_before: Vector2i = supply_actors[2].position
	CityActorRules.clear_door_zones(supply, supply_actors, Vector2i(40, 41))
	assert_eq(supply_actors[2].position, slot2_before, "补给港 (0,0) 占位路人不乱挪")


## DEC-CITY-ACTOR-1X1-DOOR-CLEARANCE：漫步路人禁止走入有效门 2 格内；已在禁区内时只许严格往外走出。
func test_update_forbids_entering_door_zone_and_allows_outward_escape() -> void:
	var walk: CityWalkState = CityWalkRules.enter(fixture(), 0)
	walk.daylight = true
	walk.camera = Vector2i(20, 20)
	walk.relative = Vector2i(0, 0)
	# 门 3 在 (30, 30)：从 (30, 33)（距门 3 格）往北迈到 (30, 32)（距门 2 格）应被拒并转向。
	var outside: CityActor = CityActor.new()
	outside.slot = 0
	outside.position = Vector2i(30, 33)
	outside.direction = 0
	walk.actors = [outside]
	CityActorRules.update(walk, walk.map, TestSequenceRng.new([1, 0, 2]))
	assert_eq(outside.position, Vector2i(30, 33), "禁止从外围迈入门前 2 格禁区")
	assert_ne(outside.direction, 0, "被拒后转向")
	# 已在门前 1 格 (30, 31)：往东迈到 (31, 31) 仍为距门 1 格应被拒；往南迈到 (30, 32) 严格远离应放行。
	var inside: CityActor = CityActor.new()
	inside.slot = 1
	inside.position = Vector2i(30, 31)
	inside.direction = 1
	walk.actors = [inside]
	CityActorRules.update(walk, walk.map, TestSequenceRng.new([1, 0, 2]))
	assert_eq(inside.position, Vector2i(30, 31), "禁区内不能平走滞留")
	inside.direction = 2
	CityActorRules.update(walk, walk.map, TestSequenceRng.new([1, 0]))
	assert_eq(inside.position, Vector2i(30, 32), "禁区内允许严格往外走离门口")


## 夜间连续空闲拍稳定性：进城清门后在夜间连跑多拍 update，零随机且所有可见人物原地稳定，不瞬移回门口。
func test_night_update_keeps_cleared_positions_stable_across_idle_ticks() -> void:
	var map: CityMapDef = fixture()
	var walk: CityWalkState = CityWalkRules.enter(map, 0)
	walk.daylight = false
	walk.actors = CityActorRules.initial_actors(map)
	CityActorRules.clear_door_zones(map, walk.actors, walk.position())
	var initial_positions: Array[Vector2i] = []
	for actor: CityActor in walk.actors:
		initial_positions.append(actor.position)
	for tick: int in 5:
		var rng: TestSequenceRng = TestSequenceRng.new([])
		CityActorRules.update(walk, map, rng)
		assert_eq(rng.bounds.size(), 0, "第 %d 夜间拍零随机" % tick)
		for slot: int in walk.actors.size():
			assert_eq(
				walk.actors[slot].position,
				initial_positions[slot],
				"第 %d 夜间拍槽 %d 原地稳定不跳回门口" % [tick, slot]
			)
		for slot: int in 4:
			assert_gt(
				CityActorRules.nearest_door_distance(map, walk.actors[slot].position),
				CityActorRules.DOOR_KEEP_OUT_RADIUS
			)


## 城内读档避让：clear_hero_overlap 只把与主角同格的漫步路人挪到可走非门区空地，站位 NPC 不动、零随机。
func test_clear_hero_overlap_moves_only_colliding_walker() -> void:
	var map: CityMapDef = fixture()
	var actors: Array[CityActor] = CityActorRules.initial_actors(map)
	CityActorRules.clear_door_zones(map, actors, Vector2i(30, 31))
	var overlap_cell: Vector2i = actors[2].position
	var stand_before: Array[Vector2i] = []
	for slot: int in range(4, 8):
		stand_before.append(actors[slot].position)
	CityActorRules.clear_hero_overlap(map, actors, overlap_cell)
	assert_ne(actors[2].position, overlap_cell, "与主角同格的 2 号漫步路人确定性挪开")
	assert_false(CityMapRules.is_blocked(map, actors[2].position), "落点可通行")
	assert_gt(
		CityActorRules.nearest_door_distance(map, actors[2].position),
		CityActorRules.DOOR_KEEP_OUT_RADIUS,
		"落点仍在门前 2 格外"
	)
	for slot: int in range(4, 8):
		assert_eq(actors[slot].position, stand_before[slot - 4], "站位 NPC 槽 %d 不动" % slot)


## 夜间走动与昼夜切换：夜间首次清门就位后，主角反复踏入并离开路人所在格时不触发瞬移往返且零随机；
## 再次转昼后恢复白昼状态并能在次夜重新归位。
func test_night_walk_across_cleared_walker_does_not_teleport_and_resets_next_night() -> void:
	var map: CityMapDef = fixture()
	var walk: CityWalkState = CityWalkRules.enter(map, 0)
	walk.daylight = false
	walk.actors = CityActorRules.initial_actors(map)
	CityActorRules.clear_door_zones(map, walk.actors, walk.position())
	walk.night_actors_settled = true
	var spot: Vector2i = walk.actors[2].position
	var expected: Array[Vector2i] = []
	for actor: CityActor in walk.actors:
		expected.append(actor.position)
	# 模拟主角走入 2 号路人格再退回，连续多拍夜间 update 均不跳位、零随机。
	for hero_pos: Vector2i in [spot + Vector2i.UP, spot, spot + Vector2i.UP, spot]:
		walk.relative = hero_pos - walk.camera
		var rng: TestSequenceRng = TestSequenceRng.new([])
		CityActorRules.update(walk, map, rng)
		assert_eq(rng.bounds.size(), 0, "夜间步进零随机")
		for slot: int in walk.actors.size():
			assert_eq(
				walk.actors[slot].position, expected[slot], "主角到 %s 时槽 %d 不瞬移" % [hero_pos, slot]
			)
	# 转昼后清掉 night_actors_settled；白昼漫步偏移后，次夜首拍零随机重新归位到清门初态。
	walk.daylight = true
	walk.relative = Vector2i(30, 31) - walk.camera
	CityActorRules.update(walk, map, TestSequenceRng.new([1, 1, 1, 1, 1, 1, 1, 1, 1]))
	assert_false(walk.night_actors_settled, "转昼后清除夜间就位标记")
	walk.actors[0].position = Vector2i(9, 9)
	walk.daylight = false
	var next_night_rng: TestSequenceRng = TestSequenceRng.new([])
	CityActorRules.update(walk, map, next_night_rng)
	assert_eq(next_night_rng.bounds.size(), 0, "次夜重置零随机")
	assert_true(walk.night_actors_settled)
	assert_eq(walk.actors[0].position, Vector2i(17, 21), "次夜首拍重新归位到清门位置")
