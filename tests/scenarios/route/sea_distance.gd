# 路线推进器手动航行用的海上距离场（#322 第 9 项口径 B）。
# 从目标附近的可通行格出发求最短路（分桶 Dijkstra）：8 邻、东西向绕回（同 MoveRules 的 map.width 取模），
# 可通行同 MoveRules.passable（右邻按接缝绕回）。只替玩家挑选点与方向，不进入游戏规则、不抽随机。
class_name SeaDistance
extends RefCounted

## MoveRules 方向表：0 北，顺时针到 7 西北。
const DIRECTIONS: Array[Vector2i] = [
	Vector2i(0, -1),
	Vector2i(1, -1),
	Vector2i(1, 0),
	Vector2i(1, 1),
	Vector2i(0, 1),
	Vector2i(-1, 1),
	Vector2i(-1, 0),
	Vector2i(-1, -1)
]
## 以目标为中心多大范围内的可通行格作为起点（港口格本身不可通行）。
const SEED_RADIUS: int = 3
## 搜到船位附近后再多搜这么多步，覆盖选点窗口（23 格）。
const MARGIN: int = 48
## 暴风天气区块每步代价；天气区块边长与每行区块数（GameData.weather_region）。
const STORM_COST: int = 6
const REGION: int = 72
const REGION_COLUMNS: int = 30

var goal: Vector2i = Vector2i(-1, -1)
var _width: int = 0
var _height: int = 0
var _passable: PackedByteArray = []
var _field: PackedInt32Array = []


## share：已建好的同图距离场，直接沿用其可通行表（建表要遍历全图）。
func _init(map: WorldMapDef, share: SeaDistance = null) -> void:
	_width = map.width
	_height = map.height
	if share != null:
		_passable = share._passable
		return
	_passable.resize(_width * _height)
	for y: int in _height:
		for x: int in _width:
			_passable[y * _width + x] = 1 if _open(map, x, y) else 0


## 同 MoveRules.passable（本格与右、下、右下格的地形都 < 0x34），但右邻按东西接缝绕回：
## 实际航行在 MoveRules.step 里按 map.width 取模跨接缝，最东一列不能当作不可通行。
func _open(map: WorldMapDef, x: int, y: int) -> bool:
	var right: int = posmod(x + 1, _width)
	return (
		map.tile(Vector2i(x, y)) < 0x34
		and map.tile(Vector2i(right, y)) < 0x34
		and map.tile(Vector2i(x, y + 1)) < 0x34
		and map.tile(Vector2i(right, y + 1)) < 0x34
	)


## 重新以 target 为目标建距离场（seeds 给出终点格时以它们为起点，否则取 target 周围
## SEED_RADIUS 内的可通行格），搜到 ship 附近再多搜 MARGIN 步即停。storm 是当月有暴风标记
## （原始风值 0x80，WeatherRules.admission_gate 的首门）的 72×72 天气区块，经过时每步记
## STORM_COST：玩家熟悉暴风海域后会绕开，离开区块暴风即止（WeatherRules.expire）。
func build(
	target: Vector2i, ship: Vector2i, storm: PackedByteArray = [], seeds: Array[Vector2i] = []
) -> void:
	goal = target
	_field.resize(_width * _height)
	_field.fill(-1)
	var settled: PackedByteArray = []
	settled.resize(_width * _height)
	var buckets: Array[PackedInt32Array] = []
	for index: int in STORM_COST + 1:
		buckets.append(PackedInt32Array())
	var starts: Array[Vector2i] = seeds.duplicate()
	if starts.is_empty():
		for dy: int in range(-SEED_RADIUS, SEED_RADIUS + 1):
			for dx: int in range(-SEED_RADIUS, SEED_RADIUS + 1):
				starts.append(target + Vector2i(dx, dy))
	for start: Vector2i in starts:
		var index: int = _index(start)
		if index >= 0 and _passable[index] == 1 and _field[index] < 0:
			_field[index] = 0
			buckets[0].append(index)
	var limit: int = 1 << 30
	var distance: int = 0
	var pending: int = buckets[0].size()
	while pending > 0 and distance <= limit:
		var bucket: PackedInt32Array = buckets[distance % (STORM_COST + 1)]
		buckets[distance % (STORM_COST + 1)] = PackedInt32Array()
		pending -= bucket.size()
		for current: int in bucket:
			if settled[current] == 1 or _field[current] != distance:
				continue
			settled[current] = 1
			var cell: Vector2i = Vector2i(current % _width, IntOps.div_trunc(current, _width))
			if (
				limit == (1 << 30)
				and absi(_dx(cell.x - ship.x)) <= 1
				and absi(cell.y - ship.y) <= 1
			):
				limit = distance + MARGIN
			for direction: Vector2i in DIRECTIONS:
				var next: int = _index(cell + direction)
				if next < 0 or _passable[next] == 0 or settled[next] == 1:
					continue
				var cost: int = STORM_COST if _stormy(storm, next) else 1
				var reached: int = distance + cost
				if _field[next] < 0 or reached < _field[next]:
					_field[next] = reached
					buckets[reached % (STORM_COST + 1)].append(next)
					pending += 1
		distance += 1


func _stormy(storm: PackedByteArray, index: int) -> bool:
	if storm.is_empty():
		return false
	var x: int = index % _width
	var y: int = IntOps.div_trunc(index, _width)
	return storm[IntOps.div_trunc(y, REGION) * REGION_COLUMNS + IntOps.div_trunc(x, REGION)] == 1


## 到目标的海上步数；未搜到或不可通行为 -1。
func value(cell: Vector2i) -> int:
	var index: int = _index(cell)
	return _field[index] if index >= 0 and _field.size() > index else -1


## 船位相邻格中距离最小（且比船位更近）的方向；blocked 里的方向已实测走不动，跳过。
## 没有时返回 -1。
func descent(ship: Vector2i, blocked: Array = []) -> int:
	var here: int = value(ship)
	var best: int = here if here >= 0 else (1 << 30)
	var heading: int = -1
	for index: int in DIRECTIONS.size():
		if blocked.has(index):
			continue
		var next: int = value(ship + DIRECTIONS[index])
		if next >= 0 and next < best:
			best = next
			heading = index
	return heading


## 船位相邻格里比船位更近的方向及其缩短量 {方向: 缩短量}；blocked 里的方向跳过。
## 船位本身未搜到时，所有已搜到的邻格都算（缩短量按 1）。
func gains(cell: Vector2i, blocked: Array = []) -> Dictionary:
	var result: Dictionary = {}
	var here: int = value(cell)
	for index: int in DIRECTIONS.size():
		if blocked.has(index):
			continue
		var next: int = value(cell + DIRECTIONS[index])
		if next < 0:
			continue
		if here < 0:
			result[index] = 1
		elif next < here:
			result[index] = here - next
	return result


func _index(cell: Vector2i) -> int:
	if cell.y < 0 or cell.y >= _height:
		return -1
	return cell.y * _width + posmod(cell.x, _width)


func _dx(dx: int) -> int:
	var half: int = IntOps.div_trunc(_width, 2)
	if dx > half:
		return dx - _width
	if dx < -half:
		return dx + _width
	return dx
