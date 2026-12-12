# #73 / MOD10:INHERITED:AI_SCORE_PATH，中文AI表45FE6；顺序复用已核411A80..412045。
class_name AiScores
extends RefCounted

var flags: PackedByteArray = []
var attack: PackedByteArray = []
var threat: PackedByteArray = []
var _battle: BattleState
var _unit: BattleUnit
var _enemies: Array[BattleUnit] = []
var _weights: PackedByteArray
var _increment: int
var _ghost: BattleUnit
var _warned: bool = false


func _init() -> void:
	flags.resize(52 * 48)
	flags.fill(15)
	attack.resize(52 * 48)
	threat.resize(52 * 48)


func calculate(battle: BattleState, unit: BattleUnit, stats: CombatStats) -> void:
	_battle = battle
	_unit = unit
	_enemies = opponents(battle, unit.side)
	_weights = MovementRules.wind_weights(battle.wind_direction)
	_increment = MovementRules.turn_rate(unit.rudder, stats.seamanship, stats.nav_level)
	_ghost = BattleUnit.new()
	_ghost.cannon_range = unit.cannon_range
	_ghost.ammunition = unit.ammunition
	flags.fill(15)
	attack.fill(0)
	threat.fill(0)
	flags[index(unit.position)] |= 0x10
	for enemy: BattleUnit in _enemies:
		for y: int in range(maxi(0, enemy.position.y - 5), mini(48, enemy.position.y + 6)):
			for x: int in range(maxi(0, enemy.position.x - 5), mini(52, enemy.position.x + 6)):
				var point: Vector2i = Vector2i(x, y)
				var distance: int = CombatGeometry.distance(enemy.position, point)
				if distance == 0:
					continue
				if CombatGeometry.can_shoot(enemy, point):
					threat[index(point)] = IntOps.u8(
						threat[index(point)] + enemy.firepower[distance - 1]
					)
				if distance == 1:
					threat[index(point)] = IntOps.u8(threat[index(point)] + enemy.boarding_factor)
	# 中文13416..1343F当前格左/直/右；1320F..13217子格只按到达方向。
	for heading: int in [(unit.direction + 5) % 6, unit.direction, (unit.direction + 1) % 6]:
		_mark_attack(unit.position, heading)
	_reach(
		unit.position,
		unit.direction,
		unit.charge,
		MovementRules.budget(unit.sails, battle.wind_strength, stats.seamanship, stats.nav_level),
		0
	)
	for side: int in [unit.side % 2, unit.side % 2 + 2]:
		for friend: BattleUnit in battle.sides[side].units:
			_filter_friend(friend)


func _mark_attack(point: Vector2i, heading: int) -> void:
	if (_unit.orders & 3) == 0:
		return
	var preference: int = int((_unit.orders & 0x10) != 0)
	_ghost.position = point
	_ghost.direction = heading
	for enemy: BattleUnit in _enemies:
		var distance: int = CombatGeometry.distance(point, enemy.position)
		if distance > 0 and CombatGeometry.can_shoot(_ghost, enemy.position):
			_store(point, heading, IntOps.u8(enemy.firepower[distance - 1] * (1 + preference)))
		if distance == 1:
			_store(point, heading, IntOps.u8(enemy.boarding_factor * (2 - preference)))


func _store(point: Vector2i, direction: int, value: int) -> void:
	var slot: int = index(point)
	if value >= attack[slot]:
		attack[slot] = value
		flags[slot] = direction | 0x80  # >=覆盖，清掉可达10；不能用OR。


func _reach(point: Vector2i, direction: int, charge: int, budget: int, depth: int) -> void:
	if depth >= 10:
		_warn()
		return
	var next_charge: int = mini(100, charge + _increment)
	for next_dir: int in [(direction + 5) % 6, direction, (direction + 1) % 6]:
		var turning: bool = next_dir != direction
		var next: Vector2i = CombatGeometry.neighbor(point, next_dir)
		var fee: int = MovementRules.cost(
			direction, next_dir, _unit.sails, _unit.rudder, _weights[next_dir]
		)
		if (turning and next_charge < 50) or not _battle.map.available(next) or fee > budget:
			continue
		if fee == 0:
			_warn()
			continue
		_mark_attack(next, next_dir)
		flags[index(point)] |= 0x10  # 父格，不是叶格。
		_reach(next, next_dir, 0 if turning else next_charge, IntOps.u8(budget - fee), depth + 1)


func _filter_friend(friend: BattleUnit) -> void:
	if not friend.can_act():
		return
	var occupied: int = 0
	var remaining: Vector2i = Vector2i.ZERO
	for direction: int in 6:
		var point: Vector2i = CombatGeometry.neighbor(friend.position, direction)
		if not CombatGeometry.inside(point):
			continue
		if not _battle.map.available(point) and point != _unit.position:
			occupied += 1
		else:
			remaining = point
		if direction == friend.direction and (flags[index(point)] & 0x10):
			flags[index(point)] = 15
	if occupied == 5 and (flags[index(remaining)] & 0x10):
		flags[index(remaining)] = 15


func _warn() -> void:
	if not _warned:
		# TODO(needs-research): 非正常舵帆递归边界；不让损坏输入无限搜索。
		Diagnostics.warn(&"combat.score_unsafe_domain")
		_warned = true


static func opponents(battle: BattleState, side: int) -> Array[BattleUnit]:
	var first: int = (side + 1) % 2
	var result: Array[BattleUnit] = []
	result.append_array(battle.sides[first].units)
	result.append_array(battle.sides[first + 2].units)
	return result


static func index(point: Vector2i) -> int:
	return point.y * 52 + point.x
