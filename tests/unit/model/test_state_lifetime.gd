# 需求：REQ-M03-LIFETIME   验收：ACC-M03-LIFETIME
# M3-A：四舰队位、派生玩家舰队、缓存槽复用；来源 MOD03 dos-v6 fleet-four-overlay 与 dos-v2 缓存合同。
extends GutTest


func _bits(fleet: Fleet) -> Array[bool]:
	return [
		fleet.route_reserved_a,
		fleet.route_view_preserved,
		fleet.route_reserved_b,
		fleet.route_reserved_c
	]


func _set_bits(fleet: Fleet, value: bool) -> void:
	fleet.route_reserved_a = value
	fleet.route_view_preserved = value
	fleet.route_reserved_b = value
	fleet.route_reserved_c = value


## ACC-M03-LIFETIME-C02
func test_whole_word_target_and_npc_reset_clear_0100_but_view_reset_keeps_it() -> void:
	var fleet: Fleet = Fleet.new()
	var control: VoyageControl = VoyageControl.new()
	_set_bits(fleet, true)
	ControlRules.view_reset(fleet)
	assert_eq(_bits(fleet), [false, true, false, false])
	# CH3653F/3649C：整字4000/6000赋值清0100。
	for exact: bool in [false, true]:
		_set_bits(fleet, true)
		AutoPilotRules.select_target(fleet, control, Vector2i(10, 20), exact)
		assert_eq(_bits(fleet), [false, false, false, false])
		assert_eq(fleet.exact_target, exact)
	_set_bits(fleet, true)
	NpcMissionRules.clear_reserved(fleet)
	assert_eq(_bits(fleet), [false, false, false, false])


## ACC-M03-LIFETIME-C03
func test_four_fleet_bits_survive_save_load_as_raw_values() -> void:
	for pattern: int in 16:
		var data: Dictionary = SyntheticData.state_dict()
		var row: Dictionary = data["fleets"][0]
		row["route_reserved_a"] = pattern & 1 != 0
		row["route_view_preserved"] = pattern & 2 != 0
		row["route_reserved_b"] = pattern & 4 != 0
		row["route_reserved_c"] = pattern & 8 != 0
		var state: GameState = GameState.from_dict(data)
		assert_not_null(state)
		if state == null:
			return
		var loaded: GameState = GameState.from_dict(state.to_dict())
		assert_eq(
			_bits(loaded.fleets[0]),
			[pattern & 1 != 0, pattern & 2 != 0, pattern & 4 != 0, pattern & 8 != 0]
		)


## ACC-M03-LIFETIME-C15
func test_player_fleet_derives_from_hero_link_not_slot_zero() -> void:
	var data: Dictionary = SyntheticData.state_dict()
	var fleets: Array = data["fleets"]
	var first: Dictionary = fleets[0]
	var second: Dictionary = first.duplicate(true)
	second["slot"] = 5
	second["uid"] = 1005
	second["admiral_id"] = 1
	second["ships"] = []
	fleets.append(second)
	data["persons"][0]["fleet_uid"] = 1005
	var state: GameState = GameState.from_dict(data)
	assert_not_null(state)
	if state == null:
		return
	assert_eq(state.player_fleet().slot, 5)
	assert_eq(state.player_fleet().uid, 1005)
	# 读档后由人物字段重新派生，不保存独立“当前舰队”指针。
	var loaded: GameState = GameState.from_dict(state.to_dict())
	assert_eq(loaded.player_fleet().slot, 5)
	loaded.persons[0].fleet_link = Person.FleetLink.RESERVED_FE
	loaded.persons[0].fleet_uid = -1
	assert_null(loaded.player_fleet())


## ACC-M03-LIFETIME-C12
func test_used_ship_cache_moves_hit_to_front_and_evicts_oldest_on_fourth_port() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	state.used_ship_stock.clear()
	for port_id: int in [4, 5, 6]:
		var row: UsedShipStock = UsedShipStock.new()
		row.port_id = port_id
		row.ship_type_ids = [port_id, -1, -1, -1, -1]
		state.used_ship_stock.append(row)
	var rng: GameRng = GameRng.create_main(9)
	var hit: UsedShipStock = ShipyardStockRules.visit(state, data, 6, rng)
	assert_eq(hit.ship_type_ids, [6, -1, -1, -1, -1])
	assert_eq(rng.seed_state, 9)
	var order: Array[int] = []
	for row: UsedShipStock in state.used_ship_stock:
		order.append(row.port_id)
		assert_eq(row.id, order.size() - 1)
	assert_eq(order, [6, 4, 5])
	data._facilities = {
		"used": [{"id": 0, "values": [0, 255, 255, 255, 255, 255, 255, 255]}],
		"shared": [{"id": 0, "values": [0]}],
	}
	state.port(0).industry = 100
	state.port(0).commerce = 0
	state.port(0).ship_stock_selector = 0
	ShipyardStockRules.visit(state, data, 0, rng)
	order.clear()
	for row: UsedShipStock in state.used_ship_stock:
		order.append(row.port_id)
	# 满3条时插到最前并淘汰最久未访问的港口5。
	assert_eq(order, [0, 6, 4])
	assert_eq(state.used_ship_stock[2].id, 2)
