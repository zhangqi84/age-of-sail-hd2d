# MOD08中文3927F..392BF：分派上下文先写，等待归零才做整备/投资/交易。
class_name NpcPortFlow
extends RefCounted


static func arrival(world: WorldService, fleet: Fleet, rng: GameRng) -> void:
	var port: PortDef = world.data.port(fleet.objective_argument)
	if port == null:
		world.warn_once(&"world.npc_arrival_port_missing")
		return
	fleet.world_x = port.world_x
	fleet.world_y = port.world_y
	fleet.status_condition_4 = true
	fleet.status_condition_5 = true
	if fleet.objective == 3:
		fleet.status_condition_4 = false
	fleet.port_wait_days = rng.roll(8, &"world.npc.port_wait") + 8
	process(world, fleet, rng)


static func process(world: WorldService, fleet: Fleet, rng: GameRng) -> void:
	if fleet.objective not in [0, 1, 2, 9]:
		return
	if BattleFleetRoles.original(fleet.slot):
		world.last_dispatch_nation = BattleFleetRoles.nation(fleet.slot)
	if fleet.objective == 9:
		return  # 裸RET仍已写共享分派组。
	fleet.port_wait_days -= mini(fleet.port_wait_days, 1)
	if fleet.port_wait_days > 0:
		return
	var country: NationState = NpcMissionRules.nation(world.state, fleet)
	var no_business: bool = country != null and fleet.objective_argument == country.capital_port_id
	no_business = no_business or (fleet.objective == 1 and fleet.money_hundreds < 2)
	if fleet.objective in [1, 2] and no_business:
		NpcMissionRules.home(world.state, world.data, fleet)
		return
	match fleet.objective:
		0:
			if NpcBusiness.turnaround(world, fleet, rng):
				assign_after_turnaround(world, fleet, rng)
		1:
			NpcBusiness.invest(world, fleet)
		2:
			NpcBusiness.trade(world, fleet, rng)


## WD2完成回调；只在真实整备已完成后调用，保留selector及argument抽签次序。
static func assign_after_turnaround(world: WorldService, fleet: Fleet, rng: GameRng) -> bool:
	return NpcMissionRules.assign(
		world.state,
		world.data,
		fleet,
		NpcMissionRules.select_mode(world.state, world.data, fleet),
		rng
	)
