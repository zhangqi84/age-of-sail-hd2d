# 需求：REQ-M10-COMMAND   验收：ACC-M10-COMMAND
# #73：中文46F56六邻、12945/12992预算；独立立方坐标检验距离。
extends GutTest


## ACC-M10-COMMAND-C31
func test_neighbors_are_symmetric_and_match_cube_distance() -> void:
	for x: int in 8:
		for y: int in 8:
			var point: Vector2i = Vector2i(x, y)
			for direction: int in 6:
				var next: Vector2i = CombatGeometry.neighbor(point, direction)
				assert_eq(CombatGeometry.neighbor(next, (direction + 3) % 6), point)
				assert_eq(CombatGeometry.distance(point, next), 1)
			for other_x: int in 8:
				var other: Vector2i = Vector2i(other_x, 3)
				var a: Vector3i = _cube(point)
				var b: Vector3i = _cube(other)
				var delta: Vector3i = a - b
				assert_eq(
					CombatGeometry.distance(point, other),
					maxi(absi(delta.x), maxi(absi(delta.y), absi(delta.z)))
				)


## ACC-M10-COMMAND-C31
func test_cannon_broadside_range_and_no_line_of_sight() -> void:
	var boat: BattleUnit = BattleUnit.new()
	boat.position = Vector2i(10, 10)
	boat.ammunition = 1
	boat.cannon_range = 5
	boat.direction = 0
	assert_false(CombatGeometry.can_shoot(boat, Vector2i(10, 11)))
	assert_false(CombatGeometry.can_shoot(boat, Vector2i(10, 12)))
	assert_true(CombatGeometry.can_shoot(boat, Vector2i(12, 10)))
	assert_false(CombatGeometry.can_shoot(boat, Vector2i(16, 10)))
	for direction: int in 6:
		boat.direction = direction
		var second: BattleUnit = BattleUnit.new()
		second.position = boat.position
		second.ammunition = 1
		second.cannon_range = 5
		second.direction = (direction + 3) % 6
		for x: int in range(5, 16):
			for y: int in range(5, 16):
				assert_eq(
					CombatGeometry.can_shoot(boat, Vector2i(x, y)),
					CombatGeometry.can_shoot(second, Vector2i(x, y))
				)
	boat.ammunition = 0
	assert_false(CombatGeometry.can_shoot(boat, Vector2i(12, 10)))


## ACC-M10-COMMAND-C30
func test_budget_costs_wind_and_turn_charge() -> void:
	assert_eq(MovementRules.budget(100, 8, 100, 15), 25)
	assert_eq(MovementRules.budget(0, 1, 0, 0), 10)
	assert_eq(MovementRules.budget(50, 3, 40, 1), 11)
	assert_eq(MovementRules.turn_rate(100, 100, 15), 100)
	assert_eq(MovementRules.turn_rate(50, 80, 1), 21)
	assert_eq(MovementRules.wind_weights(2), PackedByteArray([3, 2, 1, 2, 3, 4]))
	assert_eq(MovementRules.cost(0, 0, 100, 100, 4), 9)
	assert_eq(MovementRules.cost(0, 1, 100, 100, 4), 5)
	assert_eq(MovementRules.cost(0, 1, 100, 0, 4), 10)


func _cube(point: Vector2i) -> Vector3i:
	var q: int = point.x
	var r: int = point.y - (point.x - (point.x & 1)) / 2
	return Vector3i(q, r, -q - r)
