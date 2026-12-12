# 需求：REQ-M07-SHIPS   验收：ACC-M07-SHIPS、ACC-M07-PEOPLE、ACC-X-STAGED-CANCEL
extends GutTest


## ACC-M07-SHIPS-C22
func test_loaded_extension_ship_type_can_be_acquired_without_dynamic_template() -> void:
	var data: GameData = GameData.load_from(PackFixture.write_package(true), ["ext_demo"])
	assert_not_null(data)
	if data == null:
		return
	var state: GameState = GameState.from_dict(data.initial_state())
	var uid: int = ShipRules.acquire(state, data, 1000)
	assert_gt(uid, 0)
	if uid < 0:
		return
	var ship: Ship = state.ship(uid)
	assert_eq(ship.type_id, 1000)
	assert_eq(ship.material, 2)
	assert_eq(ship.crew_capacity, 80)
	assert_eq(ship.cannon_capacity, 40)
	assert_eq(ship.cargo_capacity, 380)
	assert_not_null(GameState.from_dict(state.to_dict()))


## ACC-M07-SHIPS-C03
func test_new_ship_default_crew_ratios() -> void:
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var uid: int = ShipRules.acquire(state, data, 0)
	assert_gt(uid, 0)
	assert_eq(ShipRules.inventory(state, uid).secondary_crew_percent, 25)
	assert_eq(ShipRules.inventory(state, uid).sailing_crew_percent, 50)


## ACC-M07-SHIPS-C01、ACC-M07-SHIPS-C15
func test_reserve_local_slots_swap_compact_and_roundtrip() -> void:
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	var original: FleetShip = state.player_fleet().ships[0]
	# 导入器reserve slot是0..29，库存slot才是10..39。
	state.player_fleet().ships.erase(original)
	original.slot = 0
	state.reserve_ships.append(original)
	ShipRules.inventory(state, original.ship_uid).slot = 10
	assert_eq(ShipSlotRules.at_slot(state, 10), original)
	assert_true(ShipSlotRules.swap(state, 10, 0))
	assert_eq(original.slot, 0)
	assert_true(state.player_fleet().ships.has(original))
	assert_eq(ShipRules.inventory(state, original.ship_uid).slot, 0)
	assert_true(ShipSlotRules.swap(state, 0, 39))
	assert_eq(original.slot, 29)
	assert_eq(ShipRules.inventory(state, original.ship_uid).slot, 39)
	ShipSlotRules.compact(state)
	assert_eq(original.slot, 0)
	assert_eq(ShipRules.inventory(state, original.ship_uid).slot, 10)
	assert_not_null(GameState.from_dict(state.to_dict()))


## ACC-M07-SHIPS-C08
func test_reuses_inactive_slot_without_duplicate_and_keeps_traversal_order() -> void:
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var fleet: FleetService = FleetService.new(state, data, EventBus.new())
	fleet.descriptor(2000).activity = 0
	var first: int = fleet.acquire_ship(0, &"test")
	assert_eq(fleet.descriptor(first).slot, 0)
	assert_eq(state.player_fleet().ships.size(), 1)
	assert_not_null(GameState.from_dict(state.to_dict()))
	var second: int = fleet.acquire_ship(0, &"test")
	fleet.swap_slots(0, 1)
	assert_eq(state.player_fleet().ships[0].ship_uid, second)
	assert_eq(state.player_fleet().ships[1].ship_uid, first)


## ACC-M07-PEOPLE-C09、ACC-M07-PEOPLE-C25、ACC-M07-PEOPLE-C27
func test_roster_capacity_commit_and_first_duplicate_dismiss() -> void:
	var path: String = "res://core/flows/fleet/fleet_service.gd"
	assert_true(ResourceLoader.exists(path), "舰队服务尚未实现")
	if not ResourceLoader.exists(path):
		return
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var script: GDScript = load(path)
	var service: RefCounted = script.new(state, data, EventBus.new())
	state.party.person_ids.fill(1)
	state.party.wages_tens.fill(7)
	var before: Dictionary = state.person(2).to_dict()
	service.call("recruit", 2, 9)
	assert_eq(state.person(2).to_dict(), before)
	state.party.person_ids[6] = -1
	service.call("recruit", 2, 9)
	assert_eq(state.party.person_ids[6], 2)
	assert_eq(state.party.wages_tens[6], 9)
	assert_eq(state.person(2).post, Person.Post.UNASSIGNED)
	assert_eq(state.person(2).port_id, -1)
	assert_eq(state.person(2).loyalty, 10)
	service.call("dismiss", 1)
	assert_eq(state.party.person_ids[0], -1)
	assert_eq(state.party.person_ids[1], 1)
	assert_eq(state.party.wages_tens[0], 0)
	assert_eq(state.party.wages_tens[1], 7)


## ACC-M07-SHIPS-C01、ACC-M07-CONDITION-C20、ACC-M07-SUMMARY-C07
func test_uid_creation_release_and_cannon_mapping() -> void:
	var path: String = "res://core/flows/fleet/fleet_service.gd"
	assert_true(ResourceLoader.exists(path), "舰队服务尚未实现")
	if not ResourceLoader.exists(path):
		return
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var script: GDScript = load(path)
	var service: RefCounted = script.new(state, data, EventBus.new())
	var uid: int = service.call("acquire_ship", 0, &"test")
	assert_gt(uid, 4000)
	assert_not_null(state.ship(uid))
	state.ship(uid).cannon_capacity = 12
	service.call("set_cannon", uid, 7, 5)
	service.call("set_cannon", uid, 7, 2)
	var descriptor: FleetShip = service.call("descriptor", uid)
	assert_eq(descriptor.cannons, 7)
	service.call("set_cannon", uid, 1, 3)
	assert_eq(descriptor.cannon_type, 1)
	assert_eq(descriptor.cannons, 3)
	service.call("release_ship", uid)
	assert_null(state.ship(uid))
	var second_uid: int = service.call("acquire_ship", 0, &"test")
	assert_ne(second_uid, uid, "槽复用不能重用实体uid")
	assert_null(state.ship(uid))


## ACC-M07-PEOPLE-C09、ACC-M07-PEOPLE-C20、ACC-M07-SHIPS-C15
func test_posts_swap_captains_and_compaction_keep_uids() -> void:
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var service: FleetService = FleetService.new(state, data, EventBus.new())
	assert_true(service.has_method("assign_post"), "岗位分配未实现")
	if not service.has_method("assign_post"):
		return
	state.party.person_ids[0] = 1
	state.party.person_ids[1] = 2
	state.person(0).post = Person.Post.ADMIRAL
	state.person(1).post = Person.Post.UNASSIGNED
	state.person(2).post = Person.Post.UNASSIGNED
	var second: int = service.acquire_ship(0, &"test")
	service.call("assign_post", 1, Person.Post.CAPTAIN, second)
	service.call("assign_post", 0, Person.Post.CAPTAIN, second)
	assert_eq(ShipRules.inventory(state, second).captain_id, 0)
	assert_eq(ShipRules.inventory(state, 2000).captain_id, 1)
	assert_eq(state.person(0).post, Person.Post.ADMIRAL)
	service.call("assign_post", 1, Person.Post.ACCOUNTANT, -1)
	assert_eq(state.person(1).post, Person.Post.CAPTAIN, "船长不得直接任官")
	service.call("assign_post", 2, Person.Post.ACCOUNTANT, -1)
	assert_eq(state.person(2).post, Person.Post.ACCOUNTANT)
	var old_uid: int = state.ship(second).uid
	service.call("swap_slots", 0, 1)
	assert_eq(service.descriptor(second).slot, 0)
	assert_eq(ShipRules.inventory(state, second).slot, 0)
	assert_eq(state.ship(second).uid, old_uid)
	service.call("swap_slots", 0, 5)
	service.call("compact_slots")
	assert_eq(service.descriptor(second).slot, 1)
	assert_not_null(GameState.from_dict(state.to_dict()))


## ACC-M07-SHIPS-C18、ACC-X-STAGED-CANCEL-C18
func test_name_flow_cancel_validation_and_equipment_keep_previous_commit() -> void:
	var path: String = "res://core/flows/fleet/rename_ship_flow.gd"
	assert_true(ResourceLoader.exists(path), "命名流程未实现")
	if not ResourceLoader.exists(path):
		return
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var service: FleetService = FleetService.new(state, data, EventBus.new())
	var answers: Array[Dictionary] = [
		{"expect": "input_name:ui:fleet.ship_name", "text": "甲乙丙丁戊己庚辛"},
		{"expect": "input_name:ui:fleet.ship_name", "text": "甲乙丙丁戊己庚"}
	]
	var interaction: ScriptedInteraction = ScriptedInteraction.new(answers, fail_test)
	var ctx: FlowContext = FlowContext.new(state, data, interaction, service.events, Services.new())
	var script: GDScript = load(path)
	var flow: RefCounted = script.new()
	var result: FlowResult = await flow.call("run", ctx, service, 2000)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(state.ship(2000).custom_name, "甲乙丙丁戊己庚")
	assert_eq(interaction.name_limits, [7, 7])

	assert_eq(interaction.remaining(), 0)
	interaction = ScriptedInteraction.new(
		[{"expect": "input_name:ui:fleet.ship_name", "cancelled": true}], fail_test
	)
	ctx = FlowContext.new(state, data, interaction, service.events, Services.new())
	result = await flow.call("run", ctx, service, 2000)
	assert_eq(result.kind, FlowResult.Kind.CANCELLED)
	assert_eq(state.ship(2000).custom_name, "甲乙丙丁戊己庚")
	assert_eq(interaction.name_limits, [7])


## ACC-M07-CONDITION-C20、ACC-M07-SUMMARY-C06、ACC-M07-SUMMARY-C07、ACC-X-STAGED-CANCEL-C23
func test_equipment_flow_price_then_cancel_preserves_paid_cannons() -> void:
	var path: String = "res://core/flows/fleet/equip_flow.gd"
	assert_true(ResourceLoader.exists(path), "装备流程未实现")
	if not ResourceLoader.exists(path):
		return
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var fleet: FleetService = FleetService.new(state, data, EventBus.new())
	state.ship(2000).cannon_capacity = 10
	var services: Services = Services.new()
	services.economy = EconomyService.new(state, data, fleet.events)
	var scripted: ScriptedInteraction = ScriptedInteraction.new(
		[
			{"expect": "fleet.cannon", "choose": 6},
			{"expect": "input_number:ui:fleet.cannon_count", "choose": 3},
			{"expect": "confirm:ui:fleet.cannon_price", "choose": 1},
			{"expect": "fleet.cannon", "cancelled": true}
		],
		fail_test
	)
	var ctx: FlowContext = FlowContext.new(state, data, scripted, fleet.events, services)
	var script: GDScript = load(path)
	var flow: RefCounted = script.new()
	var prices: Dictionary[int, int] = {7: 100}
	var result: FlowResult = await flow.call("run", ctx, fleet, 2000, prices)
	assert_eq(result.kind, FlowResult.Kind.CANCELLED)
	assert_eq(fleet.descriptor(2000).cannon_type, 7)
	assert_eq(fleet.descriptor(2000).cannons, 3)
	assert_eq(state.player.money, 9700)
	assert_eq(scripted.remaining(), 0)


## ACC-M07-PEOPLE-C19
func test_post_flow_cancel_inner_and_commit_officer() -> void:
	var path: String = "res://core/flows/fleet/post_assign_flow.gd"
	assert_true(ResourceLoader.exists(path), "岗位流程未实现")
	if not ResourceLoader.exists(path):
		return
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var fleet: FleetService = FleetService.new(state, data, EventBus.new())
	state.party.person_ids[0] = 1
	state.person(1).post = Person.Post.UNASSIGNED
	var scripted: ScriptedInteraction = ScriptedInteraction.new(
		[
			{"expect": "fleet.post", "choose": Person.Post.ACCOUNTANT},
			{"expect": "fleet.post.person", "cancelled": true},
			{"expect": "fleet.post", "choose": Person.Post.ACCOUNTANT},
			{"expect": "fleet.post.person", "choose": 1},
			{"expect": "show_text:" + PostAssignFlow.MESSAGES[&"appointed"]},
			{"expect": "fleet.post", "cancelled": true}
		],
		fail_test
	)
	var ctx: FlowContext = FlowContext.new(state, data, scripted, fleet.events, Services.new())
	var script: GDScript = load(path)
	var flow: RefCounted = script.new()
	await flow.call("run", ctx, fleet)
	assert_eq(state.person(1).post, Person.Post.ACCOUNTANT)
	assert_eq(scripted.remaining(), 0)
