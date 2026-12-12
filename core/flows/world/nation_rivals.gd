# MOD08 rival-growth-ships 中文1DE71..1E081；使用K09模板描述符写回。
class_name NationRivals
extends RefCounted

# MAIN477F0..477F3，rank仅作8位SHR计数，不参与索引。
const UPGRADE_TABLE: Array[int] = [0x05, 0xbc, 0x15, 0x02]


static func template_slot(kind: int, rank: int) -> int:
	var shift: int = IntOps.u8(4 * IntOps.div_trunc(IntOps.u8(rank), 5)) & 31
	return 49 + ((UPGRADE_TABLE[kind] >> shift) & 15)


static func original_id(data: GameData, person: Person) -> int:
	var key: String = data.key_of(&"persons", person.id)
	return int(key.trim_prefix("original:person:")) if key.begins_with("original:person:") else -1


static func eligible(person: Person, fleet: Fleet, ordinal: int) -> bool:
	if fleet == null or not BattleFleetRoles.original(fleet.slot):
		return false
	if ordinal >= 0 and ordinal < 6:
		return true
	return (
		person.fleet_interaction_eligible
		and person.rival_gift_eligible
		and person.post == Person.Post.ADMIRAL
		and not BattleFleetRoles.national_front(fleet.slot)
	)


static func kind_for(ordinal: int, fleet: Fleet) -> int:
	if ordinal < 6:
		return ordinal if ordinal < 3 else (3 if ordinal == 5 else 0)
	return 2 if BattleFleetRoles.rear_voyager(fleet.slot) else 1


static func replace_slot(fleet: Fleet) -> int:
	var chosen: int = 0
	var minimum: int = 256
	for slot: int in ShipRules.ACTIVE_CAPACITY:
		var row: FleetShip = NationDomain.ship_at(fleet, slot)
		if row == null or row.activity != 1:
			return slot
		if row.raw_ship_index < minimum:
			minimum = row.raw_ship_index
			chosen = slot
	return chosen


static func ships(ctx: FlowContext, rng: GameRng) -> void:
	var player: Fleet = ctx.state.player_fleet()
	var fame: HeroFame = BattleWorldCommit.fame(ctx.state)
	if ctx.services.fleet == null or player == null or fame == null:
		Diagnostics.warn(&"world.rival_ship_inputs_missing")
		return
	for person: Person in NationDomain.persons(ctx.state, ctx.data):
		if person.id == ctx.state.player.hero_id or person.fleet_link != Person.FleetLink.FLEET:
			continue
		var fleet: Fleet = ctx.state.fleet(person.fleet_uid)
		var ordinal: int = original_id(ctx.data, person)
		if not eligible(person, fleet, ordinal) or fleet == player:
			continue
		# 原1DF9D JNZ继续，强者0跳过，弱者不取此R3。
		NationRebuild.refresh(player)
		NationRebuild.refresh(fleet)
		if fleet.strength >= player.strength and rng.roll(3, &"world.rival.strength_gate") == 0:
			continue
		var template: int = template_slot(kind_for(ordinal, fleet), fame.rank)
		if ShipRules.npc_template(ctx.state, template) == null:
			Diagnostics.warn(&"world.rival_template_missing")
			continue
		var cannon: int = rng.roll(3, &"world.rival.cannon") + 1
		if ctx.services.fleet.fill_world_ship(fleet.uid, replace_slot(fleet), template, cannon):
			NationRebuild.refresh(fleet)
