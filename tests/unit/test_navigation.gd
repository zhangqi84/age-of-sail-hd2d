# 需求：REQ-M05-NAV   验收：ACC-M05-NAV、ACC-M05-SEAMS
extends GutTest


func number(value: Variant) -> int:
	var result: int = value
	return result


func read_json(name: String) -> Dictionary:
	var result: Dictionary = JSON.parse_string(
		PackFiles.read_text("res://tests/oracles/navigation/" + name + ".json")
	)
	return result


func ship() -> SailingShip:
	var result: SailingShip = SailingShip.new()
	result.crew = 120
	result.navigation_percent = 50
	result.minimum_crew = 45
	result.load = 400
	result.capacity = 800
	result.power = 65
	result.tacking = 80
	result.nav_level = 8
	result.seamanship = 80
	result.coefficient = 10
	return result


## ACC-M05-NAV-C02、ACC-M05-NAV-C33
func test_panel_two_frozen_low_word_stage_oracles_are_distinct_from_actual_speed() -> void:
	for example: Dictionary in read_json("panel")["examples"]:
		var value: SailingShip = ship()
		var inputs: Dictionary = example["input"]
		value.crew = inputs["crew"]
		value.load = inputs["load"]
		value.capacity = inputs["capacity"]
		value.coefficient = example["stages"]["wind"]
		var expected: Dictionary = example["stages"]
		for key: String in expected:
			expected[key] = number(expected[key])
		assert_eq(SpeedRules.panel_stages(value), expected)
	var value: SailingShip = ship()
	assert_eq(SpeedRules.panel_estimate([value]), 0)
	assert_eq(SpeedRules.actual_speed([value], 3, 0), 32)
	assert_eq(SpeedRules.actual_speed([value], 3, 4), 25)
	assert_eq(SpeedRules.dos_load_factor(327, 800), 140)
	assert_eq(SpeedRules.dos_load_factor(328, 800), 150, "DOS -100低16回绕；不是Windows139")
	# 中文367ED是180减商：100×8192低16为-32768，先取负会得140。
	assert_eq(SpeedRules.dos_load_factor(8192, 800), 150)
	value.wind_floor_disabled = true
	assert_eq(SpeedRules.actual_speed([value], 0, 0), 0)
	value.wind_floor_disabled = false
	assert_eq(SpeedRules.actual_speed([value], 0, 0), 32)
	value.coefficient = 0
	assert_eq(SpeedRules.actual_speed([value], 3, 0), 2)
	value.minimum_crew = 0
	assert_eq(SpeedRules.actual_speed([value], 3, 0), -1)


## ACC-M05-NAV-C03
func test_chinese_panel_table_keeps_version_specific_tail_and_rejects_extended_index() -> void:
	var data: GameData = GameData.new()
	assert_true(data._load_navigation(read_json("wind")))
	assert_eq(data.wind_coefficient(0, 0), 10)
	assert_eq(data.wind_coefficient(7, 7), 10)
	assert_eq(data.wind_coefficient(8, 18, true), 71)
	assert_eq(data.wind_coefficient(8, 20, true), 76)
	assert_eq(data.wind_coefficient(8, 22, true), 81)
	assert_eq(data.wind_coefficient(8, 24, true), 88)
	assert_eq(data.wind_coefficient(8, 25, true), -1)
	assert_eq(data.wind_coefficient(8, 0), -1)


## ACC-M05-NAV-C01
func test_motion_frozen_vector_extremes_and_single_fraction_crossing() -> void:
	var bytes: PackedByteArray = []
	bytes.resize(100 * 100)
	var map: WorldMapDef = WorldMapDef.new(100, 100, bytes)
	for row: Dictionary in read_json("vectors")["rows"]:
		var heading: int = row["heading"]
		var speed: int = row["speed"]
		var current: int = row["current"]
		var strength: int = row["strength"]
		var vector: Vector2i = (
			MoveRules.VECTORS[heading] * speed + MoveRules.VECTORS[current] * strength
		)
		assert_eq(vector, Vector2i(number(row["dx"]), number(row["dy"])))
		var fleet: Fleet = Fleet.new()
		fleet.world_x = 50
		fleet.world_y = 50
		fleet.fraction_x = 59
		fleet.fraction_y = 0
		assert_true(
			MoveRules.step(fleet, map, heading, speed, MoveRules.VECTORS[current] * strength)
		)
		# 正常[-47,106]域：独立整格坐标恒等式，不复用实现分支。
		assert_eq(fleet.world_x * 60 + fleet.fraction_x, 3059 + vector.x)
		assert_eq(fleet.world_y * 60 + fleet.fraction_y, 3000 + vector.y)


## ACC-M05-NAV-C04
func test_four_tiles_blocking_stop_and_direction_fallback() -> void:
	var tiles: PackedByteArray = []
	tiles.resize(100)
	tiles[33] = 0x34
	var map: WorldMapDef = WorldMapDef.new(10, 10, tiles)
	assert_false(MoveRules.passable(map, Vector2i(2, 2)), "右下阻塞也不能通过")
	assert_false(MoveRules.passable(map, Vector2i(-1, 0)))
	assert_false(MoveRules.passable(map, Vector2i(9, 9)))
	assert_true(MoveRules.passable(map, Vector2i(4, 4)))
	var fleet: Fleet = Fleet.new()
	fleet.world_x = 4
	fleet.world_y = 4
	assert_true(MoveRules.step(fleet, map, 8, 0, Vector2i(7, 7)))
	assert_eq(Vector2i(fleet.fraction_x, fleet.fraction_y), Vector2i.ZERO)
	assert_true(MoveRules.step(fleet, map, 2, 0, Vector2i(7, 7)))
	assert_eq(Vector2i(fleet.fraction_x, fleet.fraction_y), Vector2i(7, 7))


## ACC-M05-NAV-C06、ACC-M05-SEAMS-C18、ACC-M03-LIFETIME-C04
func test_control_operations_preserve_opaque_route_bits_and_legal_cursor() -> void:
	var fleet: Fleet = Fleet.new()
	var control: VoyageControl = VoyageControl.new()
	for bits: int in 16:
		fleet.route_reserved_a = bits & 1 != 0
		fleet.route_view_preserved = bits & 2 != 0
		fleet.route_reserved_b = bits & 4 != 0
		fleet.route_reserved_c = bits & 8 != 0
		var before: Dictionary = fleet.to_dict()
		control.auto_navigation = true
		control.anchored = true
		assert_true(ControlRules.manual(control, fleet, 2))
		before["heading"] = 2
		assert_eq(fleet.to_dict(), before)
		assert_false(control.anchored)
		assert_false(control.auto_navigation)
		ControlRules.view_reset(fleet)
		assert_eq(fleet.route_view_preserved, bits & 2 != 0)
		assert_false(fleet.route_reserved_a or fleet.route_reserved_b or fleet.route_reserved_c)
	fleet.route_slot = 4
	assert_eq(ControlRules.route_cursor(fleet), -1)
	control.auto_navigation = true
	ControlRules.toggle_anchor(control)
	assert_true(control.anchored)
	assert_false(control.auto_navigation)


## ACC-M05-NAV-C05
func test_local_edge_pin_direction_and_region_failure_fraction_commit() -> void:
	var bytes: PackedByteArray = []
	bytes.resize(2160 * 1080)
	bytes[4 * 2160 + 6] = 0x34
	var map: WorldMapDef = WorldMapDef.new(2160, 1080, bytes)
	var fleet: Fleet = Fleet.new()
	fleet.world_x = 4
	fleet.world_y = 4
	fleet.fraction_x = 59
	assert_true(MoveRules.attempt(fleet, map, Vector2i(1, 1)))
	assert_eq(Vector2i(fleet.world_x, fleet.world_y), Vector2i(4, 4))
	assert_eq(Vector2i(fleet.fraction_x, fleet.fraction_y), Vector2i(59, 1))
	fleet.world_x = 718
	fleet.world_y = 4
	fleet.fraction_x = 59
	assert_true(MoveRules.attempt(fleet, map, Vector2i(1, 1)))
	assert_eq(Vector2i(fleet.world_x, fleet.world_y), Vector2i(720, 4))
	assert_eq(Vector2i(fleet.fraction_x, fleet.fraction_y), Vector2i(0, 2))
	bytes[4 * 2160 + 720] = 0x34
	map = WorldMapDef.new(2160, 1080, bytes)
	fleet.world_x = 718
	fleet.fraction_x = 59
	assert_false(MoveRules.attempt(fleet, map, Vector2i(2, 1)))
	assert_eq(fleet.world_x, 718)
	assert_eq(fleet.fraction_x, 1, "切区失败不事务回滚分数")


## ACC-M05-NAV-C06、ACC-M05-SEAMS-C13、ACC-M03-LIFETIME-C02
func test_view_reset_preserves_only_0100_and_sets_4000() -> void:
	var fleet: Fleet = Fleet.new()
	fleet.route_slot = 3
	fleet.route_filled = [true, true, true, true]
	fleet.route_view_preserved = true
	fleet.route_reserved_a = true
	fleet.route_reserved_b = true
	fleet.route_reserved_c = true
	fleet.reset_step = true
	fleet.route_reaches_destination = true
	fleet.exact_target = true
	fleet.waypoint_active = true
	ControlRules.view_reset(fleet)
	assert_eq(fleet.route_slot, 0)
	assert_eq(fleet.route_filled, [false, false, false, false])
	assert_true(fleet.route_view_preserved)
	assert_true(fleet.rebuild_route)
	assert_false(fleet.reset_step or fleet.route_reaches_destination or fleet.exact_target)
	assert_false(fleet.waypoint_active or fleet.route_reserved_a or fleet.route_reserved_b)
	assert_false(fleet.route_reserved_c)


## ACC-M05-NAV-C09
func test_manual_heading_accepts_only_eight_directions_and_rejection_writes_nothing() -> void:
	for heading: int in 8:
		var fleet: Fleet = Fleet.new()
		var control: VoyageControl = VoyageControl.new()
		control.anchored = true
		control.auto_navigation = true
		assert_true(ControlRules.manual(control, fleet, heading))
		assert_eq(fleet.heading, heading)
		assert_false(control.anchored or control.auto_navigation, "手动改向清锚与自动位")
	for heading: int in [-1, 8, 255]:
		var fleet: Fleet = Fleet.new()
		fleet.heading = 3
		var control: VoyageControl = VoyageControl.new()
		control.anchored = true
		control.auto_navigation = true
		var before: Dictionary = fleet.to_dict()
		assert_false(ControlRules.manual(control, fleet, heading))
		assert_eq(fleet.to_dict(), before)
		assert_true(control.anchored and control.auto_navigation, "拒绝不改控制位")


## ACC-M05-SEAMS-C13
func test_opaque_route_bits_survive_save_dictionary_and_whole_word_reset_clears_them() -> void:
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	var fleet: Fleet = state.player_fleet()
	fleet.route_view_preserved = true
	fleet.route_reserved_a = true
	fleet.route_reserved_b = true
	fleet.route_reserved_c = true
	var restored: Fleet = GameState.from_dict(state.to_dict()).player_fleet()
	# 0100及0008/0400/1000导入后原样保留，不擅自清零。
	assert_true(restored.route_view_preserved)
	assert_true(restored.route_reserved_a and restored.route_reserved_b)
	assert_true(restored.route_reserved_c)
	ControlRules.view_reset(restored)
	assert_true(restored.route_view_preserved, "视区重置只保留0100")
	assert_false(restored.route_reserved_a or restored.route_reserved_b)
	assert_false(restored.route_reserved_c)
	var control: VoyageControl = VoyageControl.new()
	AutoPilotRules.select_target(restored, control, Vector2i(5, 6), true)
	assert_false(restored.route_view_preserved, "整字写4000/6000清除0100")
	assert_true(restored.exact_target)


## #1904：主轴保持原格内速度，次轴按比例四舍五入，再叠加海流。碰撞仍逐步检查 2×2。
func test_free_course_keeps_fraction_current_and_collision() -> void:
	var tiles: PackedByteArray = []
	tiles.resize(100)
	var fleet: Fleet = Fleet.new()
	fleet.world_x = 4
	fleet.world_y = 4
	fleet.fraction_x = 50
	fleet.fraction_y = 20
	var map: WorldMapDef = WorldMapDef.new(10, 10, tiles)
	assert_true(MoveRules.step(fleet, map, 2, 18, Vector2i(-2, 1), Vector2i(1024, -256)))
	assert_eq(Vector2i(fleet.world_x, fleet.world_y), Vector2i(5, 4))
	assert_eq(Vector2i(fleet.fraction_x, fleet.fraction_y), Vector2i(6, 16))
	assert_false(MoveRules.step(fleet, map, 2, 40, Vector2i.ZERO, Vector2i(1025, 0)))
	tiles.fill(0x34)
	map = WorldMapDef.new(10, 10, tiles)
	fleet.fraction_x = 59
	assert_false(MoveRules.step(fleet, map, 2, 20, Vector2i.ZERO, Vector2i(1024, 256)))
	assert_eq(Vector2i(fleet.world_x, fleet.world_y), Vector2i(5, 4))
	assert_eq(Vector2i(fleet.fraction_x, fleet.fraction_y), Vector2i(59, 16))
