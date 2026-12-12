# #72 / 中文16068..1617E、1819C..18248；原70记录域按slot扫描，不扩张外交资格。
class_name SupportRules
extends RefCounted


static func nearby(state: GameState, point: Vector2i) -> Array[Fleet]:
	var result: Array[Fleet] = []
	for fleet: Fleet in NpcRules.ordered(state):
		if not BattleFleetRoles.original(fleet.slot):
			continue  # 原记录域，不是现代舰队实体容量。
		if not fleet.status_condition_0 or fleet.status_condition_4:
			continue
		if fleet.admiral_id in [-1, StateReferences.NONE_BYTE, state.player.hero_id]:
			continue
		if absi(fleet.world_x - point.x) <= 2 and absi(fleet.world_y - point.y) <= 2:
			result.append(fleet)
	return result


## 返回攻击援军、防守援军uid；同国时先防守，单候选不填两侧。
static func choose(
	state: GameState, attacker: Fleet, defender: Fleet, notices: Array[Vector2i] = []
) -> Array[int]:
	var candidates: Array[Fleet] = nearby(state, NpcRules.position(state.player_fleet()))
	var selected: Array[int] = [-1, -1]
	var hero: Person = state.person(state.player.hero_id)
	if hero == null or hero.nation_id == 6:
		return selected
	for candidate: Fleet in candidates:
		if candidate.admiral_id in [attacker.admiral_id, defender.admiral_id]:
			continue
		var captain: Person = state.person(candidate.admiral_id)
		if captain == null or captain.fleet_link != Person.FleetLink.FLEET:
			continue
		var linked: Fleet = state.fleet(captain.fleet_uid)
		if linked == null or not BattleFleetRoles.support_candidate(linked.slot):
			continue
		var nation: int = BattleFleetRoles.nation(linked.slot)
		if selected[1] < 0 and nation == BattleFleetRoles.nation(defender.slot):
			selected[1] = linked.uid
			notices.append(Vector2i(1, linked.uid))
		elif selected[0] < 0 and nation == BattleFleetRoles.nation(attacker.slot):
			selected[0] = linked.uid
			notices.append(Vector2i(0, linked.uid))
	return selected
