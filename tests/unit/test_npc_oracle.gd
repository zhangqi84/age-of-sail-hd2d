# 需求：REQ-M08-NPC   验收：ACC-M08-NPC
extends GutTest


## ACC-M08-NPC-C25
func test_all_ten_thousand_research_routes_match_loaded_chinese_graph() -> void:
	var root: String = OS.get_environment("NEWKOUKAI2_DATA")
	if root.is_empty():
		pending("需本机生成数据，不提交原件图表")
		return
	var document: Dictionary = JSON.parse_string(
		PackFiles.read_text(root.path_join("tables/world.json"))
	)
	var graph: NpcGraph = NpcGraph.parse(document.get("npc"))
	assert_not_null(graph)
	if graph == null:
		return
	var oracle: Dictionary = JSON.parse_string(
		PackFiles.read_text("res://tests/oracles/world/npc-routes.json")
	)
	var endpoints: Array = oracle.endpoints
	var hashing: HashingContext = HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	for first: int in endpoints.size():
		for last: int in endpoints.size():
			var start: int = endpoints[first]
			var end: int = endpoints[last]
			var nodes: PackedStringArray = []
			for node: int in graph.route(start, end):
				nodes.append(str(node))
			hashing.update(("%d:%d:%s\n" % [first, last, ",".join(nodes)]).to_utf8_buffer())
	var expected: String = oracle.paths_sha256
	assert_eq(hashing.finish().hex_encode(), expected)


## ACC-M08-NPC-C25
func test_four_slot_cache_does_not_advance_cursor_while_filling_and_retains_exact_target() -> void:
	var graph: NpcGraph = NpcGraph.new()
	for i: int in 6:
		graph.nodes.append(
			{
				"x": i * 10,
				"y": 0,
				"neighbors": [i - 1 if i > 0 else 65535, i + 1 if i < 5 else 65535, 65535, 65535],
				"costs": [1, 1, 0, 0]
			}
		)
	graph.nearest_last = 5
	var fleet: Fleet = Fleet.new()
	fleet.target_x = 50
	fleet.route_nodes = [0, 0, 0, 0]
	fleet.route_filled = [false, false, false, false]
	fleet.route_slot = 2
	fleet.rebuild_route = true
	assert_true(NpcRouteRules.fill(fleet, graph))
	assert_eq(fleet.route_slot, 2)
	assert_eq(fleet.route_nodes, [3, 4, 1, 2])
	assert_false(fleet.route_reaches_destination)
	assert_false(fleet.rebuild_route)
