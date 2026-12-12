# 需求：REQ-M05-NAV   验收：ACC-M05-NAV
extends GutTest


func graph() -> NpcGraph:
	var g: NpcGraph = NpcGraph.new()
	g.nearest_last = 2
	g.nodes = [
		{"x": 10, "y": 10, "neighbors": [1, 65535, 65535, 65535], "costs": [1, 0, 0, 0]},
		{"x": 20, "y": 10, "neighbors": [0, 2, 65535, 65535], "costs": [1, 1, 0, 0]},
		{"x": 30, "y": 10, "neighbors": [1, 65535, 65535, 65535], "costs": [1, 0, 0, 0]}
	]
	return g


## ACC-M05-NAV-C11
func test_charted_filter_preserves_npc_route_and_does_not_reject_destination() -> void:
	var g: NpcGraph = graph()
	var known: Array[bool] = [true, true, false]
	var player_graph: NpcGraph = AutoPilotRules.player_graph(g, known)
	assert_eq(g.route(0, 2), [0, 1, 2])
	assert_eq(player_graph.route(0, 2), [0, 1, 2])
	known[1] = false
	player_graph = AutoPilotRules.player_graph(g, known)
	assert_eq(player_graph.route(0, 2), [])
	assert_eq(g.route(0, 2), [0, 1, 2])


## ACC-M05-NAV-C12
func test_whole_target_write_cancel_free_stop_and_heading_priority() -> void:
	var fleet: Fleet = GameState.from_dict(SyntheticData.state_dict()).player_fleet()
	var control: VoyageControl = VoyageControl.new()
	fleet.route_view_preserved = true
	fleet.route_filled.fill(true)
	fleet.route_reserved_a = true
	fleet.waypoint_active = true
	AutoPilotRules.select_target(fleet, control, Vector2i(30, 10), false)
	assert_false(fleet.route_view_preserved)
	assert_false(fleet.route_filled.has(true))
	assert_false(fleet.waypoint_active)
	assert_true(fleet.rebuild_route)
	assert_false(fleet.exact_target)
	assert_true(control.auto_navigation)
	assert_false(control.anchored)
	assert_eq(fleet.objective, 0)
	AutoPilotRules.select_target(fleet, control, Vector2i(10, 30), true)
	assert_true(fleet.exact_target)
	fleet.world_x = 10
	fleet.world_y = 10
	fleet.reset_step = true
	assert_eq(AutoPilotRules.heading(fleet, graph()), 4)
	assert_eq(fleet.step_error, -20, "Y major uses zero X seed, then minor decision")
	AutoPilotRules.stop(fleet, control)
	assert_eq(fleet.heading, 0, "wrapper returns 8 without overwriting stored heading")
	assert_false(control.auto_navigation)


## ACC-M05-NAV-C14
func test_player_no_local_route_stops_instead_of_raw_npc_waypoint() -> void:
	var fleet: Fleet = GameState.from_dict(SyntheticData.state_dict()).player_fleet()
	var control: VoyageControl = VoyageControl.new()
	fleet.world_x = 10
	fleet.world_y = 10
	AutoPilotRules.select_target(fleet, control, Vector2i(30, 10), true)
	var tiles: PackedByteArray = []
	tiles.resize(10000)
	tiles.fill(0x34)
	var map: WorldMapDef = WorldMapDef.new(100, 100, tiles)
	assert_false(AutoPilotRules.prepare(fleet, control, graph(), map))
	assert_false(control.auto_navigation)
	assert_eq(fleet.heading, 0, "wrapper returns 8 without overwriting stored heading")


## ACC-M05-NAV-C13
func test_part_edge_all_source_boundaries_against_transcribed_formula_vectors() -> void:
	var oracle: Dictionary = JSON.parse_string(
		PackFiles.read_text("res://tests/oracles/navigation/auto.json")
	)
	for row: Dictionary in oracle["cases"]:
		var a: Array = row["source"]
		var b: Array = row["target"]
		var c: Array = row["expected"]
		var ax: int = a[0]
		var ay: int = a[1]
		var bx: int = b[0]
		var by: int = b[1]
		var cx: int = c[0]
		var cy: int = c[1]
		assert_eq(
			AutoPilotRules.part_edge(Vector2i(ax, ay), Vector2i(bx, by)).target, Vector2i(cx, cy)
		)


## ACC-M05-NAV-C13
func test_part_edge_hit_kept_when_written_target_is_unchanged() -> void:
	var fleet: Fleet = GameState.from_dict(SyntheticData.state_dict()).player_fleet()
	fleet.world_x = 720
	fleet.world_y = 40
	var tiles: PackedByteArray = []
	tiles.resize(2160 * 1080)
	tiles.fill(0x34)
	var map: WorldMapDef = WorldMapDef.new(2160, 1080, tiles)
	assert_true(
		AutoPilotRules.local(fleet, map, NpcRules.window(Vector2i(720, 40)), Vector2i(718, 40))
	)
	assert_true(fleet.waypoint_active)
	assert_eq(Vector2i(fleet.waypoint_x, fleet.waypoint_y), Vector2i(718, 40))
