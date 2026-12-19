# MOD05:DOS-EN:MECHANISM:flood/waypoint/clip。72格窗口，首次标记不松弛。
class_name NpcLocalRoute
extends RefCounted

const SIZE: int = 72
const UNVISITED: int = 0x800
const LAND: int = 0x801
const PORT_OFFSETS: Array[Vector2i] = [
	Vector2i(0, -2),
	Vector2i(0, 2),
	Vector2i(2, 0),
	Vector2i(-2, 0),
	Vector2i(-1, -2),
	Vector2i(1, -2),
	Vector2i(2, -1),
	Vector2i(2, 1),
	Vector2i(-1, 2),
	Vector2i(1, 2),
	Vector2i(-2, -1),
	Vector2i(-2, 1)
]


static func flood(
	map: WorldMapDef, area: Rect2i, source: Vector2i, target: Vector2i
) -> PackedInt32Array:
	if not NpcRules.inside(source, area) or not NpcRules.inside(target, area):
		return []
	var labels := _terrain(map, area.position)
	var start: Vector2i = source - area.position
	var goal: Vector2i = target - area.position
	var goal_index: int = goal.y * SIZE + goal.x
	if labels[goal_index] == LAND:
		return []
	labels[start.y * SIZE + start.x] = UNVISITED
	labels[goal_index] = 0
	var queue: Array[Vector3i] = [Vector3i(0, 0, goal_index)]
	var serial: int = 1
	while not queue.is_empty():
		var entry: Vector3i = pop(queue)
		var pos: Vector2i = Vector2i(entry.z % SIZE, IntOps.div_trunc(entry.z, SIZE))
		for direction: int in 8:
			var next: Vector2i = pos + MoveRules.VECTORS[direction]
			if next.x < 0 or next.y < 0 or next.x >= SIZE or next.y >= SIZE:
				continue
			var index: int = next.y * SIZE + next.x
			if labels[index] != UNVISITED:
				continue
			var cost: int = entry.x + (2 if direction % 2 == 0 else 3)
			if next == start:
				labels[index] = cost  # 原版先命中source，再2x2门。
				return labels
			if next.x == SIZE - 1 or next.y == SIZE - 1:
				continue
			if (
				labels[index + 1] == LAND
				or labels[index + SIZE] == LAND
				or labels[index + SIZE + 1] == LAND
			):
				continue
			labels[index] = cost
			push(queue, Vector3i(cost, serial, index))
			serial += 1
	return []


## 只读一次地形字节。跨世界边缘及不完整地图与 WorldMapDef.tile 一样视为陆地。
static func _terrain(map: WorldMapDef, origin: Vector2i) -> PackedInt32Array:
	var labels := PackedInt32Array()
	labels.resize(SIZE * SIZE)
	labels.fill(LAND)
	var width := map.width
	var height := map.height
	var tiles := map.bytes()
	if width <= 0 or height <= 0 or tiles.size() != width * height:
		return labels
	var left := maxi(0, -origin.x)
	var right := mini(SIZE, width - origin.x)
	for y: int in range(maxi(0, -origin.y), mini(SIZE, height - origin.y)):
		var row := (origin.y + y) * width + origin.x
		for x: int in range(left, right):
			if tiles[row + x] < 0x34:
				labels[y * SIZE + x] = UNVISITED
	return labels


## 二叉堆只优化容器；(label,入队序号)保证原版同label稳定顺序。
static func less(a: Vector3i, b: Vector3i) -> bool:
	return a.x < b.x or (a.x == b.x and a.y < b.y)


static func push(queue: Array[Vector3i], value: Vector3i) -> void:
	queue.append(value)
	var index: int = queue.size() - 1
	while index > 0:
		var parent: int = IntOps.div_trunc(index - 1, 2)
		if not less(queue[index], queue[parent]):
			break
		var old: Vector3i = queue[parent]
		queue[parent] = queue[index]
		queue[index] = old
		index = parent


static func pop(queue: Array[Vector3i]) -> Vector3i:
	var result: Vector3i = queue[0]
	var last: Vector3i = queue.pop_back()
	if queue.is_empty():
		return result
	queue[0] = last
	var index: int = 0
	while index * 2 + 1 < queue.size():
		var child: int = index * 2 + 1
		if child + 1 < queue.size() and less(queue[child + 1], queue[child]):
			child += 1
		if not less(queue[child], queue[index]):
			break
		var old: Vector3i = queue[index]
		queue[index] = queue[child]
		queue[child] = old
		index = child
	return result


static func waypoint(
	map: WorldMapDef, area: Rect2i, source: Vector2i, target: Vector2i, allow_turn: bool = true
) -> Vector2i:
	if source == target:
		return area.position  # MECHANISM:waypoint已核原版同格corner bug。
	var labels: PackedInt32Array = flood(map, area, source, target)
	if labels.is_empty():
		return target  # 失败保留raw target，调用方仍标8000，不超时解锁。
	return trace_waypoint(labels, area, source, allow_turn)


## 复用本次成功洪泛的距离表。同一轮的可达性检查和回溯不能重算第二次洪泛。
static func trace_waypoint(
	labels: PackedInt32Array, area: Rect2i, source: Vector2i, allow_turn: bool
) -> Vector2i:
	var pos: Vector2i = source - area.position
	var path: Array[Vector2i] = []
	for step: int in 256:
		var best: int = labels[pos.y * SIZE + pos.x]
		var direction: int = -1
		for candidate: int in 8:
			var next: Vector2i = pos + MoveRules.VECTORS[candidate]
			if next.x < 0 or next.y < 0 or next.x >= SIZE or next.y >= SIZE:
				continue
			var value: int = labels[next.y * SIZE + next.x]
			if value < best:
				best = value
				direction = candidate
		if direction < 0:
			break
		pos += MoveRules.VECTORS[direction]
		path.append(pos)
		if best == 0:
			break
	return area.position + compress(source - area.position, path, allow_turn)


## EN29383..2949C：首步不计extra；一格直段可转一步，但不能继续延长。
static func compress(source: Vector2i, path: Array[Vector2i], allow_turn: bool) -> Vector2i:
	if path.is_empty():
		return source
	var point: Vector2i = path[0]
	var direction: int = MoveRules.VECTORS.find(point - source)
	var next: int = 1
	var extra: int = 0
	while next < path.size() and path[next] == point + MoveRules.VECTORS[direction]:
		point = path[next]
		next += 1
		extra += 1
	if allow_turn and next < path.size():
		var turn: int = -1
		for candidate: int in [(direction + 1) & 7, (direction - 1) & 7]:
			if path[next] == point + MoveRules.VECTORS[candidate]:
				turn = candidate
				break
		if turn >= 0:
			point = path[next]
			next += 1
			while (
				extra > 0 and next < path.size() and path[next] == point + MoveRules.VECTORS[turn]
			):
				point = path[next]
				next += 1
	return point


## MOD05 clip：有符号截断，横/竖按目标越界门依次裁到0/70。
static func clip(source: Vector2i, target: Vector2i, area: Rect2i) -> Vector2i:
	var start: Vector2i = source - area.position
	var point: Vector2i = target - area.position
	var delta: Vector2i = point - start
	if point.x < 0 or point.x > 70:
		point.x = 0 if point.x < 0 else 70
		if delta.x != 0:
			point.y = start.y + IntOps.div_trunc(delta.y * (point.x - start.x), delta.x)
	if point.y < 0 or point.y > 70:
		point.y = 0 if point.y < 0 else 70
		if delta.y != 0:
			point.x = start.x + IntOps.div_trunc(delta.x * (point.y - start.y), delta.y)
	return area.position + point
