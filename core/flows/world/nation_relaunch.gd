# MOD08 monthly-relaunch 中文1D972..1DBF5；旗舰重复计数10次缺陷保留。
class_name NationRelaunch
extends RefCounted


static func run(ctx: FlowContext, rng: GameRng) -> void:
	if ctx.services.fleet == null:
		Diagnostics.warn(&"world.relaunch_writer_missing")
		return
	for fleet: Fleet in NpcRules.ordered(ctx.state):
		if (
			not BattleFleetRoles.original(fleet.slot)
			or BattleFleetRoles.position(fleet.slot) == 0
			or fleet.status_condition_0
		):
			continue
		var flagship: FleetShip = NationDomain.ship_at(fleet, 0)
		var count: int = 10 if flagship != null and flagship.activity == 1 else 0
		if rng.roll(2, &"world.relaunch.flagship_gate") + 4 > count:
			continue
		activate(ctx, fleet, rng)


static func activate(ctx: FlowContext, fleet: Fleet, rng: GameRng) -> bool:
	var nation: int = BattleFleetRoles.nation(fleet.slot)
	var country: NationState = BattleWorldCommit.nation(ctx.state, nation)
	if country == null or not ctx.data.has_id(&"ports", country.capital_port_id):
		Diagnostics.warn(&"world.relaunch_capital_missing")
		return false
	var new_person: bool = rng.roll(2, &"world.relaunch.branch") != 0
	var candidate: Person
	for person: Person in NationDomain.persons(ctx.state, ctx.data, NationDomain.FIRST_GENERIC):
		if new_person:
			if not person.fleet_interaction_eligible:
				candidate = person
				break
		elif (
			person.fleet_link == Person.FleetLink.NONE
			and person.fleet_interaction_eligible
			and (
				(nation == NationDomain.PIRATES and person.affinity_group >= 2)
				or (
					nation != NationDomain.PIRATES
					and person.nation_id == nation
					and not person.national_command_modifier
				)
			)
		):
			candidate = person
			break
	if candidate == null:
		return false
	if new_person:
		var personality: int = 2
		var affiliation: int = nation
		if nation == NationDomain.PIRATES:
			affiliation = rng.roll(6, &"world.relaunch.nation")
		else:
			personality = rng.roll(2, &"world.relaunch.personality")
		if not NationPersonnel.regenerate(ctx, candidate.id, affiliation, personality, rng):
			return false
	if not ctx.services.fleet.commit_world_person(
		candidate.id,
		{
			"fleet_link": "fleet",
			"fleet_uid": fleet.uid,
			"raw_fleet_index": fleet.slot,
			"port_id": -1,
			"post": "admiral"
		}
	):
		return false
	ctx.services.fleet.commit_world_admiral(fleet.uid, candidate.id)
	var port: PortDef = ctx.data.port(country.capital_port_id)
	fleet.world_x = port.world_x
	fleet.world_y = port.world_y
	fleet.home_port_id = country.capital_port_id
	NpcMissionRules.home(ctx.state, ctx.data, fleet)
	fleet.money_hundreds = IntOps.u16(
		(
			IntOps.div_trunc(IntOps.s16(country.guild_profit), 10)
			+ 1
			+ rng.roll(3, &"world.relaunch.treasury")
		)
	)
	fleet.goods_id = -1
	fleet.goods_amount = 0
	fleet.item_ids.fill(-1)
	fleet.port_wait_days = rng.roll(10, &"world.relaunch.delay") + 5
	fleet.status_condition_0 = true
	fleet.status_condition_1 = false
	fleet.status_condition_2 = false
	fleet.status_condition_3 = false
	fleet.status_condition_4 = true
	fleet.status_condition_5 = true
	fleet.status_condition_6 = false
	fleet.status_condition_7 = false
	NationRebuild.refresh(fleet)
	return true
