# 验收：无（UX-026：局部航线含接缝、缓存未展开、跨陆及贝塞尔弧线）。
extends GutTest

const Water = preload("res://game/views/hd2d/sea/sea_route_water.gd")
const SCENE: PackedScene = preload("res://game/scenes/hd2d/sea.tscn")

var view: Hd2dSeaView
var way: Hd2dSeaWayfinding
var fleet: Fleet
var marker: Node3D
var data: GameData
var enabled_before: bool


func before_each() -> void:
	enabled_before = Hd2dSeaWayfinding.enabled
	Hd2dSeaWayfinding.enabled = true
	data = GameData.load_from(SyntheticData.write_package())
	var session := GameSession.new(data, ScriptedInteraction.new([], fail_test), EventBus.new())
	assert_true(session.reset_title())
	var stage: Node3D = SCENE.instantiate()
	add_child_autofree(stage)
	view = stage.get_node("View")
	view.configure(session, null, 1.0)
	view.idle_steps = false
	fleet = session.ctx.state.player_fleet()
	fleet.world_x = 14
	fleet.world_y = 12
	view.enter(session.ctx.state)
	session.ctx.state.voyage.auto_navigation = true
	way = Hd2dSeaWayfinding.of(view)
	marker = Node3D.new()
	view.add_child(marker)


func after_each() -> void:
	view.leave()
	Hd2dSeaWayfinding.enabled = enabled_before


func _plot(start: Vector2i, goal: Vector2i, waypoint: Vector2i) -> void:
	var camera: Camera3D = view.stage.camera()
	var here: Vector3 = view.ship_point(start)
	camera.global_position += here - view.player.position
	view.player.position = here
	marker.position = view.ship_point(goal)
	fleet.waypoint_active = waypoint != start
	fleet.waypoint_x = waypoint.x
	fleet.waypoint_y = waypoint.y
	way.overlay.safe_curve.clear()
	way.overlay.destination = Vector2(-1, -1)
	way._route(marker, [])


func test_seam_both_directions_one_two_and_diagonal() -> void:
	var tiles := PackedByteArray()
	tiles.resize(2160 * 450)
	data._world_map = WorldMapDef.new(2160, 450, tiles)
	fleet.exact_target = true
	for dx: int in [-2, -1, 1, 2]:
		for dy: int in [-1, 0, 1]:
			var start := Vector2i(0 if dx < 0 else 2160 - dx, 440)
			var local := start + Vector2i(dx, dy)
			var goal := Vector2i(posmod(local.x, 2160), local.y)
			_plot(start, goal, local)
			var screen: Vector2 = way.project(view.ship_point(local))["point"]
			assert_eq(way.overlay.route.size(), 2, "接缝等价航点和终点只画一次")
			assert_eq(way.overlay.destination, screen)
			assert_eq(way.overlay.route[-1], screen)


func test_bristol_london_and_dublin_bristol_stop_before_land() -> void:
	var path: String = OS.get_environment("NEWKOUKAI2_DATA")
	if path.is_empty():
		pending("需要真实英国海岸数据")
		return
	data._world_map = GameData.load_from(path).world_map()
	data._npc_graph = NpcGraph.new()
	fleet.exact_target = false
	fleet.route_slot = 0
	fleet.route_nodes = [0, 1, 2, 3]
	fleet.route_filled = [true, true, true, true]
	fleet.route_reaches_destination = false
	data._npc_graph.nodes = [
		{"x": 144, "y": 253}, {"x": 129, "y": 280}, {"x": 142, "y": 287}, {"x": 181, "y": 276}
	]
	_plot(Vector2i(158, 264), Vector2i(180, 262), Vector2i(151, 266))
	assert_false(Water.clear_segment(data._world_map, Vector2(181, 276), Vector2(180, 262)))
	assert_ne(way.overlay.destination, Vector2(-1, -1))
	assert_false(way.overlay.route.has(way.overlay.destination))
	assert_true(
		Water.clear_curve(data._world_map, view.stage.camera(), view.cell_size, way.overlay.route)
	)
	fleet.route_reaches_destination = true
	fleet.route_filled = [true, false, false, false]
	_plot(Vector2i(138, 252), Vector2i(160, 264), Vector2i(140, 253))
	assert_false(Water.clear_segment(data._world_map, Vector2(144, 253), Vector2(160, 264)))
	assert_ne(way.overlay.destination, Vector2(-1, -1))
	assert_false(way.overlay.route.has(way.overlay.destination))
	assert_gte(way.overlay.route.size(), 2)
	assert_true(
		Water.clear_curve(data._world_map, view.stage.camera(), view.cell_size, way.overlay.route)
	)


func test_open_water_arc_and_shoreline_straight_fallback() -> void:
	var tiles := PackedByteArray()
	tiles.resize(10000)
	data._world_map = WorldMapDef.new(100, 100, tiles)
	fleet.exact_target = true
	var start := Vector2i(20, 20)
	var end := Vector2i(36, 20)
	_plot(start, end, start)
	assert_gt(way.overlay.safe_curve.size(), 2)
	for y: int in range(20):
		tiles[y * 100 + 28] = 0x40
	data._world_map = WorldMapDef.new(100, 100, tiles)
	_plot(start, end, start)
	assert_eq(way.overlay.route.size(), 2)
	assert_true(way.overlay.safe_curve.is_empty())
	fleet.exact_target = false
	fleet.route_reaches_destination = false
	fleet.route_slot = 0
	fleet.route_filled = [true, false, false, false]
	fleet.route_nodes = [0, 0, 0, 0]
	data._npc_graph = NpcGraph.new()
	data._npc_graph.nodes = [{"x": 24, "y": 20}]
	_plot(start, end, start)
	assert_eq(way.overlay.route.size(), 2)
	assert_false(way.overlay.route.has(way.overlay.destination), "未展开后程即便是开阔水面也不直连")
