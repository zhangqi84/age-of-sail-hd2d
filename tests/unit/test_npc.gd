# 需求：REQ-M08-NPC   验收：ACC-M08-NPC
extends GutTest


## ACC-M08-NPC-C25
func test_same_nearest_node_shortcut_checks_source_and_preserves_cache_flags() -> void:
	var graph: NpcGraph = NpcGraph.new()
	graph.nodes = [
		{"x": 100, "y": 100, "neighbors": [65535, 65535, 65535, 65535], "costs": [0, 0, 0, 0]}
	]
	graph.nearest_last = 0
	var fleet: Fleet = Fleet.new()
	fleet.world_x = 100
	fleet.world_y = 100
	fleet.target_x = 101
	fleet.target_y = 100
	fleet.rebuild_route = true
	fleet.route_slot = 2
	fleet.route_nodes = [7, 8, 9, 10]
	fleet.route_filled = [false, true, false, false]
	assert_true(NpcRouteRules.fill(fleet, graph))
	assert_true(fleet.exact_target)
	assert_true(fleet.route_reaches_destination)
	assert_true(fleet.rebuild_route)
	assert_eq(fleet.route_slot, 2)
	assert_eq(fleet.route_nodes, [7, 8, 9, 10])
	assert_eq(fleet.route_filled, [false, true, false, false])
	# 反向边界：终点精确、起点不精确时走普通填缓存，不能直接取目标。
	fleet.world_x = 101
	fleet.target_x = 100
	fleet.exact_target = false
	fleet.route_reaches_destination = false
	assert_true(NpcRouteRules.fill(fleet, graph))
	assert_false(fleet.exact_target)
	assert_false(fleet.rebuild_route)
	assert_true(fleet.route_filled[2])
	assert_eq(fleet.route_nodes[2], 0)


## ACC-M08-NPC-C25
func test_graph_uses_first_discovery_not_shortest_path_and_reverse_tie_order() -> void:
	var graph: NpcGraph = NpcGraph.new()
	graph.nodes = [
		{"x": 100, "y": 100, "neighbors": [1, 2, 65535, 65535], "costs": [10, 1, 0, 0]},
		{"x": 110, "y": 100, "neighbors": [0, 2, 65535, 65535], "costs": [10, 1, 0, 0]},
		{"x": 110, "y": 100, "neighbors": [0, 1, 65535, 65535], "costs": [1, 1, 0, 0]}
	]
	graph.nearest_last = 2
	assert_eq(graph.route(0, 1), [0, 1])  # 源首次入队即止，不通过2改成成本2。
	assert_eq(graph.nearest(Vector2i(110, 100)), 2)
	assert_eq(graph.route(2, 2), [2])


## ACC-M08-NPC-C16
func test_npc_window_is_three_blocks_not_centered_distance() -> void:
	assert_eq(NpcRules.window(Vector2i(720, 1079)), Rect2i(720, 1008, 72, 72))
	assert_eq(NpcRules.window(Vector2i(48, 48)), Rect2i(24, 24, 72, 72))
	assert_true(NpcRules.inside(Vector2i(95, 95), Rect2i(24, 24, 72, 72)))
	assert_false(NpcRules.inside(Vector2i(96, 95), Rect2i(24, 24, 72, 72)))


## ACC-M08-NPC-C27
func test_npc_speed_has_no_player_cargo_or_crew_factors_and_calm_gate() -> void:
	var ship: SailingShip = SailingShip.new()
	ship.coefficient = 10
	ship.power = 30
	ship.nav_level = 5
	ship.seamanship = 75
	ship.tacking = 50
	ship.wind_floor_disabled = true
	assert_eq(NpcRules.ship_speed(ship, 5, 0), 15)
	assert_eq(NpcRules.ship_speed(ship, 5, 4), 7)
	assert_eq(NpcRules.speed([ship], 0, 0, 0, 0, 0), 0)
	assert_eq(NpcRules.speed([ship], 5, 0, 0, 0, 3), 18)
	assert_eq(NpcRules.speed([ship], 5, 0, 0, 4, 3), 12)
	ship.crew = 0
	ship.load = 65535
	assert_eq(NpcRules.ship_speed(ship, 5, 0), 15)


## ACC-M08-NPC-C26
func test_waypoint_compression_turns_once_and_one_step_does_not_extend_turn() -> void:
	var path: Array[Vector2i] = [Vector2i(1, 0), Vector2i(2, 1), Vector2i(3, 2)]
	assert_eq(NpcLocalRoute.compress(Vector2i.ZERO, path, true), Vector2i(2, 1))
	assert_eq(NpcLocalRoute.compress(Vector2i.ZERO, path, false), Vector2i(1, 0))
	path = [Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 1), Vector2i(4, 2), Vector2i(5, 2)]
	assert_eq(NpcLocalRoute.compress(Vector2i.ZERO, path, true), Vector2i(4, 2))


## ACC-M08-NPC-C26
func test_flood_source_is_allowed_before_two_by_two_gate_and_same_point_bug() -> void:
	var tiles: PackedByteArray = []
	tiles.resize(72 * 72)
	tiles[11 * 72 + 11] = 0x34
	var map: WorldMapDef = WorldMapDef.new(72, 72, tiles)
	var area: Rect2i = Rect2i(0, 0, 72, 72)
	var labels: PackedInt32Array = NpcLocalRoute.flood(map, area, Vector2i(10, 10), Vector2i(8, 10))
	assert_false(labels.is_empty())
	assert_eq(labels[10 * 72 + 10], 4)
	assert_eq(NpcLocalRoute.waypoint(map, area, Vector2i(8, 10), Vector2i(8, 10)), Vector2i.ZERO)
	assert_true(NpcLocalRoute.flood(map, area, Vector2i(8, 10), Vector2i(11, 11)).is_empty())


## ACC-M08-NPC-C26
func test_npc_crosses_simulation_window_without_collision_and_keeps_unsigned_fraction() -> void:
	var fleet: Fleet = Fleet.new()
	fleet.world_x = 71
	fleet.world_y = 20
	fleet.fraction_x = 59
	var tiles: PackedByteArray = []
	tiles.resize(100 * 100)
	tiles.fill(0x34)
	var map: WorldMapDef = WorldMapDef.new(100, 100, tiles)
	assert_true(NpcMoveRules.attempt(fleet, map, Rect2i(0, 0, 72, 72), Vector2i(2, 0)))
	assert_eq(fleet.world_x, 73)
	assert_eq(fleet.fraction_x, 1)
	fleet.world_x = 0
	fleet.fraction_x = 0
	assert_true(NpcMoveRules.attempt(fleet, map, Rect2i(0, 0, 72, 72), Vector2i(-2, 0)))
	assert_eq(fleet.world_x, 2158)
	assert_eq(fleet.fraction_x, 58)


## ACC-M08-NPC-C26
func test_far_border_uses_ordered_low_word_interpolation_and_preserves_offset_71() -> void:
	var tiles: PackedByteArray = []
	tiles.resize(300 * 300)
	var map: WorldMapDef = WorldMapDef.new(300, 300, tiles)
	var area: Rect2i = Rect2i(72, 72, 72, 72)
	var target: Vector2i = Vector2i(100, 100)
	var vectors: Array[Vector2i] = [
		Vector2i(30, 100),
		Vector2i(180, 100),
		Vector2i(100, 30),
		Vector2i(100, 180),
		Vector2i(143, 100)
	]
	var expected: Array[Vector2i] = [
		Vector2i(72, 100),
		Vector2i(142, 100),
		Vector2i(100, 72),
		Vector2i(100, 142),
		Vector2i(143, 100)
	]
	for index: int in vectors.size():
		assert_eq(NpcMoveRules.outside_point(vectors[index], target, map, area), expected[index])
	assert_eq(NpcMoveRules.interpolate(858, 900, -900), 15)
	tiles.fill(0x34)
	map = WorldMapDef.new(300, 300, tiles)
	assert_eq(NpcMoveRules.outside_point(Vector2i(30, 100), target, map, area), Vector2i(72, 143))
	assert_eq(NpcMoveRules.outside_point(Vector2i(100, 30), target, map, area), Vector2i(143, 72))
	assert_eq(
		NpcMoveRules.outside_point(
			Vector2i(30, 180), Vector2i(30, 100), map, Rect2i(0, 72, 72, 72)
		),
		Vector2i(0, 142)
	)
	var source: Vector2i = Vector2i(170, 180)
	area = Rect2i(144, 72, 72, 72)
	assert_eq(
		NpcMoveRules.outside_point(source, Vector2i(170, 100), map, area), source, "原异常越窗扫描保守不提交"
	)
	for y: int in [142, 143]:
		for x: int in [147, 148]:
			tiles[y * 300 + x] = 0
	map = WorldMapDef.new(300, 300, tiles)
	assert_eq(NpcMoveRules.outside_point(source, Vector2i(170, 100), map, area), Vector2i(147, 142))
