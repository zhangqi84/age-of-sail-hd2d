# #56对K09的适配：MOD07-A:script-join-reuse、B05:gifts-inherited。
# 与普通雇佣/购买分开；每条原生命令独立提交，不做补偿回滚。
class_name ScriptFleetRules
extends RefCounted


static func join(state: GameState, person_id: int) -> bool:
	var person: Person = state.person(person_id)
	var hero: Person = state.person(state.player.hero_id)
	var fleet: Fleet = state.player_fleet()
	if person == null or hero == null or fleet == null:
		return false
	var slot: int = RosterRules.free_slot(state.party)
	if slot >= 0:
		state.party.person_ids[slot] = person_id
	person.post = Person.Post.UNASSIGNED
	person.fleet_link = Person.FleetLink.FLEET
	person.fleet_uid = fleet.uid
	person.raw_fleet_index = fleet.slot
	person.port_id = hero.port_id
	return true


static func reserve(state: GameState, data: GameData, type_id: int) -> int:
	var uid: int = ShipRules.acquire(state, data, type_id)
	if uid >= 0:
		var desc: FleetShip = ShipRules.descriptor(state, uid)
		desc.activity = 2
		desc.crew = 0
	return uid


## name_text_id 非空时只记文本 ID，custom_name 留空，显示时按当前语言查文本；
## 原版把格式化后的船名复制进船记录，现代实现不把显示文本存进状态，
## 以免语言切换或文案审定改写改变存档（#332）。带运行时参数的文本仍存格式化结果。
static func activate(state: GameState, ship_name: String, name_text_id: String = "") -> int:
	var fleet: Fleet = state.player_fleet()
	if fleet == null or not ShipRules.valid_name(ship_name):
		return -1  # DEC-DEFECTS：拒绝异常名称，不撤销F9。
	var reserved: FleetShip
	var hero_used: bool = false
	for desc: FleetShip in fleet.ships:
		if desc.activity == 2 and reserved == null:
			reserved = desc
		var inventory: ShipInventory = ShipRules.inventory(state, desc.ship_uid)
		if inventory != null and inventory.captain_id == state.player.hero_id:
			hero_used = true
	if reserved == null:
		return -1
	var captain: Person = null if hero_used else state.person(state.player.hero_id)
	if captain == null:
		for person: Person in RosterRules.members(state):
			if person.post > Person.Post.CAPTAIN:
				captain = person
				break
	var ship: Ship = state.ship(reserved.ship_uid)
	var cargo: ShipInventory = ShipRules.inventory(state, reserved.ship_uid)
	if captain == null or ship == null or cargo == null:
		return -1
	if name_text_id.is_empty():
		ship.custom_name = ship_name
	else:
		ship.name_text_id = name_text_id
		ship.custom_name = ""
	cargo.captain_id = captain.id
	captain.post = (
		Person.Post.ADMIRAL if captain.id == state.player.hero_id else Person.Post.CAPTAIN
	)
	reserved.activity = 1
	# MOD07 B05 / frozen effects-contract.activate：活动船耐久和，ceil(sum/5)后u8。
	var durability: int = 0
	for desc: FleetShip in fleet.ships:
		if desc.activity == 1:
			durability += desc.durability
	fleet.strength = IntOps.u8(IntOps.div_trunc(durability + 4, 5))
	if durability == 0:
		fleet.status_condition_0 = false
	return ship.uid
