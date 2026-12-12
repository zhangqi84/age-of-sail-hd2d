# MOD08:DOS-EN:NPC:RULE:assignment/class-guard/capital-sortie；WD3策略只读。
class_name NpcMissionRules
extends RefCounted


static func nation(state: GameState, fleet: Fleet) -> NationState:
	var identifier: int = BattleFleetRoles.nation(fleet.slot)
	for record: NationState in state.nations:
		if record.id == identifier:
			return record
	return null


static func class_allowed(state: GameState, fleet: Fleet) -> bool:
	if fleet.status_condition_6 or not BattleFleetRoles.national(fleet.slot):
		return true
	var bounds: Vector2i = BattleFleetRoles.class_range(fleet.slot)
	var first: int = bounds.x
	var last: int = bounds.y
	var base: int = NationDomain.fleet_slot(BattleFleetRoles.nation(fleet.slot))
	var count: int = 0
	for other: Fleet in state.fleets:
		if (
			other.slot >= base + first
			and other.slot <= base + last
			and not other.status_condition_4
		):
			count += 1  # 不过滤inactive，也包括自身。
	return count < (2 if first == 1 else 1)


static func set_destination(fleet: Fleet, pos: Vector2i) -> void:
	fleet.target_x = pos.x
	fleet.target_y = pos.y
	fleet.route_filled.fill(false)
	fleet.route_slot = 0
	fleet.waypoint_active = false
	fleet.exact_target = false
	fleet.route_reaches_destination = false
	fleet.rebuild_route = true
	fleet.reset_step = true
	clear_reserved(fleet)
	fleet.status_condition_4 = false
	fleet.status_condition_5 = false


static func clear_reserved(fleet: Fleet) -> void:
	fleet.route_reserved_a = false
	fleet.route_reserved_b = false
	fleet.route_reserved_c = false
	fleet.route_view_preserved = false


static func home(_state: GameState, data: GameData, fleet: Fleet) -> void:
	fleet.objective = 0
	fleet.objective_argument = fleet.home_port_id
	var port: PortDef = data.port(fleet.home_port_id)
	if port != null:
		set_destination(fleet, Vector2i(port.world_x, port.world_y))


static func port_assignment(
	state: GameState, data: GameData, fleet: Fleet, mode: int, port_id: int
) -> bool:
	if mode != 0 and not class_allowed(state, fleet):
		fleet.objective = 0
		fleet.objective_argument = fleet.home_port_id
		fleet.port_wait_days = 5
		return false  # 失败保留当前航路，不调用home重置。
	var port: PortDef = data.port(port_id)
	if port == null:
		return false
	fleet.objective = mode
	fleet.objective_argument = port_id
	set_destination(fleet, Vector2i(port.world_x, port.world_y))
	return true


static func fleet_assignment(state: GameState, fleet: Fleet, mode: int, sailor_id: int) -> bool:
	if not class_allowed(state, fleet):
		fleet.objective = 0
		fleet.objective_argument = fleet.home_port_id
		fleet.port_wait_days = 5
		return false
	var target: Fleet = NpcRules.target_fleet(state, sailor_id)
	if target == null:
		return false
	fleet.objective = mode
	fleet.objective_argument = sailor_id
	set_destination(fleet, NpcRules.position(target))
	return true


static func select_mode(state: GameState, data: GameData, fleet: Fleet) -> int:
	var country: NationState = nation(state, fleet)
	var graph: NpcGraph = data.npc_graph()
	if country == null or graph == null or fleet.objective_argument != country.capital_port_id:
		return 0
	if country.strategy_mode < 0 or country.strategy_mode >= graph.selectors.size():
		return 0
	var shift: int = BattleFleetRoles.selector_shift(fleet.slot)
	return (graph.selectors[country.strategy_mode] >> shift) & 15


static func assign(state: GameState, data: GameData, fleet: Fleet, mode: int, rng: GameRng) -> bool:
	var country: NationState = nation(state, fleet)
	if mode in [3, 7]:
		fleet.objective = mode
		return true  # 保留selector argument/course。
	if mode in [0, 9]:
		return port_assignment(state, data, fleet, mode, fleet.home_port_id)
	if country == null:
		return false
	if mode in [1, 2]:
		return port_assignment(state, data, fleet, mode, country.merchant_port_id)
	var sailor: int = target_sailor(state, fleet, country, mode, rng)
	return sailor >= 0 and fleet_assignment(state, fleet, mode, sailor)


static func target_sailor(
	state: GameState, fleet: Fleet, country: NationState, mode: int, rng: GameRng
) -> int:
	if mode == 4 or (mode in [5, 6] and country.strategy_mode in [3, 7]):
		return state.player.hero_id
	var target_slot: int = -1
	var target_nation: int = country.target_nation
	if target_nation == 7:
		target_nation = state.person(state.player.hero_id).nation_id
	if mode == 8:
		target_slot = (
			NationDomain.fleet_slot(BattleFleetRoles.nation(fleet.slot), 1)
			+ rng.roll(4, &"world.npc.guard_target")
		)
	elif mode in [5, 6]:
		match country.strategy_mode:
			4, 8:
				var hero: Person = state.person(state.player.hero_id)
				# MOD08 argument：爵位门读HeroFame，不把人物等级当爵位。
				if hero != null:
					target_slot = (
						NationDomain.fleet_slot(target_nation)
						+ (
							rng.roll(5, &"world.npc.target_rank")
							if rank(state) > 2
							else 1 + rng.roll(4, &"world.npc.target_rank")
						)
					)
			5:
				target_slot = (
					NationDomain.fleet_slot(target_nation)
					+ 5
					+ rng.roll(2, &"world.npc.target_convoy")
				)
			6:
				target_slot = (
					NationDomain.fleet_slot(NationDomain.PIRATES, 1)
					+ rng.roll(9, &"world.npc.target_pirate")
				)
	for target: Fleet in state.fleets:
		if target.slot == target_slot:
			# #251：此字段的FF为空；必须在派遣class guard改任务之前按无提督跳过。
			return -1 if target.admiral_id == StateReferences.NONE_BYTE else target.admiral_id
	return -1


static func rank(state: GameState) -> int:
	for fame: HeroFame in state.hero_fame:
		if fame.id == state.player.hero_id:
			return fame.rank
	return 0
