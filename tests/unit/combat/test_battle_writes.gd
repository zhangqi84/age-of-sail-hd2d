# 需求：REQ-M10-RESULT   验收：ACC-M10-RESULT
# #76批准6207376700：跨领域提交先校验整条记录，不复算K12公式。
extends GutTest

var state: GameState
var fleet: FleetService
var data: GameData


func before_each() -> void:
	data = GameData.load_from(SyntheticData.write_package())
	state = GameState.from_dict(data.initial_state())
	fleet = FleetService.new(state, data, EventBus.new())


## ACC-M10-RESULT-C35
func test_ship_uid_and_field_bounds_reject_without_partial_write() -> void:
	var owner: Fleet = state.player_fleet()
	var desc: FleetShip = owner.ships[0]
	var original: Dictionary = desc.to_dict()
	assert_false(fleet.commit_battle_ship(owner.uid, desc.uid, desc.ship_uid + 100, {"crew": 3}))
	assert_false(
		fleet.commit_battle_ship(owner.uid, desc.uid, desc.ship_uid, {"crew": 3, "sails": 256})
	)
	assert_eq(desc.to_dict(), original)
	assert_true(
		fleet.commit_battle_ship(owner.uid, desc.uid, desc.ship_uid, {"crew": 3, "sails": 17})
	)
	assert_eq(desc.crew, 3)
	assert_eq(desc.sails, 17)


## ACC-M10-RESULT-C35
func test_inventory_and_person_commit_validate_all_fields() -> void:
	var cargo: ShipInventory = state.inventories[0]
	var original: Dictionary = cargo.to_dict()
	assert_false(
		fleet.commit_battle_inventory(cargo.ship_uid, {"ammunition": 19, "captain_id": 999999})
	)
	assert_eq(cargo.to_dict(), original)
	assert_true(fleet.commit_battle_inventory(cargo.ship_uid, {"ammunition": 19, "captain_id": -1}))
	assert_eq(cargo.ammunition, 19)
	var person: Person = state.person(1)
	assert_false(fleet.commit_battle_person(person.id, {"port_id": 1, "post": 99}))
	assert_true(
		fleet.commit_battle_person(
			person.id,
			{
				"port_id": 1,
				"post": Person.Post.UNEMPLOYED,
				"fleet_uid": -1,
				"fleet_link": Person.FleetLink.NONE
			}
		)
	)
	assert_same(state.person(person.id), person)
	assert_eq(person.fleet_uid, -1)


## ACC-M07-SHIPS-C16、ACC-M10-RESULT-C30
func test_capture_copies_source_without_deleting_enemy_and_rejects_full_slot() -> void:
	var source: FleetShip = state.player_fleet().ships[0]
	var ship: Ship = state.ship(source.ship_uid)
	var uid_before: int = state.meta.next_uid
	assert_eq(fleet.capture_battle_ship(source.ship_uid, 0, 1, {"crew": 8}, {"ammunition": 2}), -1)
	assert_eq(state.meta.next_uid, uid_before)
	state.person(1).post = Person.Post.UNASSIGNED
	var uid: int = fleet.capture_battle_ship(
		source.ship_uid, 1, 1, {"crew": 8, "activity": 1}, {"ammunition": 2, "crew_health": 60}
	)
	assert_gt(uid, 0)
	assert_ne(uid, source.ship_uid)
	assert_same(state.ship(source.ship_uid), ship)
	assert_eq(state.ship(uid).type_id, ship.type_id)
	assert_eq(fleet.descriptor(uid).crew, 8)
	assert_eq(ShipRules.inventory(state, uid).captain_id, 1)
	assert_eq(state.person(1).post, Person.Post.CAPTAIN)


## ACC-M07-PEOPLE-C36、ACC-M10-RESULT-C16
func test_disband_preserves_entities_and_rejects_missing_fleet() -> void:
	var owner: Fleet = state.player_fleet()
	var ship: Ship = state.ship(owner.ships[0].ship_uid)
	assert_false(fleet.commit_battle_disband(999999))
	assert_true(fleet.commit_battle_disband(owner.uid))
	assert_eq(owner.admiral_id, -1)
	assert_eq(owner.ships[0].activity, 0)
	assert_same(state.ship(ship.uid), ship)


## ACC-M07-SHIPS-C04、ACC-M10-RESULT-C29
func test_full_instance_pool_does_not_consume_identity_or_change_captain() -> void:
	var source_uid: int = state.ships[0].uid
	for slot: int in 40:
		var row: Ship = Ship.new()
		row.uid = 10000 + slot
		row.slot = slot
		row.type_id = 1
		state.ships.append(row)
	state.person(1).post = Person.Post.UNASSIGNED
	var before: Dictionary = state.to_dict()
	assert_eq(fleet.capture_battle_ship(source_uid, 1, 1, {"crew": 8}, {"ammunition": 2}), -1)
	assert_eq(state.to_dict(), before)


## ACC-M10-RESULT-C34
func test_write_boundaries_match_schema_and_roundtrip() -> void:
	var owner: Fleet = state.player_fleet()
	var desc: FleetShip = owner.ships[0]
	var store: SaveStore = SaveStore.new(MemorySaveBackend.new(), data)
	for amount: int in [-32768, 32767]:
		assert_true(fleet.commit_battle_ship(owner.uid, desc.uid, desc.ship_uid, {"crew": amount}))
		for key: String in ["water", "food", "materials", "ammunition"]:
			assert_true(fleet.commit_battle_inventory(desc.ship_uid, {key: amount}))
		assert_eq(store.save("slot_01", SaveData.capture(state, 0)), OK)
		assert_eq(store.load("slot_01").error, OK)
	for key: String in ["secondary_crew_percent", "sailing_crew_percent", "crew_health"]:
		for value: int in [0, 100]:
			assert_true(fleet.commit_battle_inventory(desc.ship_uid, {key: value}))
		for value: int in [-1, 101]:
			var before: Dictionary = state.to_dict()
			assert_false(fleet.commit_battle_inventory(desc.ship_uid, {key: value}))
			assert_eq(state.to_dict(), before)
	for amount: int in [-32769, 32768, 65535]:
		var before: Dictionary = state.to_dict()
		assert_false(fleet.commit_battle_ship(owner.uid, desc.uid, desc.ship_uid, {"crew": amount}))
		for key: String in ["water", "food", "materials", "ammunition"]:
			assert_false(fleet.commit_battle_inventory(desc.ship_uid, {key: amount}))
		assert_eq(state.to_dict(), before)
	assert_true(fleet.commit_battle_person(1, {"nation_id": 15}))
	assert_false(fleet.commit_battle_person(1, {"nation_id": 16}))
	assert_eq(store.save("slot_01", SaveData.capture(state, 0)), OK)
	assert_eq(store.load("slot_01").error, OK)
