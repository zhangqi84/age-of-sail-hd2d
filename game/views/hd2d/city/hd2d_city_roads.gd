# 主导 2026-11-19（印度三港验收）：原版印度港地图几乎全是成片空地，按“直路长度”分区时整张图都成了主街，
# 铺一种土、看不出路。地面键表写了 door_roads（路宽，格）时改按门连路：从进城处（港务所门前一格，同
# CityWalkRules.enter）出发，在可走的地面格上求到每道门前一格的最短路（转弯加价，路走得直），
# 这些路连成的路网按路宽向右、向下加宽，归主街；其余空地归背街。草地可以穿过，代价比地面高。
class_name Hd2dCityRoads
extends RefCounted

## 地面格走一步、草地格走一步、每次转弯的代价（整数，桶队列）。
const STEP_GROUND: int = 2
const STEP_GRASS: int = 5
const TURN: int = 3
## 路网里夹着的空地，宽不超过这么多格时补成路（_close_gaps）。
const GAP_CELLS: int = 2
const CLOSE_ROUNDS: int = 8
## 门前站位往南找路面的最远格数。
const FRONT_REACH: int = 4
const DIRS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]


## 路网格的下标集合（y * 宽 + x → true）；找不到进城处时为空表。
static func network(geometry: Hd2dCityGeometry, width: int) -> Dictionary:
	var map: CityMapDef = geometry.map
	var fronts: Array[Vector2i] = []
	var start: Vector2i = Vector2i(-1, -1)
	for door: Dictionary in map.doors:
		var x: int = door["x"]
		var y: int = door["y"]
		if x >= map.width or y + 1 >= map.height:
			continue
		var front: Vector2i = _front(geometry, Vector2i(x, y + 1))
		if front.x < 0:
			continue
		fronts.append(front)
		if start.x < 0 and door["building_id"] == 3:
			start = front
	var result: Dictionary = {}
	if start.x < 0:
		return result
	var found: Array[PackedInt32Array] = _search(geometry, start)
	var parent: PackedInt32Array = found[0]
	var cost: PackedInt32Array = found[1]
	var cells: int = map.width * map.height
	for front: Vector2i in fronts:
		var state: int = _best_state(cost, front.y * map.width + front.x, cells)
		while state >= 0:
			var index: int = state % cells
			result[index] = true
			state = parent[state]
	var wide: Dictionary = {}
	for raw: Variant in result:
		var index: int = raw
		var cell: Vector2i = Vector2i(index % map.width, index / map.width)
		for dy: int in width:
			for dx: int in width:
				var near: Vector2i = cell + Vector2i(dx, dy)
				if near.x < map.width and near.y < map.height and _passable(geometry, near):
					wide[near.y * map.width + near.x] = true
	_close_gaps(geometry, wide)
	return wide


## 两段路之间只隔 GAP_CELLS 格以内的空地（横或竖两边都是路）也铺成路：否则路网里夹着一两格宽的土条、草条，
## 着色器沿它们画一圈收边，近看像路中间的方框和平行细线（主导 2026-11-19 柯钦、果阿近景）。
static func _close_gaps(geometry: Hd2dCityGeometry, roads: Dictionary) -> void:
	var map: CityMapDef = geometry.map
	# 补上的格可能又和别段路夹出新的窄缝：反复补到不再变（最多 CLOSE_ROUNDS 轮）。
	for _round: int in CLOSE_ROUNDS:
		if not _close_once(geometry, roads, map):
			return


static func _close_once(geometry: Hd2dCityGeometry, roads: Dictionary, map: CityMapDef) -> bool:
	var added: Array[int] = []
	for y: int in map.height:
		for x: int in map.width:
			var index: int = y * map.width + x
			if roads.has(index) or not _passable(geometry, Vector2i(x, y)):
				continue
			for step: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
				if (
					_road_within(roads, map, Vector2i(x, y), step)
					and _road_within(roads, map, Vector2i(x, y), -step)
				):
					added.append(index)
					break
	for index: int in added:
		roads[index] = true
	return not added.is_empty()


## 从 cell 沿 step 走 1 到 GAP_CELLS 格内碰得到路（只穿过可铺的空地）。
static func _road_within(
	roads: Dictionary, map: CityMapDef, cell: Vector2i, step: Vector2i
) -> bool:
	for k: int in range(1, GAP_CELLS + 1):
		var near: Vector2i = cell + step * k
		if near.x < 0 or near.y < 0 or near.x >= map.width or near.y >= map.height:
			return false
		if roads.has(near.y * map.width + near.x):
			return true
	return false


## 状态 = 方向 * 格数 + 格下标。返回 [parent, cost]：parent 存上一状态，起点为 -1、没走到的为 -3；
## cost 为到该状态的最小代价。
static func _search(geometry: Hd2dCityGeometry, start: Vector2i) -> Array[PackedInt32Array]:
	var map: CityMapDef = geometry.map
	var cells: int = map.width * map.height
	var cost: PackedInt32Array = PackedInt32Array()
	cost.resize(cells * 4)
	cost.fill(1 << 30)
	var parent: PackedInt32Array = PackedInt32Array()
	parent.resize(cells * 4)
	parent.fill(-3)
	var buckets: Array[PackedInt32Array] = [PackedInt32Array()]
	var origin: int = start.y * map.width + start.x
	for dir: int in 4:
		cost[dir * cells + origin] = 0
		parent[dir * cells + origin] = -1
		buckets[0].append(dir * cells + origin)
	var level: int = 0
	while level < buckets.size():
		var bucket: PackedInt32Array = buckets[level]
		var k: int = 0
		while k < bucket.size():
			var state: int = bucket[k]
			k += 1
			if cost[state] != level:
				continue
			var index: int = state % cells
			var dir: int = state / cells
			var cell: Vector2i = Vector2i(index % map.width, index / map.width)
			for next_dir: int in 4:
				var near: Vector2i = cell + DIRS[next_dir]
				if near.x < 0 or near.y < 0 or near.x >= map.width or near.y >= map.height:
					continue
				if not _passable(geometry, near):
					continue
				var step: int = (
					STEP_GRASS if geometry.category(near) == Hd2dCityPaving.GRASS else STEP_GROUND
				)
				if next_dir != dir and parent[state] != -1:
					step += TURN
				var next: int = next_dir * cells + near.y * map.width + near.x
				var total: int = level + step
				if total >= cost[next]:
					continue
				cost[next] = total
				parent[next] = state
				while buckets.size() <= total:
					buckets.append(PackedInt32Array())
				buckets[total].append(next)
		level += 1
	return [parent, cost]


## 某格四个方向状态里代价最小的那个；没走到为 -1。
static func _best_state(cost: PackedInt32Array, index: int, cells: int) -> int:
	var best: int = -1
	for dir: int in 4:
		var state: int = dir * cells + index
		if cost[state] < (1 << 30) and (best < 0 or cost[state] < cost[best]):
			best = state
	return best


## 门前一格（站位）本身多半还是门类格：往南找第一个可铺的地面格，最多 FRONT_REACH 格；找不到为 (-1, -1)。
static func _front(geometry: Hd2dCityGeometry, stand: Vector2i) -> Vector2i:
	for k: int in FRONT_REACH:
		var cell: Vector2i = stand + Vector2i(0, k)
		if cell.y >= geometry.map.height:
			break
		if _passable(geometry, cell):
			return cell
	return Vector2i(-1, -1)


static func _passable(geometry: Hd2dCityGeometry, cell: Vector2i) -> bool:
	if geometry.is_solid(cell):
		return false
	var kind: String = geometry.category(cell)
	return (
		kind in Hd2dCityPaving.GROUND
		or kind == Hd2dCityPaving.PAVED
		or kind == Hd2dCityPaving.GRASS
	)
