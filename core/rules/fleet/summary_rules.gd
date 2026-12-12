# MOD07:C:DOS-EN:OVERLAY:summary-arithmetic为英文合同；M5-A另核中文222E8/22648..22758。
class_name SummaryRules
extends RefCounted


static func battles(
	crew: int, navigation: int, secondary: int, durability: int, guns: int, gun_a: int, gun_b: int
) -> int:
	# M5-A中文SHA5854c3fc…22648..226A8核低16乘积/CWD/有符号商/无符号min。
	var product: int = IntOps.s16((100 - navigation - secondary) * crew)
	var available: int = mini(300, IntOps.u16(IntOps.div_trunc(product, 100)))
	var factor: int = IntOps.u16(2 * gun_a + gun_b)
	var gun_term: int = IntOps.div_trunc(IntOps.u16(mini(guns, available) * factor), 10)
	return IntOps.u16(2 * durability + available + gun_term)


static func evaluate(state: GameState, data: GameData) -> FleetSummary:
	var result: FleetSummary = FleetSummary.new()
	var fleet: Fleet = state.player_fleet()
	if fleet == null:
		return result
	var descriptions: Array[FleetShip] = fleet.ships.duplicate()
	descriptions.sort_custom(func(a: FleetShip, b: FleetShip) -> bool: return a.slot < b.slot)
	var numerator: int = 0
	var best: int = 32767
	var found: bool = false
	for desc: FleetShip in descriptions:
		if desc.activity != 1:
			continue
		var inventory: ShipInventory = ShipRules.inventory(state, desc.ship_uid)
		var sailing: SailingShip = project(state, data, desc)
		if (
			inventory == null
			or not sailing.valid()
			or desc.cannon_type not in range(CombatCoefficients.RANGES.size())
		):
			result.valid = false
			Diagnostics.warn(&"fleet.summary_reference_invalid", {"uid": desc.ship_uid})
			return result
		# 中文炮表3DB3C/3DB4C已与K12逐字节核同，复用同一常量。
		result.battles = IntOps.u16(
			(
				result.battles
				+ battles(
					desc.crew,
					inventory.sailing_crew_percent,
					inventory.secondary_crew_percent,
					desc.durability,
					desc.cannons,
					CombatCoefficients.RANGES[desc.cannon_type],
					CombatCoefficients.STRENGTHS[desc.cannon_type]
				)
			)
		)
		result.crew = IntOps.u16(result.crew + desc.crew)
		result.cannons = IntOps.u16(result.cannons + desc.cannons)
		result.durability = mini(result.durability, desc.durability) if found else desc.durability
		numerator = IntOps.u32(numerator + desc.crew * inventory.crew_health)
		var stages: Dictionary = SpeedRules.panel_stages(sailing)
		var score: int = stages["score"]
		if score < best:
			best = score
			result.panel_speed = score
			result.bottleneck_ship_uid = desc.ship_uid
			result.tacking = sailing.tacking
			result.power = sailing.power
		found = true
	result.health = IntOps.div_trunc(numerator, maxi(result.crew, 1))
	return result


static func project(state: GameState, data: GameData, desc: FleetShip) -> SailingShip:
	var value: SailingShip = SailingShip.new()
	var ship: Ship = state.ship(desc.ship_uid)
	var inventory: ShipInventory = ShipRules.inventory(state, desc.ship_uid)
	if ship == null or inventory == null:
		return value
	var definition: ShipTypeDef = data.ship_type(ship.type_id)
	var captain: Person = state.person(inventory.captain_id)
	if definition == null or captain == null:
		return value
	var gun_weight: int = data.gun_cargo_weight(desc.cannon_type)
	if gun_weight < 0:
		return value
	value.ship_uid = ship.uid
	value.crew = desc.crew
	value.navigation_percent = inventory.sailing_crew_percent
	value.minimum_crew = definition.min_crew
	value.load = ShipLoadRules.calculate(inventory, desc, gun_weight)
	value.capacity = definition.capacity
	value.power = desc.sails
	value.tacking = desc.rudder
	value.nav_level = captain.nav_level
	value.seamanship = captain.seamanship
	value.wind_floor_disabled = ship.wind_floor_disabled
	# 与K07面板相同的中文3DA28 89字节域；不拿实际航速8列替代。
	var difference: int = absi(state.voyage.wind_direction - state.player_fleet().heading)
	value.coefficient = data.wind_coefficient(difference, ship.type_id, true)
	return value
