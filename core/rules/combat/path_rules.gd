# #73 / MOD10:INHERITED:AI_SCORE_PATH；中文六邻46F56，预算12992。
class_name PathRules
extends RefCounted

var _unit: BattleUnit
var _map: BattleMap
var _goal: Vector2i
var _orientation: int
var _weights: PackedByteArray
var _increment: int
var _working: PackedByteArray = [15, 15, 15, 15, 15, 15, 15, 15, 15, 15]
var _selected: PackedByteArray = [15, 15, 15, 15, 15, 15, 15, 15, 15, 15]
var _best_turns: int = 15
var _warned: bool = false


func find(
	unit: BattleUnit,
	map: BattleMap,
	goal: Vector2i,
	orientation: int,
	wind: int,
	wind_direction: int,
	stats: CombatStats
) -> PackedByteArray:
	_unit = unit
	_map = map
	_goal = goal
	_orientation = orientation
	_weights = MovementRules.wind_weights(wind_direction)
	_increment = MovementRules.turn_rate(unit.rudder, stats.seamanship, stats.nav_level)
	_working.fill(15)
	_selected.fill(15)
	_best_turns = 15
	if goal != unit.position:
		_search(
			unit.position,
			unit.direction,
			unit.charge,
			MovementRules.budget(unit.sails, wind, stats.seamanship, stats.nav_level),
			0,
			0
		)
	return _selected.duplicate()


func _search(
	point: Vector2i, direction: int, charge: int, budget: int, depth: int, turns: int
) -> void:
	if point == _goal:
		if (_orientation == 15 and turns < _best_turns) or direction == _orientation:
			_selected = _working.duplicate()
			_best_turns = turns
		return
	# 合法舵帆域至多5边；损坏域不能越过原10项数组。
	if depth >= 10:
		_warn()
		return
	var available_charge: int = mini(100, charge + _increment)
	for next_dir: int in [(direction + 5) % 6, direction, (direction + 1) % 6]:
		var turning: bool = next_dir != direction
		if turning and available_charge < 50:
			continue
		var next: Vector2i = CombatGeometry.neighbor(point, next_dir)
		var fee: int = MovementRules.cost(
			direction, next_dir, _unit.sails, _unit.rudder, _weights[next_dir]
		)
		if not _map.available(next) or fee > budget:
			continue
		if fee == 0:
			_warn()
			continue
		_working[depth] = next_dir
		_search(
			next,
			next_dir,
			0 if turning else available_charge,
			IntOps.u8(budget - fee),
			depth + 1,
			turns + int(turning)
		)
		_working[depth] = 15


func _warn() -> void:
	if not _warned:
		# TODO(needs-research): 坏档/扩展舵帆零费用不属于原合法生产域，安全拒绝。
		Diagnostics.warn(&"combat.path_unsafe_domain")
		_warned = true


static func execute(
	unit: BattleUnit, map: BattleMap, path: PackedByteArray, preview: Vector2i, increment: int
) -> Array[Vector2i]:
	var steps: Array[Vector2i] = []
	var moving: bool = preview != unit.position  # 一次决定，不在每项重算。
	for index: int in mini(10, path.size()):
		var direction: int = path[index]
		if direction >= 6:
			break
		unit.charge = (
			0 if direction != unit.direction and moving else mini(100, unit.charge + increment)
		)
		unit.direction = direction
		if moving:
			var next: Vector2i = CombatGeometry.neighbor(unit.position, direction)
			if not CombatGeometry.inside(next):
				Diagnostics.warn(&"combat.execute_outside_map")
				break
			var old_index: int = unit.position.y * 52 + unit.position.x
			var new_index: int = next.y * 52 + next.x
			var occupancy: int = map.tiles[old_index] & 0xe0
			unit.position = next
			map.tiles[new_index] |= occupancy
			map.tiles[old_index] &= 0x1f
		steps.append(unit.position)
	return steps
