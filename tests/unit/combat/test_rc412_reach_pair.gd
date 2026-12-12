# 需求：REQ-M10-COMMAND   验收：无（RC-412：移动预览一次遍历出两张可达表，结果须与分别调用逐项相同）
# reach_pair() 与 reach()、reach(false) 逐项相同，含键的插入顺序与每格的方向序列；覆盖转向力、舵、帆、风向、
# 陆地阻挡与已走几步的组合。
extends GutTest


func test_pair_matches_separate_calls() -> void:
	var cases: int = 0
	for charge: int in [0, 30, 49, 50, 100]:
		for rudder: int in [10, 60, 100]:
			for sails: int in [20, 60, 120]:
				for wind_direction: int in [0, 2, 5]:
					for land: bool in [false, true]:
						for steps: int in [0, 2]:
							_check_case(charge, rudder, sails, wind_direction, land, steps)
							cases += 1
	assert_eq(cases, 540)


func _check_case(
	charge: int, rudder: int, sails: int, wind_direction: int, land: bool, steps: int
) -> void:
	var unit: BattleUnit = BattleUnit.new()
	unit.position = Vector2i(20, 24)
	unit.direction = 1
	unit.charge = charge
	unit.sails = sails
	unit.rudder = rudder
	var map: BattleMap = BattleMap.new()
	if land:
		for y: int in range(18, 30):
			map.tiles[y * BattleMap.WIDTH + 23] = 0x80
	var stats: CombatStats = CombatStats.new()
	stats.seamanship = 70
	stats.nav_level = 5
	var plan: MovePlan = MovePlan.new(unit, map, 3, wind_direction, stats)
	for index: int in steps:
		plan.append(plan.direction)
	var label: String = (
		"转向力%d 舵%d 帆%d 风%d 陆%s 步%d" % [charge, rudder, sails, wind_direction, land, steps]
	)
	var pair: Array[Dictionary] = plan.reach_pair()
	var gated: Dictionary = plan.reach()
	var free: Dictionary = plan.reach(false)
	assert_eq(pair[0].keys(), gated.keys(), label + " 看转向力：格与顺序")
	assert_eq(pair[0].values(), gated.values(), label + " 看转向力：路线")
	assert_eq(pair[1].keys(), free.keys(), label + " 不看转向力：格与顺序")
	assert_eq(pair[1].values(), free.values(), label + " 不看转向力：路线")
