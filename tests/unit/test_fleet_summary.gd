# 需求：REQ-M07-SUMMARY   验收：ACC-M07-SUMMARY、ACC-X-WIDTH
extends GutTest


## ACC-M07-SUMMARY-C16
## ACC-M07-SUMMARY-C01、ACC-M07-SUMMARY-C05
func test_summary_queries_do_not_write_state_or_consume_random() -> void:
	var data: GameData = summary_data()
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	var service: FleetService = FleetService.new(state, data, EventBus.new())
	assert_true(service.has_method("get_fleet_summary"))
	if not service.has_method("get_fleet_summary"):
		return
	var before: Dictionary = state.to_dict()
	var summary: RefCounted = service.call("get_fleet_summary")
	assert_not_null(summary)
	var valid: bool = summary.get("valid")
	assert_true(valid)
	assert_eq(state.to_dict(), before)


## ACC-M07-SUMMARY-C17
## ACC-M07-SUMMARY-C02、ACC-X-WIDTH-C10
func test_summary_signed_product_and_unsigned_min() -> void:
	var path: String = "res://core/rules/fleet/summary_rules.gd"
	assert_true(ResourceLoader.exists(path))
	if not ResourceLoader.exists(path):
		return
	var script: GDScript = load(path)
	# 独立数值向量：-100*300=-30000, 商-300按u16比较而取300。
	var value: int = script.call("battles", 300, 150, 50, 5, 2, 0, 0)
	assert_eq(value, 310)


## ACC-M07-SUMMARY-C18
## ACC-M07-SUMMARY-C01、ACC-M07-SUMMARY-C02、ACC-M07-SUMMARY-C03、ACC-M07-SUMMARY-C04
## ACC-M07-CONDITION-C22、ACC-X-WIDTH-C10
func test_independent_summary_vectors_and_chinese_gun_tables() -> void:
	var oracle: Dictionary = JSON.parse_string(
		PackFiles.read_text("res://tests/oracles/fleet/summary.json")
	)
	var gun_a: Array = oracle["gun_tables"]["a"]
	var gun_b: Array = oracle["gun_tables"]["b"]
	for index: int in gun_a.size():
		var expected_a: int = gun_a[index]
		var expected_b: int = gun_b[index]
		assert_eq(CombatCoefficients.RANGES[index], expected_a)
		assert_eq(CombatCoefficients.STRENGTHS[index], expected_b)
	for vector: Dictionary in oracle["battle_vectors"]:
		var input: Dictionary = vector["input"]
		var expected: int = vector["expected"]["contribution"]
		var crew: int = input["crew"]
		var navigation: int = input["navigation_percent"]
		var lookout: int = input["lookout_percent"]
		var durability: int = input["durability"]
		var guns: int = input["guns"]
		var gun_type: int = input["gun_type"]
		var range_value: int = gun_a[gun_type]
		var strength: int = gun_b[gun_type]
		var vector_id: String = vector["id"]
		var actual: int = SummaryRules.battles(
			crew, navigation, lookout, durability, guns, range_value, strength
		)
		assert_eq(actual, expected, vector_id)
	var data: GameData = summary_data()
	for vector: Dictionary in oracle["summary_vectors"]:
		var rows: Array = vector["ships"]
		var vector_id: String = vector["id"]
		var state: GameState = vector_state(rows)
		var summary: FleetSummary = SummaryRules.evaluate(state, data)
		assert_true(summary.valid)
		for field: String in ["battles", "crew", "durability", "health"]:
			var actual: int = summary.get(field)
			var expected: int = vector["expected"][field]
			assert_eq(actual, expected, vector_id + ":" + field)
		var expected_guns: int = vector["expected"]["guns"]
		assert_eq(summary.cannons, expected_guns)


func vector_state(rows: Array) -> GameState:
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	var prototype: Dictionary = state.ships[0].to_dict()
	var inventory_prototype: Dictionary = state.inventories[0].to_dict()
	var descriptor_prototype: Dictionary = state.player_fleet().ships[0].to_dict()
	state.ships.clear()
	state.inventories.clear()
	state.player_fleet().ships.clear()
	for index: int in rows.size():
		var row: Dictionary = rows[index]
		var uid: int = row["uid"]
		var ship: Ship = Ship.from_dict(prototype)
		ship.uid = uid
		state.ships.append(ship)
		var inv: ShipInventory = ShipInventory.from_dict(inventory_prototype)
		inv.ship_uid = uid
		inv.crew_health = row["health"]
		inv.sailing_crew_percent = row["navigation_percent"]
		inv.secondary_crew_percent = row["lookout_percent"]
		state.inventories.append(inv)
		var desc: FleetShip = FleetShip.from_dict(descriptor_prototype)
		desc.slot = index
		desc.ship_uid = uid
		desc.crew = row["crew"]
		desc.cannons = row["guns"]
		desc.cannon_type = row["gun_type"]
		desc.durability = row["durability"]
		desc.rudder = row["tacking"]
		desc.sails = row["power"]
		var flags: int = row["flags"]
		desc.activity = (flags & 48) >> 4
		state.player_fleet().ships.append(desc)
	return state


## ACC-M07-SUMMARY-C19
## ACC-M07-SUMMARY-C01、ACC-M07-SUMMARY-C05
func test_panel_bottleneck_is_first_tied_active_and_uses_same_ship_fields() -> void:
	var data: GameData = summary_data()
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	var first: FleetShip = state.player_fleet().ships[0]
	first.sails = 0  # K07 panel的零分；并列取第一次严格小于。
	first.rudder = 42
	var second: FleetShip = FleetShip.from_dict(first.to_dict())
	second.slot = first.slot + 1
	second.rudder = 80
	state.player_fleet().ships.append(second)
	var summary: FleetSummary = SummaryRules.evaluate(state, data)
	assert_true(summary.valid)
	assert_eq(summary.tacking, 42)
	assert_eq(summary.power, 0)
	assert_eq(summary.bottleneck_ship_uid, first.ship_uid)
	first.activity = 2
	summary = SummaryRules.evaluate(state, data)
	assert_eq(summary.tacking, 80)
	assert_eq(
		summary.panel_speed, SpeedRules.panel_estimate([SummaryRules.project(state, data, second)])
	)


func summary_data() -> GameData:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var wind: Dictionary = JSON.parse_string(
		PackFiles.read_text("res://tests/oracles/navigation/wind.json")
	)
	assert_true(data._load_navigation(wind))
	var definition: Dictionary = data.rows_for_test(&"ship_types")[0]
	definition.merge({"min_crew": 10, "capacity": 100, "wind_matrix_column": 0}, true)
	var guns: Array[Dictionary] = []
	for index: int in 8:
		guns.append({"id": index, "cargo_weight": 0})
	data._facilities["guns"] = guns
	return data
