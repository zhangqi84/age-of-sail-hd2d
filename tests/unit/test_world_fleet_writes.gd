# 需求：REQ-M07-SHIPS、REQ-M07-PEOPLE、REQ-M07-CONDITION
# 验收：ACC-M07-SHIPS、ACC-M07-PEOPLE、ACC-M07-CONDITION
extends GutTest


func service() -> FleetService:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	return FleetService.new(GameState.from_dict(data.initial_state()), data, EventBus.new())


# 验收：ACC-M07-CONDITION
## ACC-M08-WEATHER-C21
func test_condition_commit_is_validated_before_any_write_and_has_no_random() -> void:
	var fleet: FleetService = service()
	var desc: FleetShip = fleet.descriptor(2000)
	var before: Dictionary = desc.to_dict()
	fleet.state.rng.main.set_trace(true)
	assert_false(fleet.apply_ship_condition(2000, {"durability": 25, "max_durability": 256}))
	assert_eq(desc.to_dict(), before)
	assert_true(
		fleet.apply_ship_condition(
			2000, {"durability": 25, "max_durability": 79, "rudder": 0, "sails": 3}
		)
	)
	assert_eq(desc.durability, 25)
	assert_eq(desc.max_durability, 79)
	assert_eq(desc.rudder, 0)
	assert_eq(desc.sails, 3)
	assert_eq(fleet.state.rng.main.trace().size(), 0)


# 验收：ACC-M07-SHIPS
## ACC-M07-PEOPLE-C36、ACC-M08-WEATHER-C20
func test_named_ship_loss_restores_first_roster_slot_before_release() -> void:
	var fleet: FleetService = service()
	var captain: Person = fleet.state.person(1)
	captain.post = Person.Post.CAPTAIN
	fleet.state.inventories[0].captain_id = 1
	fleet.state.party.person_ids.fill(-1)
	fleet.state.party.person_ids[2] = 1
	fleet.state.party.person_ids[5] = 1
	var at_release: Array[int] = []
	var observer: Callable = func(event: GameEvent) -> void:
		if event.type == &"fleet.ship_released":
			at_release.assign(fleet.state.party.person_ids)
	fleet.events.emitted.connect(observer)
	assert_true(fleet.set_weather_roster(2, -1))
	assert_eq(fleet.state.party.person_ids[2], -1)
	assert_true(fleet.set_weather_roster(2, captain.id))
	assert_true(fleet.release_weather_ship(2000, true))
	fleet.events.emitted.disconnect(observer)
	assert_eq(at_release[2], 1)
	assert_eq(at_release[5], 1)
	assert_eq(fleet.state.party.person_ids[2], 1)
	assert_eq(captain.post, Person.Post.UNASSIGNED)
	assert_null(fleet.state.ship(2000))


# 验收：ACC-M07-SHIPS
## ACC-M07-PEOPLE-C36、ACC-M08-WEATHER-C20
func test_generic_ship_loss_clears_first_roster_and_membership_before_release() -> void:
	var fleet: FleetService = service()
	var captain: Person = fleet.state.person(1)
	captain.post = Person.Post.CAPTAIN
	captain.port_id = 4
	captain.fleet_interaction_eligible = true
	fleet.state.inventories[0].captain_id = 1
	fleet.state.party.person_ids.fill(-1)
	fleet.state.party.person_ids[2] = 1
	fleet.state.rng.main.set_trace(true)
	assert_true(fleet.release_weather_ship(2000, false))
	assert_eq(fleet.state.party.person_ids[2], -1)
	assert_eq(captain.port_id, -1)
	assert_false(captain.fleet_interaction_eligible)
	assert_eq(captain.post, Person.Post.CAPTAIN, "generic已移出roster，不执行在册船长改派")
	assert_eq(fleet.state.rng.main.trace().size(), 0)


# 验收：ACC-M07-SHIPS
## ACC-M08-WEATHER-C20
func test_ship_loss_cannot_release_hero_or_invalid_uid() -> void:
	var fleet: FleetService = service()
	assert_false(fleet.release_weather_ship(2000, true))
	assert_false(fleet.release_weather_ship(-1, false))
	assert_not_null(fleet.state.ship(2000))


# 验收：ACC-M07-PEOPLE
## ACC-M08-WEATHER-C29
func test_event_casualty_keeps_health_and_inventory_writes_validate_atomically() -> void:
	var fleet: FleetService = service()
	var inventory: ShipInventory = fleet.state.inventories[0]
	inventory.crew_health = 67
	assert_true(fleet.set_casualty_crew(2000, 0))
	assert_eq(inventory.crew_health, 67)
	assert_false(fleet.set_casualty_crew(2000, 65536))
	var before: Dictionary = inventory.to_dict()
	assert_false(fleet.apply_world_inventory(2000, {"water": 25, "food": -1}))
	assert_eq(inventory.to_dict(), before)
	assert_true(fleet.apply_world_inventory(2000, {"food": 35, "crew_health": 255}))
	assert_eq(inventory.food, 35)
	assert_eq(inventory.crew_health, 255)


# 验收：ACC-M07-SHIPS
## ACC-M08-WEATHER-C29
func test_event_vanish_keeps_ship_and_cargo_but_releases_captain_duty() -> void:
	var fleet: FleetService = service()
	var inventory: ShipInventory = fleet.state.inventories[0]
	inventory.captain_id = 1
	inventory.food = 500
	inventory.cargo_goods_ids[0] = 2
	inventory.cargo_amounts[0] = 3
	fleet.state.person(1).post = Person.Post.CAPTAIN
	assert_true(fleet.deactivate_event_ship(2000))
	assert_not_null(fleet.state.ship(2000))
	assert_eq(fleet.descriptor(2000).activity, 0)
	assert_eq(inventory.captain_id, -1)
	assert_eq(fleet.state.person(1).post, Person.Post.UNASSIGNED)
	assert_eq(inventory.food, 500)
	assert_eq(inventory.cargo_amounts[0], 3)


# 验收：ACC-M07-PEOPLE
## ACC-M08-WEATHER-C29
func test_event_goods_and_person_writers_touch_only_declared_fields_without_random() -> void:
	var fleet: FleetService = service()
	var inventory: ShipInventory = fleet.state.inventories[0]
	inventory.cargo_goods_ids.fill(2)
	inventory.cargo_amounts.fill(12)
	inventory.food = 30
	inventory.water = 20
	inventory.materials = 10
	inventory.ammunition = 5
	fleet.state.rng.main.set_trace(true)
	assert_true(fleet.clear_event_goods(2000))
	assert_eq(inventory.cargo_goods_ids, [-1, -1, -1, -1, -1])
	assert_eq(inventory.cargo_amounts, [0, 0, 0, 0, 0])
	assert_eq(
		[inventory.food, inventory.water, inventory.materials, inventory.ammunition],
		[30, 20, 10, 5]
	)
	assert_false(fleet.apply_world_person(0, {"luck": 10, "charm": -1}))
	assert_false(fleet.apply_world_person(0, {"luck": 10, "charm": 256}))
	assert_true(fleet.apply_world_person(0, {"luck": 10, "charm": 100}))
	assert_eq(fleet.state.person(0).luck, 10)
	assert_eq(fleet.state.person(0).charm, 100)
	assert_eq(fleet.state.rng.main.trace().size(), 0)


# 验收：ACC-M07-PEOPLE
func test_plunder_byte_charm_roundtrips_without_widening_other_abilities() -> void:
	var fleet: FleetService = service()
	assert_true(fleet.apply_world_person(0, {"charm": 254, "luck": 0}))
	var saved: Dictionary = JSON.parse_string(JSON.stringify(fleet.state.to_dict()))
	var restored: GameState = GameState.from_dict(saved)
	assert_not_null(restored)
	if restored != null:
		assert_eq(restored.person(0).charm, 254)
		assert_eq(restored.person(0).luck, 0)
	var before: Dictionary = fleet.state.person(0).to_dict()
	assert_false(fleet.apply_world_person(0, {"charm": 255, "luck": 101}))
	assert_eq(fleet.state.person(0).to_dict(), before)
