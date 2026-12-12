# 需求：REQ-M10-COMMAND   验收：ACC-M10-COMMAND
# #73：撤销残留尾、积累门与DFS路径；人工预期而非原版动态oracle。
extends GutTest


## ACC-M10-COMMAND-C30
func test_undo_preserves_old_tail_and_executor_uses_sentinel_not_count() -> void:
	var unit: BattleUnit = _boat()
	var map: BattleMap = BattleMap.new()
	map.tiles[10 * 52 + 10] = 0x21
	var plan: MovePlan = MovePlan.new(unit, map, 1, 0, _stats())
	assert_true(plan.append(0))
	assert_true(plan.append(0))
	var first_remaining: int = plan.remaining
	plan.undo()
	assert_eq(plan.count, 1)
	assert_eq(plan.point, Vector2i(10, 9))
	assert_eq(plan.path.slice(0, 3), PackedByteArray([0, 0, 15]))
	assert_gt(plan.remaining, first_remaining)
	var steps: Array[Vector2i] = PathRules.execute(unit, map, plan.path, plan.point, 50)
	assert_eq(steps, [Vector2i(10, 9), Vector2i(10, 8)])
	assert_eq(map.tiles[10 * 52 + 10], 1)
	assert_eq(map.tiles[8 * 52 + 10], 0x21)


## ACC-M10-COMMAND-C30
func test_plan_turn_gate_budget_and_full_undo_restore() -> void:
	var unit: BattleUnit = _boat()
	var stats: CombatStats = CombatStats.new()
	var plan: MovePlan = MovePlan.new(unit, BattleMap.new(), 1, 0, stats)
	assert_false(plan.append(1))
	assert_true(plan.append(0))
	assert_true(plan.append(0))
	assert_false(plan.append(0))
	plan.undo()
	plan.undo()
	assert_eq(plan.point, unit.position)
	assert_eq(plan.remaining, 10)
	assert_eq(plan.charge, 0)
	assert_eq(plan.count, 0)


## ACC-M10-COMMAND-C30
func test_path_respects_obstacle_and_charge_and_fixed_turn_in_place() -> void:
	var unit: BattleUnit = _boat()
	var map: BattleMap = BattleMap.new()
	var search: PathRules = PathRules.new()
	var path: PackedByteArray = search.find(unit, map, Vector2i(10, 8), 15, 1, 0, _stats())
	assert_eq(path.slice(0, 3), PackedByteArray([0, 0, 15]))
	map.tiles[9 * 52 + 10] = 0x84
	path = search.find(unit, map, Vector2i(10, 9), 15, 1, 0, _stats())
	assert_eq(path[0], 15)
	PathRules.execute(unit, map, PackedByteArray([1, 15]), unit.position, 30)
	assert_eq(unit.position, Vector2i(10, 10))
	assert_eq(unit.direction, 1)
	assert_eq(unit.charge, 30)


func _boat() -> BattleUnit:
	var result: BattleUnit = BattleUnit.new()
	result.position = Vector2i(10, 10)
	result.rudder = 100
	return result


func _stats() -> CombatStats:
	var result: CombatStats = CombatStats.new()
	result.seamanship = 100
	result.nav_level = 15
	return result
