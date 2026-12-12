# MOD08:DOS-EN:NPC:CODE:tick/daily；近处逐tick与远处每日槽分别调度。
class_name NpcFlow
extends RefCounted


static func near(ctx: FlowContext, world: WorldService) -> FlowResult:
	var player: Fleet = ctx.state.player_fleet()
	if player == null or ctx.state.world.current_port_id >= 0:
		return FlowResult.make()
	var area: Rect2i = NpcRules.window(NpcRules.position(player))
	for fleet: Fleet in NpcRules.ordered(ctx.state):
		# 中文2021E/20390：每个槽（含玩家与不活动舰队）先写C2EA再判定。
		world.dispatch_slot = fleet.slot
		if fleet == player or not fleet.status_condition_0:
			continue
		var rng: GameRng = stream(ctx, fleet)
		if ctx.state.calendar.tick == 0 and fleet.status_condition_4:
			NpcPortFlow.process(world, fleet, rng)
		if (
			fleet.status_condition_4
			or not MoveRules.passable(ctx.data.world_map(), NpcRules.position(fleet))
		):
			continue
		if not NpcRules.inside(NpcRules.position(fleet), area):
			fleet.waypoint_active = false
			continue
		var target: Fleet = NpcRules.encounter_target(ctx.state, fleet, false, ctx.data)
		if target != null:
			# 1F9A8在C2EA仍为本槽时开战，战前剧情D1据此判定（#322）。
			var result: FlowResult = await EncounterFlow.run(ctx, world, fleet, target, false, rng)
			# 战后1617E→D71F→BD30可能经BCAE重扫C2EA，未建模，置未知。
			world.dispatch_slot = -1
			if result.kind != FlowResult.Kind.OK:
				return result
			# STORY-20：与玩家海战后，DS:3EA未置时BCAE把C2EA重扫到70、20390递增到71退出；
			# 3EA置位时20390直接退出。两种情况本tick剩余舰队都不再判定与移动。
			if result.data.has("battle_result"):
				return FlowResult.make()
			continue  # 即使K12未接入，本tick也不越过遭遇去移动。
		advance_near(world, fleet, area, rng)
	# 正常扫完C2EA为70（原版舰队槽数），38A4E对它越界，按未知处理。
	world.dispatch_slot = -1
	return FlowResult.make()


static func advance_near(world: WorldService, fleet: Fleet, area: Rect2i, rng: GameRng) -> void:
	arrived(world, fleet, area, rng, false)
	if fleet.status_condition_5 or not route(world, fleet, area):
		return
	var heading: int = NpcRules.heading(fleet, NpcRouteRules.effective(fleet, world.npc_graph))
	if heading == 8:
		fleet.status_condition_5 = true
	else:
		fleet.heading = heading
		NpcMoveRules.step(fleet, world.data.world_map(), area, heading, speed(world, fleet))


static func daily(ctx: FlowContext, world: WorldService, fleet: Fleet) -> FlowResult:
	if fleet != null:
		# 中文20529/20582：候选槽写入C2EA后再调日调度。
		world.dispatch_slot = fleet.slot
	if fleet == null or not fleet.status_condition_0 or fleet == ctx.state.player_fleet():
		return FlowResult.make()
	var player: Fleet = ctx.state.player_fleet()
	if player == null:
		return FlowResult.make()
	var area: Rect2i = NpcRules.window(NpcRules.position(player))
	if ctx.state.world.current_port_id == -1 and NpcRules.inside(NpcRules.position(fleet), area):
		# MOD08 NPC daily+24：近窗交给逐tick前仍写route80。
		fleet.waypoint_active = true
		return FlowResult.make()
	var rng: GameRng = stream(ctx, fleet)
	NpcReactionRules.pursuit(ctx.state, ctx.data, fleet, area, rng)
	NpcReactionRules.reaction(ctx.state, ctx.data, fleet, area, rng)
	var target: Fleet = NpcRules.encounter_target(ctx.state, fleet, true, ctx.data)
	if target != null:
		if NpcRules.inside(NpcRules.position(target), area):
			return FlowResult.make()
		var result: FlowResult = await EncounterFlow.run(ctx, world, fleet, target, true, rng)
		world.dispatch_slot = -1
		return result
	if fleet.status_condition_4:
		NpcPortFlow.process(world, fleet, rng)
		if fleet.status_condition_4:
			return FlowResult.make()
	# daily+6E..81：停港处理当天离港后继续导航和outside。
	if route(world, fleet, area):
		NpcMoveRules.outside(
			fleet, NpcRouteRules.effective(fleet, world.npc_graph), ctx.data.world_map(), area
		)
		arrived(world, fleet, area, rng, true)
	return FlowResult.make()


static func arrived(
	world: WorldService, fleet: Fleet, area: Rect2i, rng: GameRng, far: bool
) -> void:
	if NpcRules.position(fleet) != Vector2i(fleet.target_x, fleet.target_y):
		return
	if fleet.objective == 4:
		if far and rng.roll(10, &"world.npc.patrol_home") == 0:
			NpcMissionRules.home(world.state, world.data, fleet)
	elif fleet.objective in [5, 6, 7, 8, 10]:
		# 抵达刷新无R4门，route6000/4000，flags&CF。
		var target: Fleet = NpcRules.target_fleet(world.state, fleet.objective_argument)
		if target != null:
			NpcMissionRules.set_destination(fleet, NpcRules.position(target))
			fleet.exact_target = NpcRules.inside(NpcRules.position(fleet), area)
			fleet.reset_step = false
	else:
		NpcPortFlow.arrival(world, fleet, rng)


static func route(world: WorldService, fleet: Fleet, area: Rect2i) -> bool:
	if NpcRouteRules.prepare(fleet, world.npc_graph, world.data.world_map(), area):
		return true
	if (
		not fleet.status_condition_6
		and NpcRules.position(fleet) == Vector2i(fleet.target_x, fleet.target_y)
	):
		NpcMissionRules.home(world.state, world.data, fleet)
	world.warn_once(&"world.npc_route_unresolved")
	return false


static func stream(ctx: FlowContext, fleet: Fleet) -> GameRng:
	return ctx.rng.main if BattleFleetRoles.original(fleet.slot) else ctx.rng.ext


## DOS-EN 1FF3A（MOD08:DOS-EN:NPC:RULE:npc-speed）：开头按舰队 +2A 取提督一人的航海等级与航术，
## 逐船只读船型、帆力、舵力与桨船位；不读逐船船长。RC-435：原先逐船找 ShipInventory 取船长，
## NPC 舰队没有 ShipInventory，近窗航速恒为 0、舰队原地不动。
static func speed(world: WorldService, fleet: Fleet) -> int:
	var commodore: Person = world.state.person(fleet.admiral_id)
	if commodore == null:
		world.warn_once(&"world.npc_commodore_missing")
		return 0
	var ships: Array[SailingShip] = []
	for desc: FleetShip in fleet.ships:
		if desc.activity != 1:
			continue
		var ship: Ship = world.state.ship(desc.ship_uid)
		if ship == null:
			world.warn_once(&"world.npc_ship_reference_missing")
			return 0
		var definition: ShipTypeDef = world.data.ship_type(ship.type_id)
		if definition == null:
			return 0
		var projected: SailingShip = SailingShip.new()
		projected.power = desc.sails
		projected.tacking = desc.rudder
		projected.nav_level = commodore.nav_level
		projected.seamanship = commodore.seamanship
		projected.wind_floor_disabled = ship.wind_floor_disabled
		projected.coefficient = world.data.wind_coefficient(
			absi(world.state.voyage.wind_direction - fleet.heading),
			definition.wind_matrix_column,
			false
		)
		if projected.coefficient < 0:
			return 0
		ships.append(projected)
	var control: VoyageControl = world.state.voyage
	return NpcRules.speed(
		ships,
		control.wind_speed,
		control.wind_direction,
		fleet.heading,
		control.current_direction,
		control.current_speed
	)
