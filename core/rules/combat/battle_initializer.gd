# #72 / 中文14A4D..14A92：四侧单位→地图→风强/风向→四侧部署。
class_name BattleInitializer
extends RefCounted


static func build(
	state: GameState,
	data: GameData,
	setup: BattleSetup,
	rng: GameRng,
	chosen_support: Array[int] = []
) -> BattleState:
	var attacker: Fleet = state.fleet(setup.attacker_fleet_uid)
	var defender: Fleet = state.fleet(setup.defender_fleet_uid)
	var player: Fleet = state.player_fleet()
	if attacker == null or defender == null or player not in [attacker, defender]:
		Diagnostics.warn(&"combat.invalid_sides")
		return null
	if setup.terrain_samples.size() != 36:
		Diagnostics.warn(&"combat.terrain_samples_missing")
		return null
	var support: Array[int] = chosen_support
	if support.is_empty():
		support = SupportRules.choose(state, attacker, defender)
	var fleets: Array[Fleet] = [
		attacker, defender, state.fleet(support[0]), state.fleet(support[1])
	]
	var result: BattleState = BattleState.new()
	var player_side: int = 0 if player == attacker else 1
	# 先验证全部实体，不以悬空船制造少一个随机抽样的伪有效战斗。
	for index: int in 4:
		if fleets[index] != null and not _project(state, data, fleets[index], result.sides[index]):
			return null
		if (
			fleets[index] != null
			and (
				OrderRules.selected_index(
					result.sides[index], state.player.hero_id if index == player_side else -1
				)
				< 0
			)
		):
			Diagnostics.warn(&"combat.flagship_unprojectable", {"side": index})
			return null
	for side: BattleSide in result.sides:
		for index: int in side.units.size():
			var unit: BattleUnit = side.units[index]
			var ship: Ship = state.ship(unit.ship_uid)
			var captain: Person = state.person(unit.captain_id)
			var definition: ShipTypeDef = data.ship_type(ship.type_id)
			unit.role = (
				(0x80 if side.is_player else 0xc0)
				if side.index % 2 == player_side
				else (0 if side.index < 2 else 0x40)
			)
			if not side.is_player:
				unit.ammunition = CombatCoefficients.ammunition(
					definition.cannon_slots, ship.wind_floor_disabled, fleets[side.index].slot, rng
				)
			unit.boarding_factor = CombatCoefficients.boarding(
				captain.swordplay, captain.battle_level, side.is_player or index == 0
			)
			unit.orders = OrderRules.initial(
				captain.courage,
				unit.ammunition,
				ship.wind_floor_disabled,
				fleets[side.index].slot,
				rng
			)
		OrderRules.reorder(side, state.player.hero_id if side.is_player else -1)
	result.map = BattleMap.from_samples(setup.terrain_samples, rng)
	# 中文14224/14229 R8+1；14231/14236第二R8，14239乘5→14243除7。
	result.wind_strength = 1 + rng.roll(8, &"combat.wind_strength")
	result.wind_direction = IntOps.div_trunc(rng.roll(8, &"combat.wind_direction") * 5, 7)
	for side: BattleSide in result.sides:
		DeployRules.place(side, NpcRules.position(defender), result.map, rng)
	result.center_player()
	return result


static func _project(state: GameState, data: GameData, fleet: Fleet, side: BattleSide) -> bool:
	side.fleet_uid = fleet.uid
	side.admiral_id = fleet.admiral_id
	side.is_player = fleet == state.player_fleet()
	side.world_position = NpcRules.position(fleet)
	side.heading = fleet.heading
	var descriptions: Array[FleetShip] = fleet.ships.duplicate()
	descriptions.sort_custom(func(a: FleetShip, b: FleetShip) -> bool: return a.slot < b.slot)
	for description: FleetShip in descriptions:
		if description.activity != 1:
			continue
		var ship: Ship = state.ship(description.ship_uid)
		var inventory: ShipInventory = null
		if side.is_player:
			for row: ShipInventory in state.inventories:
				if row.ship_uid == description.ship_uid:
					inventory = row
		var captain_id: int = inventory.captain_id if inventory != null else fleet.admiral_id
		if (
			ship == null
			or state.person(captain_id) == null
			or data.ship_type(ship.type_id) == null
			or (side.is_player and inventory == null)
			or side.units.size() >= ShipRules.ACTIVE_CAPACITY
		):
			Diagnostics.warn(
				&"combat.invalid_unit_reference", {"fleet_uid": fleet.uid, "slot": description.slot}
			)
			return false
		var unit: BattleUnit = BattleUnit.new()
		unit.side = side.index
		unit.ship_uid = ship.uid
		unit.fleet_ship_uid = description.uid
		unit.captain_id = captain_id
		unit.original_slot = description.slot
		unit.crew = description.crew
		unit.durability = description.durability
		unit.max_durability = description.max_durability
		unit.rudder = description.rudder
		unit.sails = description.sails
		unit.cannons = description.cannons
		unit.cannon_range = CombatCoefficients.RANGES[description.cannon_type & 7]
		unit.firepower = CombatCoefficients.firepower(description.cannon_type)
		unit.combat_share = 25 if ship.wind_floor_disabled else 50
		if inventory != null:
			unit.ammunition = inventory.ammunition
			unit.combat_share = IntOps.u8(
				100 - inventory.secondary_crew_percent - inventory.sailing_crew_percent
			)
		side.units.append(unit)
	return true
