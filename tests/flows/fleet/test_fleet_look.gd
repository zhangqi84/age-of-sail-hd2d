# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# WorldService.fleet_look：海上画面画旗舰船型与国别旗色用的只读查询（docs/architecture/hd2d.md“船模约定”）。
extends GutTest

var data: GameData
var state: GameState
var world: WorldService


func before_each() -> void:
	data = GameData.load_from(SyntheticData.write_package())
	state = GameState.from_dict(data.initial_state())
	world = WorldService.new(state, data, EventBus.new())


func add_ship(type_id: int) -> Ship:
	var ship: Ship = Ship.new()
	ship.uid = state.alloc_uid()
	ship.type_id = type_id
	state.ships.append(ship)
	return ship


func board(fleet: Fleet, slot: int, ship: Ship, activity: int = 1) -> FleetShip:
	var entry: FleetShip = FleetShip.new()
	entry.slot = slot
	entry.uid = state.alloc_uid()
	entry.ship_link = "ship"
	entry.ship_uid = ship.uid
	entry.activity = activity
	fleet.ships.append(entry)
	return entry


func crew(ship: Ship, captain_id: int) -> void:
	var cargo: ShipInventory = ShipInventory.new()
	cargo.uid = state.alloc_uid()
	cargo.ship_uid = ship.uid
	cargo.captain_id = captain_id
	state.inventories.append(cargo)


func npc_fleet(slot: int, admiral_id: int = -1) -> Fleet:
	var fleet: Fleet = Fleet.new()
	fleet.uid = state.alloc_uid()
	fleet.slot = slot
	fleet.admiral_id = admiral_id
	state.fleets.append(fleet)
	return fleet


func ship_of(look: Dictionary) -> int:
	var value: int = look["ship_type"]
	return value


func nation_of(look: Dictionary) -> int:
	var value: int = look["nation"]
	return value


func side_of(look: Dictionary) -> StringName:
	var value: StringName = look["affiliation"]
	return value


func snapshot() -> String:
	return JSON.stringify(state.to_dict())


func kingdoms() -> Array[int]:
	var result: Array[int] = []
	for nation: NationState in state.nations:
		if nation.id != NationDomain.PIRATES:
			result.append(nation.id)
	return result


func test_player_flagship_is_heros_ship_and_follows_captain_swap() -> void:
	var player: Fleet = state.player_fleet()
	assert_not_null(player, "合成数据有玩家舰队")
	var hero: Person = state.person(state.player.hero_id)
	var nation: int = kingdoms()[kingdoms().size() - 1]
	hero.nation_id = nation
	player.ships.clear()
	var first: Ship = add_ship(4)
	var second: Ship = add_ship(9)
	board(player, 0, first)
	board(player, 1, second)
	crew(first, -1)
	crew(second, state.player.hero_id)
	var before: String = snapshot()
	var look: Dictionary = world.fleet_look(player.uid)
	assert_eq(snapshot(), before, "查询不改状态、不取随机数（随机流状态在快照里）")
	assert_eq(ship_of(look), 9, "主角任船长的船是旗舰，不是槽 0")
	assert_eq(side_of(look), WorldService.LOOK_NATION)
	assert_eq(nation_of(look), nation, "玩家按主角国籍")
	# 旗舰换船：主角改任第一艘的船长（MOD07-A:captain-swap）。
	hero.post = Person.Post.ADMIRAL
	assert_true(ShipSlotRules.assign_captain(state, state.player.hero_id, first.uid))
	assert_eq(ship_of(world.fleet_look(player.uid)), 4, "换船后旗舰船型跟着变")


func test_player_without_captain_falls_back_to_lowest_active_slot() -> void:
	var player: Fleet = state.player_fleet()
	player.ships.clear()
	board(player, 3, add_ship(11))
	board(player, 1, add_ship(2), 0)
	board(player, 2, add_ship(7))
	assert_eq(ship_of(world.fleet_look(player.uid)), 7, "跳过不在役的船，取槽号最小的在役船")


func test_player_pirate_hero_is_pirate() -> void:
	state.person(state.player.hero_id).nation_id = NationDomain.PIRATES
	var look: Dictionary = world.fleet_look(state.player_fleet().uid)
	assert_eq(side_of(look), WorldService.LOOK_PIRATE)
	assert_eq(nation_of(look), WorldService.LOOK_NO_NATION)


func test_each_nation_fleet_reports_its_nation() -> void:
	var nations: Array[int] = kingdoms()
	assert_gt(nations.size(), 0, "合成数据有国家")
	for nation: int in nations:
		var fleet: Fleet = npc_fleet(NationDomain.fleet_slot(nation, 5))
		board(fleet, 1, add_ship(12))
		board(fleet, 0, add_ship(20 - nation))
		var before: String = snapshot()
		var look: Dictionary = world.fleet_look(fleet.uid)
		assert_eq(snapshot(), before)
		assert_eq(side_of(look), WorldService.LOOK_NATION, "国家 %d" % nation)
		assert_eq(nation_of(look), nation)
		assert_eq(ship_of(look), 20 - nation, "NPC 旗舰取槽号最小的在役船")


func test_pirate_fleet_is_pirate_not_nation_zero() -> void:
	for position: int in [0, NationDomain.FLEETS_PER_NATION - 1]:
		var fleet: Fleet = npc_fleet(NationDomain.fleet_slot(NationDomain.PIRATES, position))
		board(fleet, 0, add_ship(5))
		var look: Dictionary = world.fleet_look(fleet.uid)
		assert_eq(side_of(look), WorldService.LOOK_PIRATE)
		assert_eq(nation_of(look), WorldService.LOOK_NO_NATION, "海盗不报国家 0")
		assert_eq(ship_of(look), 5)


func test_extra_slot_uses_admiral_nation_or_none() -> void:
	var nation: int = kingdoms()[0]
	var admiral: Person = null
	for person: Person in state.persons:
		if person.id != state.player.hero_id:
			admiral = person
			break
	assert_not_null(admiral, "合成数据有非主角人物")
	admiral.nation_id = nation
	var beyond: int = NationDomain.fleet_slot(NationDomain.PIRATES + 1, 3)
	var led: Fleet = npc_fleet(beyond, admiral.id)
	assert_eq(nation_of(world.fleet_look(led.uid)), nation, "原版编组槽以外按提督国籍")
	var empty: Fleet = npc_fleet(beyond + 1, -1)
	var look: Dictionary = world.fleet_look(empty.uid)
	assert_eq(side_of(look), WorldService.LOOK_NONE, "无提督为无主")
	assert_eq(ship_of(look), WorldService.LOOK_NO_SHIP, "没有在役船")
	admiral.nation_id = 9999
	assert_eq(side_of(world.fleet_look(led.uid)), WorldService.LOOK_NONE, "查不到的国家为无主")


func test_unknown_fleet_returns_explicit_none() -> void:
	var look: Dictionary = world.fleet_look(-12345)
	assert_eq(ship_of(look), WorldService.LOOK_NO_SHIP)
	assert_eq(nation_of(look), WorldService.LOOK_NO_NATION)
	assert_eq(side_of(look), WorldService.LOOK_NONE)
