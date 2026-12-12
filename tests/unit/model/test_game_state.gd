# 需求：REQ-M03-STATE   验收：ACC-M03-STATE
# ACC-M03-STATE：损坏输入必须拒绝，不产生部分状态或运行时异常。
extends GutTest


func before_each() -> void:
	Diagnostics.clear()


## ACC-M03-STATE-C16、ACC-M03-LIFETIME-C13
func test_roundtrip_deep_copy_and_uid_allocator() -> void:
	var source: Dictionary = SyntheticData.state_dict()
	var state: GameState = GameState.from_dict(source)
	assert_not_null(state)
	if state == null:
		return
	assert_eq(state.to_dict(), source)
	var copy: GameState = state.duplicate_state()
	copy.persons[0].leadership = 90
	copy.inventories[0].cargo_amounts[0] = 15
	assert_eq(state.persons[0].leadership, 0)
	assert_eq(state.inventories[0].cargo_amounts[0], 0)
	assert_eq(state.alloc_uid(), 4001)
	assert_eq(state.alloc_uid(), 4002)
	assert_eq(state.person(0), state.persons[0])
	assert_eq(state.player_fleet(), state.fleets[0])
	assert_eq(Diagnostics.history().size(), 0)


## ACC-M03-STATE-C08
func test_missing_wrong_type_and_out_of_range() -> void:
	for bad: Variant in [null, true, "80", 101, -1, 1.5]:
		var data: Dictionary = SyntheticData.state_dict()
		var persons: Array = data["persons"]
		var person: Dictionary = persons[0]
		person["leadership"] = bad
		assert_null(GameState.from_dict(data))
	var missing: Dictionary = SyntheticData.state_dict()
	missing.erase("calendar")
	assert_null(GameState.from_dict(missing))
	assert_gt(Diagnostics.history().size(), 0)


## ACC-M03-STATE-C08、ACC-M03-LIFETIME-C13
func test_dangling_duplicate_and_small_next_uid() -> void:
	var data: Dictionary = SyntheticData.state_dict()
	var persons: Array = data["persons"]
	var person: Dictionary = persons[0]
	person["fleet_uid"] = 1099
	assert_null(GameState.from_dict(data))
	data = SyntheticData.state_dict()
	var ships: Array = data["ships"]
	var ship: Dictionary = ships[0]
	ship["uid"] = 1000
	assert_null(GameState.from_dict(data))
	data = SyntheticData.state_dict()
	var meta: Dictionary = data["meta"]
	meta["next_uid"] = 4000
	assert_null(GameState.from_dict(data))


func test_legacy_template_loader_preserves_signature_with_normal_flow_elsewhere() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	assert_not_null(data)
	if data == null:
		return
	var state: GameState = GameState.new_game(data, 4)
	assert_not_null(state)
	if state == null:
		return
	assert_eq(state.meta.hero, 4)
	assert_eq(state.player.hero_id, 0)
	assert_eq(state.rng.main.seed_state, 0)
	assert_eq(Diagnostics.history().size(), 0)


## ACC-M03-STATE-C04、ACC-M03-STATE-C12
func test_identity_capacity_fixed_counts_and_inventory_union() -> void:
	var data: Dictionary = SyntheticData.state_dict()
	data["persons"][0]["id"] = 500
	assert_null(GameState.from_dict(data))
	data = SyntheticData.state_dict()
	data["fleets"][0]["slot"] = 200
	assert_null(GameState.from_dict(data))
	data = SyntheticData.state_dict()
	var persons: Array = data["persons"]
	persons.pop_back()
	assert_null(GameState.from_dict(data))
	data = SyntheticData.state_dict()
	data["inventories"][0]["delivery_port_id"] = 1
	assert_null(GameState.from_dict(data))
	data = SyntheticData.state_dict()
	data["fleets"][0]["ships"][0]["slot"] = 10
	assert_null(GameState.from_dict(data))


## ACC-M03-STATE-C10
func test_nation_raw_nibble_and_unknown_relation_bits_roundtrip() -> void:
	var data: Dictionary = SyntheticData.state_dict()
	data["persons"][0]["nation_id"] = 15
	data["nations"][0]["relation_condition_64"][3] = true
	data["nations"][0]["relation_condition_128"][6] = true
	var state: GameState = GameState.from_dict(data)
	assert_not_null(state)
	if state != null:
		assert_eq(state.to_dict(), data)


## ACC-M03-STATE-C07
func test_preserved_dangling_records_roundtrip_with_diagnostic() -> void:
	var source: Dictionary = SyntheticData.state_dict()
	var person: Dictionary = source["persons"][0]
	var ship: Dictionary = source["fleets"][0]["ships"][0]
	person.merge({"fleet_link": "dangling", "fleet_uid": -1, "raw_fleet_index": 6}, true)
	ship.merge({"ship_link": "dangling", "ship_uid": -1, "raw_ship_index": 12}, true)
	var state: GameState = GameState.from_dict(source)
	assert_not_null(state)
	if state != null:
		assert_eq(state.to_dict(), source)
		assert_eq(state.persons[0].fleet_link, Person.FleetLink.DANGLING)
		assert_eq(state.fleets[0].ships[0].raw_ship_index, 12)
	assert_eq(Diagnostics.history().size(), 2)


## ACC-M03-STATE-C03
func test_story_preserved_unknown_conditions_roundtrip() -> void:
	var data: Dictionary = SyntheticData.state_dict()
	data["discoveries"][0]["unresolved_condition_08"] = true
	for key: String in [
		"unresolved_condition_20", "unresolved_condition_40", "unresolved_condition_80"
	]:
		data["items"][0][key] = true
	for key: String in [
		"unresolved_condition_02", "unresolved_condition_04", "unresolved_condition_80"
	]:
		data["pub_npcs"][0][key] = true
	var state: GameState = GameState.from_dict(data)
	assert_not_null(state)
	if state != null:
		assert_eq(state.to_dict(), data)
