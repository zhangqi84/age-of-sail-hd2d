# #73 / MOD10:INHERITED:BUDGET_UNDO：预览与执行分离，保留原撤销旧尾行为。
class_name MovePlan
extends RefCounted

var path: PackedByteArray = [15, 15, 15, 15, 15, 15, 15, 15, 15, 15]
var count: int = 0
var point: Vector2i
var direction: int
var charge: int
var remaining: int
var _unit: BattleUnit
var _map: BattleMap
var _weights: PackedByteArray
var _increment: int
var _snapshots: Array[PackedInt32Array] = []


func _init(
	unit: BattleUnit, map: BattleMap, wind: int, wind_direction: int, stats: CombatStats
) -> void:
	_unit = unit
	_map = map
	_weights = MovementRules.wind_weights(wind_direction)
	_increment = MovementRules.turn_rate(unit.rudder, stats.seamanship, stats.nav_level)
	point = unit.position
	direction = unit.direction
	charge = unit.charge
	remaining = MovementRules.budget(unit.sails, wind, stats.seamanship, stats.nav_level)
	_snapshots.resize(11)
	_save()


func append(next_dir: int) -> bool:
	if count >= 10 or next_dir not in [(direction + 5) % 6, direction, (direction + 1) % 6]:
		return false
	var next: Vector2i = CombatGeometry.neighbor(point, next_dir)
	var next_charge: int = mini(100, charge + _increment)
	var fee: int = _fee(point, direction, charge, remaining, next_dir, true)
	if fee < 0:
		return false
	if fee == 0:
		# TODO(needs-research): 非正常舵帆域可能零费递归；拒绝坏域，不伪称原版安全。
		Diagnostics.warn(&"combat.zero_movement_cost")
		return false
	remaining = IntOps.u8(remaining - fee)
	charge = next_charge if next_dir == direction else 0
	point = next
	direction = next_dir
	path[count] = direction
	count += 1
	_save()
	return true


## 从预览点出发还能到的格：格 → 方向序列（步数最少）。只读，走的是 append 的同一套门槛。
## turn_gate 为 false 时不看转向力，用来判断到不了是不是只差转向力。
func reach(turn_gate: bool = true) -> Dictionary:
	var found: Dictionary = {}
	_explore(point, direction, charge, remaining, PackedByteArray(), turn_gate, found)
	return found


## RC-412：一次遍历同时得出 reach() 与 reach(false)，结果（含键的插入顺序）与分别调用逐项相同。
## 不看转向力的那棵搜索树包含看转向力的那棵：同一节点的参数相同，只多出“转向力不够仍转向”的分支，
## 所以沿路记一个“一路转向力都够”的标记，就能在同一次遍历里按原顺序填两张表。
## 返回 [看转向力, 不看转向力]。
func reach_pair() -> Array[Dictionary]:
	var gated: Dictionary = {}
	var free: Dictionary = {}
	_explore_pair(point, direction, charge, remaining, PackedByteArray(), true, gated, free)
	return [gated, free]


func undo() -> void:
	# 原版先清oldcount、后减count，不能把新count尾项清掉来修饰其行为。
	if count < 10:
		path[count] = 15
	count = maxi(0, count - 1)
	var snapshot: PackedInt32Array = _snapshots[count]
	point = Vector2i(snapshot[0], snapshot[1])
	direction = snapshot[2]
	remaining = snapshot[3]
	charge = snapshot[4]


## 这一步的费用；走不了为 -1。
func _fee(
	at: Vector2i, facing: int, momentum: int, left: int, next_dir: int, turn_gate: bool
) -> int:
	var next: Vector2i = CombatGeometry.neighbor(at, next_dir)
	var fee: int = MovementRules.cost(
		facing, next_dir, _unit.sails, _unit.rudder, _weights[next_dir]
	)
	var grown: int = mini(100, momentum + _increment)
	if not _map.available(next) or fee > left or (turn_gate and next_dir != facing and grown < 50):
		return -1
	return fee


func _explore(
	at: Vector2i,
	facing: int,
	momentum: int,
	left: int,
	steps: PackedByteArray,
	turn_gate: bool,
	found: Dictionary
) -> void:
	if count + steps.size() >= 10:
		return
	for next_dir: int in [(facing + 5) % 6, facing, (facing + 1) % 6]:
		var fee: int = _fee(at, facing, momentum, left, next_dir, turn_gate)
		var next: Vector2i = CombatGeometry.neighbor(at, next_dir)
		if fee <= 0 or next == point:
			continue
		var longer: PackedByteArray = steps.duplicate()
		longer.append(next_dir)
		var known: PackedByteArray = found.get(next, PackedByteArray())
		if known.is_empty() or longer.size() < known.size():
			found[next] = longer
		var grown: int = mini(100, momentum + _increment) if next_dir == facing else 0
		_explore(next, next_dir, grown, left - fee, longer, turn_gate, found)


func _save() -> void:
	_snapshots[count] = PackedInt32Array([point.x, point.y, direction, remaining, charge])


func _explore_pair(
	at: Vector2i,
	facing: int,
	momentum: int,
	left: int,
	steps: PackedByteArray,
	gate_ok: bool,
	gated: Dictionary,
	free: Dictionary
) -> void:
	if count + steps.size() >= 10:
		return
	for next_dir: int in [(facing + 5) % 6, facing, (facing + 1) % 6]:
		var fee: int = _fee(at, facing, momentum, left, next_dir, false)
		var next: Vector2i = CombatGeometry.neighbor(at, next_dir)
		if fee <= 0 or next == point:
			continue
		var grown: int = mini(100, momentum + _increment)
		var child_ok: bool = gate_ok and (next_dir == facing or grown >= 50)
		var longer: PackedByteArray = steps.duplicate()
		longer.append(next_dir)
		_keep_shorter(free, next, longer)
		if child_ok:
			_keep_shorter(gated, next, longer)
		var carried: int = grown if next_dir == facing else 0
		_explore_pair(next, next_dir, carried, left - fee, longer, child_ok, gated, free)


static func _keep_shorter(found: Dictionary, cell: Vector2i, steps: PackedByteArray) -> void:
	var known: PackedByteArray = found.get(cell, PackedByteArray())
	if known.is_empty() or steps.size() < known.size():
		found[cell] = steps
