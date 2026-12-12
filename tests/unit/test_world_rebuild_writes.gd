# 需求：REQ-M08-NATION   验收：ACC-M08-NATION
extends GutTest


func service() -> FleetService:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var fleet: Fleet = Fleet.from_dict(state.fleets[0].to_dict())
	fleet.uid = state.alloc_uid()
	fleet.slot = 1
	fleet.admiral_id = 1
	fleet.ships.clear()
	state.fleets.append(fleet)
	var ship: Ship = Ship.from_dict(state.ships[0].to_dict())
	ship.uid = state.alloc_uid()
	ship.slot = 40
	ship.crew_capacity = -32768
	ship.cannon_capacity = 255
	state.ships.append(ship)
	return FleetService.new(state, data, EventBus.new())


## ACC-M08-NATION-C48
func test_regeneration_writer_checks_whole_person_and_references() -> void:
	var fleet: FleetService = service()
	assert_true(fleet.has_method("commit_world_person"))
	if not fleet.has_method("commit_world_person"):
		return
	var before: Dictionary = fleet.state.person(1).to_dict()
	for patch: Dictionary in [
		{"charm": 256},
		{"id": 2},
		{"port_id": 130},
		{"fleet_link": "fleet", "fleet_uid": 999999},
		{"skills": ["invented"]}
	]:
		var accepted: bool = fleet.call("commit_world_person", 1, patch)
		assert_false(accepted)
		assert_eq(fleet.state.person(1).to_dict(), before)
	var accepted: bool = fleet.call(
		"commit_world_person",
		1,
		{
			"charm": 100,
			"portrait_selector": 65535,
			"age": 255,
			"fleet_link": "fleet",
			"fleet_uid": fleet.state.fleets[1].uid,
			"post": "admiral",
			"port_id": -1,
			"nav_exp": -32768,
			"skills": ["gunnery", "accounting"]
		}
	)
	assert_true(accepted)
	assert_eq(fleet.state.person(1).post, Person.Post.ADMIRAL)
	var restored: GameState = GameState.from_dict(fleet.state.to_dict())
	assert_not_null(restored)
	if restored != null:
		assert_eq(restored.person(1).to_dict(), fleet.state.person(1).to_dict())


## ACC-M07-SHIPS-C23、ACC-M08-NATION-C48
func test_npc_fill_reuses_template_without_dynamic_instance_or_inventory() -> void:
	var fleet: FleetService = service()
	assert_true(fleet.has_method("fill_world_ship"))
	if not fleet.has_method("fill_world_ship"):
		return
	var uid: int = fleet.state.fleets[1].uid
	var ships_before: Array[Dictionary] = []
	for ship: Ship in fleet.state.ships:
		ships_before.append(ship.to_dict())
	var next_uid: int = fleet.state.meta.next_uid
	var accepted: bool = fleet.call("fill_world_ship", uid, 0, 40, 4)
	assert_true(accepted)
	assert_eq(fleet.state.meta.next_uid, next_uid + 1, "只创建描述符身份")
	var desc: FleetShip = fleet.state.fleets[1].ships[0]
	assert_eq(desc.crew, -32768, "模板word低16进入有符号crew")
	assert_eq(desc.cannons, 255)
	assert_eq(desc.raw_ship_index, 40)
	assert_eq(desc.ship_uid, fleet.state.ships[1].uid)
	assert_eq(desc.activity, 1)
	assert_eq(fleet.state.inventories.size(), 1)
	accepted = fleet.call("fill_world_ship", uid, 0, 40, 6)
	assert_true(accepted)
	assert_eq(fleet.state.meta.next_uid, next_uid + 1, "替换槽不重复分配身份")
	assert_eq(fleet.state.fleets[1].ships[0].cannon_type, 6)
	for index: int in ships_before.size():
		assert_eq(fleet.state.ships[index].to_dict(), ships_before[index])
	for args: Array in [
		[uid, 10, 40, 4],
		[uid, 0, 39, 4],
		[uid, 0, 41, 4],
		[fleet.state.player_fleet().uid, 0, 40, 4],
		[uid, 0, 40, 8]
	]:
		accepted = fleet.callv("fill_world_ship", args)
		assert_false(accepted)
	assert_not_null(GameState.from_dict(fleet.state.to_dict()))


## ACC-M08-NATION-C48
func test_descriptor_and_admiral_writes_keep_identity_and_validate_before_mutation() -> void:
	var fleet: FleetService = service()
	var owner: Fleet = fleet.state.fleets[1]
	assert_true(fleet.fill_world_ship(owner.uid, 0, 40, 1))
	var desc: FleetShip = owner.ships[0]
	var before: Dictionary = desc.to_dict()
	assert_false(fleet.commit_world_ship(owner.uid, desc.uid, {"crew": 12, "activity": 4}))
	assert_false(fleet.commit_world_ship(owner.uid, desc.uid, {"uid": 12}))
	assert_eq(desc.to_dict(), before)
	assert_true(fleet.commit_world_ship(owner.uid, desc.uid, {"crew": 32767, "activity": 0}))
	assert_eq(desc.crew, 32767)
	assert_eq(desc.activity, 0)
	assert_false(fleet.commit_world_admiral(owner.uid, 9999))
	assert_eq(owner.admiral_id, 1)
	assert_true(fleet.commit_world_admiral(owner.uid, -1))
	assert_true(fleet.commit_world_person(1, {"fleet_link": "none", "fleet_uid": -1}))
	var serialized: Dictionary = JSON.parse_string(JSON.stringify(fleet.state.to_dict()))
	var restored: GameState = GameState.from_dict(serialized)
	assert_not_null(restored)
	if restored != null:
		assert_eq(restored.fleet(owner.uid).to_dict(), owner.to_dict())
