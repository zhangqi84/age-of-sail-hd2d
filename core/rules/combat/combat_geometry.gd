# #73 / MOD10:MAP:CANNON_BOARDING；中文六邻DS9C06/file46F56。
class_name CombatGeometry
extends RefCounted

const NEIGHBORS: Array[Vector3i] = [
	Vector3i(0, -1, -1),
	Vector3i(1, -1, 0),
	Vector3i(1, 0, 1),
	Vector3i(0, 1, 1),
	Vector3i(-1, 0, 1),
	Vector3i(-1, -1, 0)
]


static func neighbor(point: Vector2i, direction: int) -> Vector2i:
	var delta: Vector3i = NEIGHBORS[direction % 6]
	return point + Vector2i(delta.x, delta.y if (point.x & 1) == 0 else delta.z)


static func inside(point: Vector2i) -> bool:
	return point.x >= 0 and point.x < 52 and point.y >= 0 and point.y < 48


static func distance(first: Vector2i, second: Vector2i) -> int:
	var dx: int = absi(first.x - second.x)
	var dy: int = absi((first.x & 1) + 2 * first.y - (second.x & 1) - 2 * second.y)
	return IntOps.div_trunc(maxi(dx, dy) + dx, 2)


## DOS中文射界合同：射线遮挡不是条件；调用者负责敌我、身份与存活门。
static func can_shoot(unit: BattleUnit, target: Vector2i) -> bool:
	var range_used: int = distance(unit.position, target)
	if unit.ammunition == 0 or range_used > unit.cannon_range or range_used == 1:
		return false
	var dx: int = absi(unit.position.x - target.x)
	var source_y: int = (unit.position.x & 1) + 2 * unit.position.y
	var target_y: int = (target.x & 1) + 2 * target.y
	var dy: int = absi(source_y - target_y)
	if unit.direction % 3 == 0:
		return dy <= dx
	if dx > dy:
		return false
	if unit.position.x == target.x:
		return true
	if unit.direction % 3 == 1:
		return (
			(target.x < unit.position.x and target_y <= source_y)
			or (target.x > unit.position.x and target_y >= source_y)
		)
	return (
		(target.x < unit.position.x and target_y >= source_y)
		or (target.x > unit.position.x and target_y <= source_y)
	)


static func edge(point: Vector2i) -> bool:
	return inside(point) and (point.x in [0, 51] or point.y in [0, 47])
