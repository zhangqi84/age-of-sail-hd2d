# NV3: CH283CD/2855A图、28BCF/28D66局部、292AD缓存、365C5航向。
# 仅玩家控制编排；FIFO/flood/压缩/航向算术继续共用原NPC实现，路径零随机。
class_name AutoPilotRules
extends RefCounted


class EdgeResult:
	extends RefCounted
	var hit: bool = false
	var target: Vector2i

	func _init(point: Vector2i) -> void:
		target = point


class PlayerGraph:
	extends NpcGraph
	var charted: Array[bool] = []

	func explored(index: int) -> bool:
		return index >= 0 and index < charted.size() and charted[index]

	func route(start: int, destination: int, filter: Callable = Callable()) -> Array[int]:
		return super.route(start, destination, explored if not filter.is_valid() else filter)


static func player_graph(source: NpcGraph, charted: Array[bool]) -> NpcGraph:
	if source == null:
		return null
	var result: PlayerGraph = PlayerGraph.new()
	result.nodes = source.nodes
	result.nearest_last = source.nearest_last
	result.selectors = source.selectors
	result.charted = charted.duplicate()
	return result


static func select_target(
	fleet: Fleet, control: VoyageControl, point: Vector2i, exact: bool
) -> void:
	# CH3653F/3649C whole4000/6000清0100；view_reset独自保留0100。
	fleet.target_x = point.x
	fleet.target_y = point.y
	ControlRules.view_reset(fleet)
	fleet.route_view_preserved = false
	fleet.exact_target = exact
	if not exact:
		fleet.objective = 0
	control.anchored = false
	control.auto_navigation = true


static func stop(_fleet: Fleet, control: VoyageControl) -> void:
	# CH3691E清80并返回有效方向8，不改原heading、不伪造永久锚定。
	control.auto_navigation = false


static func part_edge(source: Vector2i, target: Vector2i) -> EdgeResult:
	# CH29208..292A6：current余数；首命中只改一轴；不能提前mod2160。
	var result: EdgeResult = EdgeResult.new(target)
	var x: int = target.x
	if source.x < 720 and x >= 1440:
		x -= 2160
	elif source.x >= 1440 and x < 720:
		x += 2160
	var remainder: int = source.x - IntOps.div_trunc(source.x, 720) * 720
	if remainder == 0 and source.x > x:
		target.x = source.x - 2
	elif remainder == 718 and x > source.x:
		target.x = source.x + 2
	elif source.y == 0 and target.y < 0:
		target.y = -2
	elif source.y == 1078 and target.y > 1078:
		target.y = 1080
	else:
		return result
	# CH292xx返回1表示分支命中，包括写回值原本已经相同的情况。
	result.hit = true
	result.target = target
	return result


static func local(
	fleet: Fleet, map: WorldMapDef, area: Rect2i, target: Vector2i, turn: bool = true
) -> bool:
	var pos: Vector2i = NpcRules.position(fleet)
	if _try_local(fleet, map, area, pos, target, turn):
		return true
	var edge: EdgeResult = part_edge(pos, target)
	if edge.hit:
		NpcRouteRules.set_waypoint(fleet, edge.target)
		return true
	var clipped: Vector2i = NpcLocalRoute.clip(pos, target, area)
	if clipped == target:
		return false
	if MoveRules.passable(map, clipped) and _try_local(fleet, map, area, pos, clipped, turn):
		return true
	# UX-018：只在玩家窗口的截断边找近邻，完整船身须能通过。优先朝目标一侧。
	var along: Vector2i = (
		Vector2i.DOWN if clipped.x - area.position.x in [0, 70] else Vector2i.RIGHT
	)
	var delta: Vector2i = target - clipped
	if delta.x * along.x + delta.y * along.y < 0:
		along = -along
	for radius: int in range(1, 5):
		for signum: int in [1, -1]:
			var cell: Vector2i = clipped + along * signum * radius
			if not area.encloses(Rect2i(cell, Vector2i(2, 2))) or not MoveRules.passable(map, cell):
				continue
			if _try_local(fleet, map, area, pos, cell, turn):
				return true
	return false


static func _try_local(
	fleet: Fleet, map: WorldMapDef, area: Rect2i, pos: Vector2i, target: Vector2i, turn: bool
) -> bool:
	var labels := NpcLocalRoute.flood(map, area, pos, target)
	if labels.is_empty():
		return false
	NpcRouteRules.set_waypoint(fleet, NpcLocalRoute.trace_waypoint(labels, area, pos, turn))
	return true


static func prepare(
	fleet: Fleet, control: VoyageControl, graph: NpcGraph, map: WorldMapDef
) -> bool:
	if (
		graph == null
		or map == null
		or fleet.route_nodes.size() != 4
		or fleet.route_filled.size() != 4
	):
		stop(fleet, control)
		return false
	var pos: Vector2i = NpcRules.position(fleet)
	if fleet.waypoint_active:
		if pos != Vector2i(fleet.waypoint_x, fleet.waypoint_y):
			return true
		fleet.waypoint_active = false
	var cursor: int = fleet.route_slot & 3
	if fleet.route_filled[cursor] and pos == graph.position(fleet.route_nodes[cursor]):
		fleet.route_filled[cursor] = false
		fleet.route_slot = (cursor + 1) & 3
		fleet.reset_step = true
	if not fleet.route_filled.has(true):
		fleet.rebuild_route = true
	if fleet.rebuild_route and fleet.route_reaches_destination:
		fleet.exact_target = true
	elif fleet.rebuild_route and not fleet.exact_target:
		# CH29352/29355不检查fill返回：继续resolve旧缓存，再尝试local/part_edge/clip。
		NpcRouteRules.fill(fleet, graph)
	var area: Rect2i = NpcRules.window(pos)
	var target: Vector2i = NpcRouteRules.resolve(fleet, graph, map, area)
	if not local(fleet, map, area, target):
		stop(fleet, control)
		return false
	return true


static func heading(fleet: Fleet, graph: NpcGraph) -> int:
	return NpcRules.heading(fleet, NpcRouteRules.effective(fleet, graph))


static func next_heading(
	fleet: Fleet, control: VoyageControl, graph: NpcGraph, map: WorldMapDef
) -> int:
	if not prepare(fleet, control, graph, map):
		return 8
	var direction: int = heading(fleet, graph)
	if direction < 0 or direction > 7:
		stop(fleet, control)
		return 8
	fleet.heading = direction
	return direction


static func retry(fleet: Fleet, _control: VoyageControl, map: WorldMapDef) -> void:
	# CH29468..29473 -> 28C97：只有flood/waypoint，失败不改目标或auto。
	# 成功28F67/28F6F仅写+8/+A，不重置0200，也不走part_edge/clip。
	if not fleet.waypoint_active:
		return
	var position: Vector2i = NpcRules.position(fleet)
	var target: Vector2i = Vector2i(fleet.waypoint_x, fleet.waypoint_y)
	var area: Rect2i = NpcRules.window(position)
	var labels := NpcLocalRoute.flood(map, area, position, target)
	if labels.is_empty():
		return
	var point: Vector2i = NpcLocalRoute.trace_waypoint(labels, area, position, false)
	fleet.waypoint_x = point.x
	fleet.waypoint_y = point.y
