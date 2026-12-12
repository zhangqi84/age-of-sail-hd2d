# 需求：REQ-M07-CONDITION   验收：ACC-M07-CONDITION
extends GutTest


## ACC-M07-CONDITION-C01
func test_ratio_arrows_preserve_sum_and_rounding_remainder() -> void:
	var inventory: ShipInventory = ShipInventory.new()
	inventory.sailing_crew_percent = 50
	inventory.secondary_crew_percent = 0
	assert_true(CrewRules.adjust_ratio(inventory, 0, 1))
	assert_eq(CrewRules.ratios(inventory), [51, 0, 49])
	assert_true(CrewRules.adjust_ratio(inventory, 0, -1))
	assert_eq(CrewRules.ratios(inventory), [50, 1, 49])
	assert_eq(CrewRules.distribution(3, inventory), [1, 0, 2])
	assert_false(CrewRules.adjust_ratio(inventory, 2, 2))


## ACC-M07-CONDITION-C06
func test_reassign_health_uses_pool_and_commits_each_step() -> void:
	var desc: FleetShip = FleetShip.new()
	desc.crew = 10
	var inventory: ShipInventory = ShipInventory.new()
	inventory.crew_health = 100
	var pool: CrewRules = CrewRules.new(10, 60)
	assert_true(pool.assign(desc, inventory, 15, 20))
	assert_eq(inventory.crew_health, 86)
	assert_eq(pool.people, 5)
	assert_eq(pool.health, 60)
	assert_true(pool.assign(desc, inventory, 0, 20))
	assert_eq(pool.people, 20)
	assert_eq(pool.health, 79)
	assert_eq(inventory.crew_health, 0)
	assert_false(pool.assign(desc, inventory, 21, 20))
	assert_eq(desc.crew, 0)


## ACC-M07-CONDITION-C10
func test_frozen_cross_ship_loss_width_cases() -> void:
	# donor-width-cases SHA15a77aade965bf36978f3bc94dd0782b77bb6fe5b0b0ad4112eae923bd4b4848。
	for raw: Array in [[20, 100, 1], [21, 100, 0], [21, 200, 200], [50, 100, 100], [100, 500, 256]]:
		var row: Array[int] = []
		row.assign(raw)
		assert_eq(SupplyRules.low_health_loss(row[0], row[1]), row[2])


## ACC-M07-CONDITION-C08、ACC-M07-CONDITION-C22
func test_supply_own_stock_does_not_top_up_and_zero_crew_still_consumes() -> void:
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	var desc: FleetShip = state.player_fleet().ships[0]
	var inventory: ShipInventory = ShipRules.inventory(state, desc.ship_uid)
	desc.crew = 100
	inventory.food = 1
	inventory.crew_health = 100
	state.party.food_percent = 100
	state.person(inventory.captain_id).leadership = 100
	SupplyRules.consume_resource(state, &"food", 100, false)
	assert_eq(inventory.food, 0)
	assert_eq(inventory.crew_health, 100)
	desc.crew = 0
	inventory.food = 10
	SupplyRules.consume_resource(state, &"food", 0, false)
	assert_eq(inventory.food, 9)
	assert_eq(CrewRules.fleet_health(state), 0)


## ACC-M07-CONDITION-C11
func test_donor_health_and_receiver_loss_are_distinct() -> void:
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var receiver: FleetShip = state.player_fleet().ships[0]
	var recv_inv: ShipInventory = ShipRules.inventory(state, receiver.ship_uid)
	var donor_uid: int = ShipRules.acquire(state, data, 0)
	var donor: FleetShip = ShipRules.descriptor(state, donor_uid)
	donor.activity = 1
	donor.crew = 0
	var donor_inv: ShipInventory = ShipRules.inventory(state, donor_uid)
	donor_inv.captain_id = 0
	state.person(0).leadership = 0
	donor_inv.food = 200
	donor_inv.crew_health = 10
	receiver.crew = 200
	recv_inv.food = 0
	recv_inv.crew_health = 21
	SupplyRules.consume_resource(state, &"food", 100, false)
	assert_eq(receiver.crew, 0)
	assert_eq(recv_inv.crew_health, 21)
	assert_eq(donor_inv.food, 0)


## ACC-M07-CONDITION-C23
func test_diseases_do_not_generate_occurrence_and_zero_crew_consumes_rng() -> void:
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	var desc: FleetShip = state.player_fleet().ships[0]
	var inventory: ShipInventory = ShipRules.inventory(state, desc.ship_uid)
	inventory.food = 12
	inventory.water = 15
	var rng: GameRng = GameRng.create_main(1)
	rng.set_trace(true)
	SupplyRules.apply_disease(state, &"rats", rng)
	assert_eq(inventory.food, 2)
	assert_eq(inventory.water, 15)
	assert_eq(rng.trace().size(), 0)
	desc.crew = 0
	SupplyRules.apply_disease(state, &"scurvy", rng)
	assert_eq(rng.trace().size(), 1)
	assert_eq(rng.trace()[0].bound, 2)
	assert_eq(desc.crew, 0)


## ACC-M07-CONDITION-C12
func test_no_resource_applies_loss_only_below_twenty_after_reduction() -> void:
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	var desc: FleetShip = state.player_fleet().ships[0]
	var inventory: ShipInventory = ShipRules.inventory(state, desc.ship_uid)
	inventory.food = 0
	desc.crew = 100
	inventory.crew_health = 36
	SupplyRules.consume_resource(state, &"food", 100, false)
	assert_eq(inventory.crew_health, 20)
	assert_eq(desc.crew, 100)
	SupplyRules.consume_resource(state, &"food", 100, false)
	assert_eq(inventory.crew_health, 4)
	assert_eq(desc.crew, 83)
