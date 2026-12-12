# 需求：REQ-M10-COMMAND   验收：无（用户 2026-11-05 定的现代化操作：只读查询，不改规则）
# 可达范围的每一格按序列 append 都走得通；费用和转向力门槛与 append 相同；查询不改计划。
extends GutTest


func _unit(charge: int) -> BattleUnit:
	var unit: BattleUnit = BattleUnit.new()
	unit.position = Vector2i(20, 24)
	unit.direction = 0
	unit.charge = charge
	unit.sails = 60
	unit.rudder = 60
	return unit


func _stats() -> CombatStats:
	var stats: CombatStats = CombatStats.new()
	stats.seamanship = 60
	stats.nav_level = 5
	return stats


func _plan(unit: BattleUnit, map: BattleMap) -> MovePlan:
	return MovePlan.new(unit, map, 3, 0, _stats())


func test_every_reached_cell_replays_through_append() -> void:
	var map: BattleMap = BattleMap.new()
	var unit: BattleUnit = _unit(60)
	var found: Dictionary = _plan(unit, map).reach()
	assert_gt(found.size(), 3)
	for cell: Vector2i in found:
		var plan: MovePlan = _plan(unit, map)
		var route: PackedByteArray = found[cell]
		for direction: int in route:
			assert_true(plan.append(direction), "路线第 %d 步" % direction)
		assert_eq(plan.point, cell)


func test_reach_does_not_change_plan() -> void:
	var plan: MovePlan = _plan(_unit(60), BattleMap.new())
	var budget: int = plan.remaining
	plan.reach()
	plan.reach(false)
	assert_eq(plan.count, 0)
	assert_eq(plan.remaining, budget)
	assert_eq(plan.point, Vector2i(20, 24))


func test_turn_gate_only_limits_turns() -> void:
	var map: BattleMap = BattleMap.new()
	var unit: BattleUnit = _unit(0)
	var plan: MovePlan = _plan(unit, map)
	var gated: Dictionary = plan.reach()
	var free: Dictionary = plan.reach(false)
	assert_gt(free.size(), gated.size(), "不看转向力时到得更多")
	for cell: Vector2i in gated:
		assert_true(free.has(cell))
	var left: Vector2i = CombatGeometry.neighbor(unit.position, 5)
	assert_false(gated.has(left), "积累不够不能一上来转向")
	assert_true(free.has(left))


func test_land_blocks_reach() -> void:
	var map: BattleMap = BattleMap.new()
	var ahead: Vector2i = CombatGeometry.neighbor(Vector2i(20, 24), 0)
	map.tiles[ahead.y * BattleMap.WIDTH + ahead.x] = 0xe0
	assert_false(_plan(_unit(60), map).reach().has(ahead))
