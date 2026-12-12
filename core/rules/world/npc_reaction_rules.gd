# MOD08:DOS-EN:NPC:CODE:pursuit 1F94E..1F9CF / reaction 1F71B..1F94D。
class_name NpcReactionRules
extends RefCounted


static func pursuit(
	state: GameState, data: GameData, fleet: Fleet, area: Rect2i, rng: GameRng
) -> void:
	if fleet.objective not in [5, 6, 7, 8, 10]:
		return
	var target: Fleet = NpcRules.target_fleet(state, fleet.objective_argument)
	if target == null:
		NpcMissionRules.home(state, data, fleet)
		return
	var near: bool = NpcRules.inside(NpcRules.position(fleet), area)
	if not near and rng.roll(4, &"world.npc.pursuit_refresh") != 0:
		return
	fleet.target_x = target.world_x
	fleet.target_y = target.world_y
	# 直接写route6000/4000，不经set_destination清停港状态。
	fleet.route_filled.fill(false)
	fleet.route_slot = 0
	fleet.waypoint_active = false
	fleet.route_reaches_destination = false
	fleet.exact_target = near
	fleet.rebuild_route = true
	fleet.reset_step = false
	NpcMissionRules.clear_reserved(fleet)


static func reaction(
	state: GameState, data: GameData, fleet: Fleet, area: Rect2i, rng: GameRng
) -> void:
	if fleet.status_condition_6:
		return
	var captain: Person = state.person(fleet.admiral_id)
	if captain == null:
		return
	if BattleFleetRoles.reactive_pirate(fleet.slot) or BattleFleetRoles.rear_position(fleet.slot):
		if fleet.objective in [4, 5, 6]:
			give_up(state, data, fleet, captain, rng)
		elif fleet.objective in [8, 9] and state.calendar.tick % 12 == 0:
			guard(state, fleet, captain, rng)
	if (
		BattleFleetRoles.reactive_pirate(fleet.slot)
		and fleet.objective == 4
		and NpcRules.inside(NpcRules.position(fleet), area)
	):
		pirate(state, fleet, captain, rng)


static func give_up(
	state: GameState, data: GameData, fleet: Fleet, captain: Person, rng: GameRng
) -> void:
	var target: Fleet = NpcRules.target_fleet(state, fleet.objective_argument)
	if target == null:
		# 畸形引用不消费原本无法定义的Rn，正常域由pursuit/assignment保证。
		Diagnostics.warn(&"world.npc_reaction_target_missing")
		return
	if target.port_wait_days != 0:
		NpcMissionRules.home(state, data, fleet)
		return
	var bound: int = 15 if BattleFleetRoles.convoy_position(fleet.slot) else 30
	if captain.pursuit_roll_variant:
		bound *= 2
	if rng.roll(bound, &"world.npc.give_up") == 0:
		NpcMissionRules.home(state, data, fleet)


static func guard(state: GameState, fleet: Fleet, captain: Person, rng: GameRng) -> void:
	var group: int = BattleFleetRoles.nation(fleet.slot)
	for candidate: Fleet in NpcRules.ordered(state):
		if not BattleFleetRoles.original(candidate.slot):
			continue  # 原版反应池；扩展舰队不增加main随机取用。
		if (
			candidate == fleet
			or not candidate.status_condition_0
			or candidate.objective not in [5, 6, 7]
		):
			continue
		var target: Fleet = NpcRules.target_fleet(state, candidate.objective_argument)
		if target == null or BattleFleetRoles.nation(target.slot) != group:
			continue
		# R1也必须消费；多候选不break，class guard可拒绝后续改派。
		if rng.roll(2 if captain.guard_roll_variant else 1, &"world.npc.guard_reaction") == 0:
			NpcMissionRules.fleet_assignment(
				state,
				fleet,
				5 if BattleFleetRoles.convoy_position(fleet.slot) else 6,
				candidate.admiral_id
			)


static func pirate(state: GameState, fleet: Fleet, captain: Person, rng: GameRng) -> void:
	if rng.roll(3 if captain.guard_roll_variant else 2, &"world.npc.pirate_reaction") != 0:
		return
	var pool: Array[Fleet] = []
	for candidate: Fleet in NpcRules.ordered(state):
		if (
			not BattleFleetRoles.national(candidate.slot)
			or candidate == fleet
			or not candidate.status_condition_0
		):
			continue
		if candidate.admiral_id == state.player.hero_id and NpcMissionRules.rank(state) == 0:
			continue
		if BattleFleetRoles.merchant(candidate.slot) or candidate == state.player_fleet():
			pool.append(candidate)
	if pool.is_empty():
		# TODO(needs-research): 原R(0)异常域，无替代抽签或任意目标。
		Diagnostics.warn(&"world.npc_pirate_empty_pool")
		return
	var target: Fleet = pool[rng.roll(pool.size(), &"world.npc.pirate_target")]
	NpcMissionRules.fleet_assignment(state, fleet, 5, target.admiral_id)
