# MOD05:DOS-EN:MECHANISM:graph/cache/resolve/npc-target；四槽是路线缓存，不是实体上界。
class_name NpcRouteRules
extends RefCounted

## RC-443：三向都被挡时每 tick 重做 72×72 洪泛（4～6.5 ms/支），位置与航点不变时结果也不变。
## NpcLocalRoute.waypoint 只读地图、近窗、起点、航点，不取随机，所以按舰队记住上次输入与结果，
## 四样都没变就直接沿用；状态写入（set_waypoint 含 reset_step）照旧每次都做，规则输出逐 tick 不变。
## 只记在进程里，不进存档；retry_cache 为 false 时关掉（对比用例用）。
static var retry_cache: bool = true
static var _retry_memo: Dictionary[int, Array] = {}
## 沿用记忆的次数（只给对比用例看缓存确实命中）。
static var retry_hits: int = 0


static func prepare(fleet: Fleet, graph: NpcGraph, map: WorldMapDef, area: Rect2i) -> bool:
	if (
		graph == null
		or map == null
		or fleet.route_nodes.size() != 4
		or fleet.route_filled.size() != 4
	):
		Diagnostics.warn(&"world.npc_route_input_missing")
		return false
	var pos: Vector2i = NpcRules.position(fleet)
	var near: bool = NpcRules.inside(pos, area)
	if not near:
		fleet.waypoint_active = false
	elif fleet.waypoint_active:
		if pos != Vector2i(fleet.waypoint_x, fleet.waypoint_y):
			return true
		fleet.waypoint_active = false
	var slot: int = fleet.route_slot & 3
	if fleet.route_filled[slot] and pos == graph.position(fleet.route_nodes[slot]):
		fleet.route_filled[slot] = false
		fleet.route_slot = (slot + 1) & 3
		fleet.reset_step = true
	if not fleet.route_filled.has(true):
		fleet.rebuild_route = true
	if fleet.rebuild_route and fleet.route_reaches_destination:
		fleet.exact_target = true
	elif fleet.rebuild_route and not fleet.exact_target:
		if not fill(fleet, graph):
			return false
	var target: Vector2i = resolve(fleet, graph, map, area)
	if near:
		if not NpcRules.inside(target, area):
			target = NpcLocalRoute.clip(pos, target, area)
		set_waypoint(fleet, NpcLocalRoute.waypoint(map, area, pos, target))
	return true


static func fill(fleet: Fleet, graph: NpcGraph) -> bool:
	var pos: Vector2i = NpcRules.position(fleet)
	var destination: Vector2i = Vector2i(fleet.target_x, fleet.target_y)
	var start: int = graph.nearest(pos)
	var end: int = graph.nearest(destination)
	# 中文284D7..284E2：source nearest的8000位；只OR 2800，其他缓存位保留。
	if start == end and graph.position(start) == pos:
		fleet.exact_target = true
		fleet.route_reaches_destination = true
		return true
	var path: Array[int] = graph.route(start, end)
	if path.is_empty():
		return false
	var cursor: int = fleet.route_slot & 3
	for node: int in path:
		if graph.position(node) == pos:
			continue
		var empty: int = -1
		for offset: int in 4:
			var candidate: int = (cursor + offset) & 3
			if not fleet.route_filled[candidate]:
				empty = candidate
				break
		if empty < 0:
			break
		fleet.route_filled[empty] = true
		fleet.route_nodes[empty] = node
		if node == end:
			fleet.route_reaches_destination = true
	fleet.rebuild_route = false
	return true


static func resolve(fleet: Fleet, graph: NpcGraph, map: WorldMapDef, area: Rect2i) -> Vector2i:
	if not fleet.exact_target:
		return graph.position(fleet.route_nodes[fleet.route_slot & 3])
	var target: Vector2i = Vector2i(fleet.target_x, fleet.target_y)
	if fleet.objective not in [0, 1, 2, 3, 9] or not NpcRules.inside(target, area):
		return target
	if MoveRules.passable(map, target):
		return target
	var adjusted: Vector2i = target
	for offset: Vector2i in NpcLocalRoute.PORT_OFFSETS:
		adjusted = target + offset
		if MoveRules.passable(map, adjusted):
			if not NpcLocalRoute.flood(map, area, NpcRules.position(fleet), adjusted).is_empty():
				break
	# EN2960C..29614：写回任务目标，argument继续保留港ID；全失败保留最后offset。
	fleet.target_x = adjusted.x
	fleet.target_y = adjusted.y
	return adjusted


static func effective(fleet: Fleet, graph: NpcGraph) -> Vector2i:
	if fleet.waypoint_active:
		return Vector2i(fleet.waypoint_x, fleet.waypoint_y)
	if fleet.exact_target:
		return Vector2i(fleet.target_x, fleet.target_y)
	return graph.position(fleet.route_nodes[fleet.route_slot & 3])


static func set_waypoint(fleet: Fleet, point: Vector2i) -> void:
	fleet.waypoint_x = point.x
	fleet.waypoint_y = point.y
	fleet.waypoint_active = true
	fleet.reset_step = true


static func retry(fleet: Fleet, map: WorldMapDef, area: Rect2i) -> void:
	if fleet.waypoint_active:
		var source: Vector2i = NpcRules.position(fleet)
		var target: Vector2i = Vector2i(fleet.waypoint_x, fleet.waypoint_y)
		var key: Array = [map.get_instance_id() if map != null else 0, area, source, target]
		var point: Vector2i
		var memo: Array = _retry_memo.get(fleet.uid, [])
		if retry_cache and memo.size() == 2 and memo[0] == key:
			point = memo[1]
			retry_hits += 1
		else:
			point = NpcLocalRoute.waypoint(map, area, source, target, false)
			_retry_memo[fleet.uid] = [key, point]
		set_waypoint(fleet, point)
	# NPC没有超时恢复或取消玩家自动航行；局部flood失败保持raw waypoint。


## 清掉 retry 记忆（对比用例、换局时用；记忆只是加速，清不清不影响规则结果）。
static func clear_retry_memo() -> void:
	_retry_memo.clear()
