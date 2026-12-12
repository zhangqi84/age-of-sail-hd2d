# 需求：REQ-M06-SERVICE   验收：ACC-M06-SERVICE、ACC-X-STAGED-CANCEL
extends GutTest


func document() -> Dictionary:
	var result: Dictionary = {"schema": "facilities", "schema_version": 1}
	for family: String in ["drinks", "used", "build", "shared", "guns"]:
		var rows: Array[Dictionary] = []
		var count: int = {"drinks": 14, "used": 11, "build": 11, "shared": 1, "guns": 7}[family]
		for index: int in count:
			var row: Dictionary = {"id": index, "price": 3, "name_text_id": "ui:test"}
			if family == "guns":
				row = {"id": index + 1, "cargo_weight": 20, "price": 360}
			elif family != "drinks":
				var values: Array[int] = []
				values.resize(18 if family == "shared" else 8)
				row = {"id": index, "values": values, "source_id": "synthetic"}
			rows.append(row)
		result[family] = rows
	return result


## ACC-M06-SERVICE-C35
func test_full_family_validation_and_read_copy_isolation() -> void:
	var data: GameData = GameData.new()
	var value: Dictionary = document()
	assert_true(data._load_facilities(value))
	value["guns"][0]["cargo_weight"] = 999
	assert_eq(data.gun_cargo_weight(1), 20)
	var models: Array[int] = data.shipyard_models("used", 0)
	models[0] = 12
	assert_eq(data.shipyard_models("used", 0)[0], 0)
	for broken: String in ["fraction", "bool", "missing", "id", "width", "empty_text"]:
		value = document()
		match broken:
			"fraction":
				value["guns"][0]["cargo_weight"] = 1.5
			"bool":
				value["drinks"][0]["price"] = true
			"missing":
				value.erase("shared")
			"id":
				value["used"][0]["id"] = 1
			"width":
				value["shared"][0]["values"] = [0]
			"empty_text":
				value["drinks"][0]["name_text_id"] = ""
		assert_false(data._load_facilities(value), broken)
		assert_eq(data.gun_cargo_weight(1), 20, "失败不破坏上次有效表")


## ACC-M06-SERVICE-C35
func test_cannon_load_oracle_and_signed_low_word() -> void:
	var oracle: Dictionary = JSON.parse_string(
		PackFiles.read_text("res://tests/oracles/fleet/gun_cargo_weight.json")
	)
	var inventory: ShipInventory = ShipInventory.new()
	inventory.food = 19
	inventory.water = 29
	inventory.materials = 3
	inventory.ammunition = 4
	inventory.cargo_goods_ids = [0, -1]
	inventory.cargo_amounts = [7, 100]
	var desc: FleetShip = FleetShip.new()
	desc.crew = 10
	desc.cannons = 10
	var expected: Array[int] = [27, 47, 40, 37, 42, 38, 31, 42]
	for index: int in 8:
		var weight: int = oracle["cargo_weights"][index]
		assert_eq(ShipLoadRules.calculate(inventory, desc, weight), expected[index])
	desc.cannons = 2
	assert_eq(ShipLoadRules.calculate(inventory, desc, 32767), 27, "低16=-2，向零/10=0")


## ACC-M06-SHIPYARD-C01、ACC-M03-RNG-C15、ACC-M03-LIFETIME-C12、ACC-X-RNG-BOUND-C06
func test_stock_single_local_candidate_still_advances_three_dos_draws_and_cache_does_not() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	state.used_ship_stock.clear()
	state.port(0).industry = 1
	state.port(0).commerce = 0
	state.port(0).ship_stock_selector = 0
	data._facilities = {
		"used": [{"id": 0, "values": [0, 255, 255, 255, 255, 255, 255, 255]}],
		"shared": [{"id": 0, "values": [0]}],
	}
	var rng: GameRng = state.rng.main
	rng.seed_state = 42
	rng.set_trace(true)
	var stock: UsedShipStock = ShipyardStockRules.visit(state, data, 0, rng)
	assert_eq(stock.ship_type_ids, [0, 0, 0, 0, 0])
	assert_eq(rng.trace().size(), 5)
	assert_ne(rng.seed_state, 42, "DOS R1推进；不能照搬Windows冻结seed不变")
	var seed: int = rng.seed_state
	assert_same(ShipyardStockRules.visit(state, data, 0, rng), stock)
	assert_eq(rng.seed_state, seed)
	assert_eq(rng.trace().size(), 5)
