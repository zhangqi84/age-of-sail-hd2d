# MOD05:DOS-EN:MECHANISM:nearest/graph；首次发现队列，不是Dijkstra。
class_name NpcGraph
extends RefCounted

var nodes: Array[Dictionary] = []
var nearest_last: int = -1
var selectors: Array[int] = []


static func parse(value: Variant) -> NpcGraph:
	if not value is Dictionary:
		return null
	var source: Dictionary = value
	if not source.get("nodes") is Array or not source.get("selectors") is Array:
		return null
	var entries: Array = source.nodes
	var words: Array = source.selectors
	if (
		entries.size() != 768
		or words.size() != 9
		or not GameData._facility_integer(source.get("nearest_last"), 622, 622)
	):
		return null
	var result: NpcGraph = NpcGraph.new()
	for word: Variant in words:
		if not GameData._facility_integer(word, 0, 65535):
			return null
		result.selectors.append(word)
	for entry: Variant in entries:
		if not valid_node(entry, entries.size()):
			return null
		var row: Dictionary = entry
		var x: int = row.x
		var y: int = row.y
		var neighbors: Array[int] = []
		var costs: Array[int] = []
		for neighbor: int in row.neighbors:
			neighbors.append(neighbor)
		for cost: int in row.costs:
			costs.append(cost)
		result.nodes.append({"x": x, "y": y, "neighbors": neighbors, "costs": costs})
	result.nearest_last = source.nearest_last
	return result


static func valid_node(value: Variant, size: int) -> bool:
	if not value is Dictionary:
		return false
	var row: Dictionary = value
	if (
		not GameData._facility_integer(row.get("x"), 0, 32767)
		or not GameData._facility_integer(row.get("y"), 0, 65535)
	):
		return false
	if not row.get("neighbors") is Array or not row.get("costs") is Array:
		return false
	var neighbors: Array = row.neighbors
	var costs: Array = row.costs
	if neighbors.size() != 4 or costs.size() != 4:
		return false
	for index: int in 4:
		if not GameData._facility_integer(costs[index], 0, 255):
			return false
		if (
			not GameData._facility_integer(neighbors[index], 0, size - 1)
			and neighbors[index] != 65535
		):
			return false
	return true


func position(index: int) -> Vector2i:
	if index < 0 or index >= nodes.size():
		return Vector2i(-1, -1)
	var x: int = nodes[index].x
	var y: int = nodes[index].y
	return Vector2i(x, y)


func nearest(pos: Vector2i) -> int:
	var distance: int = 0x7fffffffffffffff
	var selected: int = -1
	for index: int in range(mini(nearest_last, nodes.size() - 1), -1, -1):
		var delta: Vector2i = position(index) - pos
		if delta.x > 1080:
			delta.x -= 2160
		elif delta.x < -1080:
			delta.x += 2160
		var squared: int = delta.x * delta.x + delta.y * delta.y
		if squared < distance:
			distance = squared
			selected = index
		if distance == 0:
			break
	return selected


func route(start: int, destination: int, explored: Callable = Callable()) -> Array[int]:
	if start < 0 or destination < 0 or start >= nodes.size() or destination >= nodes.size():
		return []
	var queue: Array[int] = [destination]
	var costs: Dictionary[int, int] = {destination: 0}
	var masks: Dictionary[int, int] = {destination: 0}
	var head: int = 0
	while head < queue.size() and not costs.has(start):
		var current: int = queue[head]
		head += 1
		for slot: int in 4:
			var mask: int = 8 >> slot
			var neighbor: int = nodes[current].neighbors[slot]
			if masks[current] & mask or neighbor == 65535:
				continue
			# NV3 CH2855A图搜索：仅玩家限制邻节点，目的节点仍是反向队列起点。
			if explored.is_valid() and not explored.call(neighbor):
				continue
			var edge_cost: int = nodes[current].costs[slot]
			var cost: int = IntOps.u16(costs[current] + edge_cost)
			masks[current] |= mask
			var reverse_neighbors: Array = nodes[neighbor].neighbors
			var back: int = reverse_neighbors.find(current)
			if back < 0:
				Diagnostics.warn(&"world.npc_graph_reverse_edge_missing")
				return []
			if not costs.has(neighbor):
				costs[neighbor] = cost
				masks[neighbor] = 8 >> back
				queue.append(neighbor)
				if neighbor == start:
					break
			else:
				masks[neighbor] |= 8 >> back
				costs[neighbor] = mini(costs[neighbor], cost)
	return reconstruct(start, destination, costs, masks)


func reconstruct(
	start: int, destination: int, costs: Dictionary[int, int], masks: Dictionary[int, int]
) -> Array[int]:
	if not costs.has(start):
		return []
	var path: Array[int] = [start]
	var current: int = start
	while current != destination:
		var next: int = -1
		for slot: int in 4:
			var neighbor: int = nodes[current].neighbors[slot]
			var edge_cost: int = nodes[current].costs[slot]
			if (
				masks[current] & (8 >> slot)
				and costs.has(neighbor)
				and IntOps.u16(costs[neighbor] + edge_cost) == costs[current]
			):
				next = neighbor
				break
		if next < 0 or path.has(next):
			return []
		path.append(next)
		current = next
	return path
