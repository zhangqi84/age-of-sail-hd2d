# MOD07-A:captain-swap、MOD07:B07:paired-swap-compact。
class_name ShipSlotRules
extends RefCounted


static func assign_captain(state: GameState, identity: int, ship_uid: int) -> bool:
	var target: ShipInventory = ShipRules.inventory(state, ship_uid)
	var desc: FleetShip = ShipRules.descriptor(state, ship_uid)
	var person: Person = state.person(identity)
	var fleet: Fleet = state.player_fleet()
	if target == null or desc == null or person == null or fleet == null or desc.activity != 1:
		return false
	if not fleet.ships.has(desc):
		return false
	if identity != state.player.hero_id and not state.party.person_ids.has(identity):
		return false
	var previous: Person = state.person(target.captain_id)
	if person.post in [Person.Post.ADMIRAL, Person.Post.CAPTAIN]:
		var ordered: Array[FleetShip] = fleet.ships.duplicate()
		ordered.sort_custom(_slot_less)
		for ship: FleetShip in ordered:
			var cargo: ShipInventory = ShipRules.inventory(state, ship.ship_uid)
			if ship.activity == 1 and cargo != null and cargo.captain_id == identity:
				cargo.captain_id = target.captain_id
				target.captain_id = identity
				return true  # 匹配交换不改双方岗位，允许同一船同一人。
	if previous != null and previous.post != Person.Post.ADMIRAL:
		previous.post = Person.Post.UNASSIGNED
	if person.post != Person.Post.ADMIRAL:
		person.post = Person.Post.CAPTAIN
	target.captain_id = identity
	return true


static func _slot_less(left: FleetShip, right: FleetShip) -> bool:
	return left.slot < right.slot


static func at_slot(state: GameState, slot: int) -> FleetShip:
	if slot < 0 or slot >= ShipRules.ACTIVE_CAPACITY + ShipRules.RESERVE_CAPACITY:
		return null
	var fleet: Fleet = state.player_fleet()
	var ships: Array[FleetShip] = state.reserve_ships
	var local_slot: int = slot - ShipRules.ACTIVE_CAPACITY
	if slot < ShipRules.ACTIVE_CAPACITY:
		if fleet == null:
			return null
		ships = fleet.ships
		local_slot = slot
	for ship: FleetShip in ships:
		if ship.slot == local_slot:
			return ship
	return null


static func swap(state: GameState, first: int, second: int) -> bool:
	var capacity: int = ShipRules.ACTIVE_CAPACITY + ShipRules.RESERVE_CAPACITY
	if state.player_fleet() == null or first < 0 or second < 0 or maxi(first, second) >= capacity:
		return false
	if first == second:
		return true
	var left: FleetShip = at_slot(state, first)
	var right: FleetShip = at_slot(state, second)
	_move(state, left, second)
	_move(state, right, first)
	# 255E9 整条互换 30 字节库存，空槽的残留 +1C 随记录一起换位。
	var residue: Array[int] = state.inventory_slot_health
	if maxi(first, second) < residue.size():
		var kept: int = residue[first]
		residue[first] = residue[second]
		residue[second] = kept
	sort_slots(state)
	return true


static func sort_slots(state: GameState) -> void:
	var fleet: Fleet = state.player_fleet()
	if fleet != null:
		fleet.ships.sort_custom(_slot_less)
	state.reserve_ships.sort_custom(_slot_less)


static func _move(state: GameState, ship: FleetShip, slot: int) -> void:
	if ship == null:
		return
	var fleet: Fleet = state.player_fleet()
	fleet.ships.erase(ship)
	state.reserve_ships.erase(ship)
	ship.slot = slot
	if slot < ShipRules.ACTIVE_CAPACITY:
		fleet.ships.append(ship)
	else:
		# FleetShip储备描述符用局部0..29，库存保留绝对10..39；两者不可混用。
		ship.slot -= ShipRules.ACTIVE_CAPACITY
		state.reserve_ships.append(ship)
	var cargo: ShipInventory = ShipRules.inventory(state, ship.ship_uid)
	if cargo != null:
		cargo.slot = slot


static func compact(state: GameState) -> void:
	# 当前槽：任何非活动(含建造中2)可作为孔；后续活动船与其成对交换。
	_compact_range(state, 0, ShipRules.ACTIVE_CAPACITY, false)
	# 储备槽：建造中2保留，孔仅非1/2；仅活动1向前移动，可越过建造槽。
	_compact_range(
		state,
		ShipRules.ACTIVE_CAPACITY,
		ShipRules.ACTIVE_CAPACITY + ShipRules.RESERVE_CAPACITY,
		true
	)


static func _compact_range(state: GameState, start: int, end: int, reserve: bool) -> void:
	for target: int in range(start, end):
		var row: FleetShip = at_slot(state, target)
		if row != null and (row.activity == 1 or (reserve and row.activity == 2)):
			continue
		for source: int in range(target + 1, end):
			var candidate: FleetShip = at_slot(state, source)
			if candidate != null and candidate.activity == 1:
				swap(state, target, source)
				break
