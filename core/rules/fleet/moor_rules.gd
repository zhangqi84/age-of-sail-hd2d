# MOD06:SHIPYARD:PE:mooring-three，4232F0/4234B0/423780；#67批准K09写入。
# 继承已核Windows共同合同；DOS等价未独立补证。船与货舱按UID一起换槽。
class_name MoorRules
extends RefCounted


static func cache(state: GameState, port: int) -> Dictionary:
	var parked: Array[int] = []
	var slots: Array[int] = []
	for slot: int in range(10, 40):
		var desc: FleetShip = ShipSlotRules.at_slot(state, slot)
		if desc == null or desc.activity != 1:
			continue
		var inv: ShipInventory = ShipRules.inventory(state, desc.ship_uid)
		if inv != null and inv.delivery_port_id == port and inv.captain_id == -1:
			parked.append(desc.ship_uid)
			slots.append(slot)
	if slots.size() > 5:
		# TODO(needs-research): 任意存档可破坏原五泊位前提；不复制缓存越界。
		Diagnostics.warn(&"harbor.moor_cache_overflow")
		return {"valid": false, "parked": parked, "slots": slots, "people": 0}
	for slot: int in range(10, 40):
		if slots.size() >= 5:
			break
		var desc: FleetShip = ShipSlotRules.at_slot(state, slot)
		if desc == null or desc.activity not in [1, 2]:
			slots.append(slot)
	var people: int = 1
	for identifier: int in state.party.person_ids:
		if identifier != -1:
			people += 1
	return {"valid": true, "parked": parked, "slots": slots, "people": mini(10, people)}


static func captain(state: GameState, exchanged_slot: int = -1) -> int:
	var used: Array[int] = []
	for slot: int in 10:
		if slot == exchanged_slot:
			continue
		var desc: FleetShip = ShipSlotRules.at_slot(state, slot)
		if desc != null:
			var inv: ShipInventory = ShipRules.inventory(state, desc.ship_uid)
			if inv != null:
				used.append(inv.captain_id)
	if not used.has(state.player.hero_id):
		return state.player.hero_id
	for identity: int in state.party.person_ids:
		var person: Person = state.person(identity)
		if person != null and person.post > Person.Post.CAPTAIN and not used.has(identity):
			return identity
	return -1


static func clear_crew(state: GameState, slot: int, port: int) -> void:
	var desc: FleetShip = ShipSlotRules.at_slot(state, slot)
	if desc == null:
		return
	desc.crew = 0
	var inv: ShipInventory = ShipRules.inventory(state, desc.ship_uid)
	if inv != null:
		inv.crew_health = 0
		inv.captain_id = -1
		inv.delivery_port_id = port


static func store(state: GameState, uid: int, port: int) -> bool:
	var desc: FleetShip = ShipRules.descriptor(state, uid)
	var inv: ShipInventory = ShipRules.inventory(state, uid)
	var info: Dictionary = cache(state, port)
	var parked_ids: Array = info.parked
	var slots: Array = info.slots
	if desc == null or inv == null or not info.valid or not state.player_fleet().ships.has(desc):
		return false
	if (
		desc.activity != 1
		or inv.captain_id == state.player.hero_id
		or parked_ids.size() == slots.size()
	):
		return false
	var old: Person = state.person(inv.captain_id)
	var first: int = desc.slot
	var second: int = slots[parked_ids.size()]
	ShipSlotRules.swap(state, first, second)
	clear_crew(state, first, -1)
	clear_crew(state, second, port)
	if old != null:
		old.post = Person.Post.UNASSIGNED
	return true


static func restore(state: GameState, uid: int, port: int) -> bool:
	var info: Dictionary = cache(state, port)
	var parked_ids: Array = info.parked
	var slots: Array = info.slots
	if not info.valid or not parked_ids.has(uid) or SupplyRules.active(state).size() == info.people:
		return false
	var first: int = -1
	for slot: int in 10:
		var desc: FleetShip = ShipSlotRules.at_slot(state, slot)
		if desc == null or desc.activity != 1:
			first = slot
			break
	var selected: int = captain(state, first)
	if first < 0 or selected < 0:
		# TODO(needs-research): 原无人候选读取残留首项；不制造角色，也不声称原版拒绝。
		Diagnostics.warn(&"harbor.moor_restore_invalid_roster")
		return false
	var inv: ShipInventory = ShipRules.inventory(state, uid)
	var second: int = inv.slot
	ShipSlotRules.swap(state, first, second)
	clear_crew(state, first, -1)
	clear_crew(state, second, port)
	inv.captain_id = selected
	state.person(selected).post = Person.Post.CAPTAIN
	return true


static func exchange(state: GameState, active_uid: int, parked_uid: int, port: int) -> bool:
	var active: FleetShip = ShipRules.descriptor(state, active_uid)
	var parked: FleetShip = ShipRules.descriptor(state, parked_uid)
	var info: Dictionary = cache(state, port)
	var parked_ids: Array = info.parked
	if active == null or parked == null or not info.valid or not parked_ids.has(parked_uid):
		return false
	if not state.player_fleet().ships.has(active) or active.activity != 1:
		return false
	var old: ShipInventory = ShipRules.inventory(state, active_uid)
	var incoming: ShipInventory = ShipRules.inventory(state, parked_uid)
	var capacity: int = IntOps.s16(state.ship(parked_uid).crew_capacity)
	var crew: int = mini(IntOps.s16(active.crew), capacity)
	if crew < 0:
		Diagnostics.warn(&"harbor.moor_negative_capacity")
		return false
	var first: int = active.slot
	var second: int = incoming.slot
	ShipSlotRules.swap(state, first, second)
	parked.crew = crew
	incoming.crew_health = old.crew_health
	incoming.captain_id = old.captain_id
	incoming.delivery_port_id = -1
	clear_crew(state, second, port)
	return true
