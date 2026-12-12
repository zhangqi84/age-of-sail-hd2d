# #76批准6207376700；MOD10 CB4中文15238、15E4B。
# K12给出结果，K09仅验证引用及记录边界；不在此抽随机或计算伤害。
class_name BattleFleetCommit
extends RefCounted

# 与 ContentSpecs 的 FleetShip / ShipInventory / Person 存储边界逐项一致。
const SHIP_FIELDS: Dictionary = {
	"crew": Vector2i(-32768, 32767),
	"durability": Vector2i(0, 255),
	"max_durability": Vector2i(0, 255),
	"rudder": Vector2i(0, 255),
	"sails": Vector2i(0, 255),
	"activity": Vector2i(0, 3),
}
const INVENTORY_FIELDS: Dictionary = {
	"water": Vector2i(-32768, 32767),
	"food": Vector2i(-32768, 32767),
	"materials": Vector2i(-32768, 32767),
	"ammunition": Vector2i(-32768, 32767),
	"secondary_crew_percent": Vector2i(0, 100),
	"sailing_crew_percent": Vector2i(0, 100),
	"crew_health": Vector2i(0, 100),
	"captain_id": Vector2i(-1, 2147483647),
}
const PERSON_FIELDS: Dictionary = {
	"swordplay": Vector2i(0, 100),
	"courage": Vector2i(0, 100),
	"post": Vector2i(0, 6),
	"port_id": Vector2i(-1, 2147483647),
	"fleet_uid": Vector2i(-1, 2147483647),
	"fleet_link": Vector2i(0, 3),
	"raw_fleet_index": Vector2i(0, 255),
	"nation_id": Vector2i(0, 15),
}


static func bounded(values: Dictionary, fields: Dictionary) -> bool:
	if values.is_empty():
		return false
	for key: Variant in values:
		if not fields.has(key) or not values[key] is int:
			return false
		var limits: Vector2i = fields[key]
		if values[key] < limits.x or values[key] > limits.y:
			return false
	return true


static func reject() -> bool:
	Diagnostics.warn(&"fleet.battle_commit_rejected")
	return false


static func ship(
	state: GameState, fleet_uid: int, descriptor_uid: int, ship_uid: int, values: Dictionary
) -> bool:
	var owner: Fleet = state.fleet(fleet_uid)
	if owner == null or state.ship(ship_uid) == null or not bounded(values, SHIP_FIELDS):
		return reject()
	for desc: FleetShip in owner.ships:
		if desc.uid == descriptor_uid and desc.ship_link == "ship" and desc.ship_uid == ship_uid:
			for key: String in values:
				desc.set(key, values[key])
			return true
	return reject()


static func inventory(state: GameState, ship_uid: int, values: Dictionary) -> bool:
	var row: ShipInventory = ShipRules.inventory(state, ship_uid)
	if row == null or state.ship(ship_uid) == null or not inventory_valid(state, values):
		return reject()
	# ShipInventory schema条件必须按合并后的整条记录检查，不能只查本次补丁。
	if values.get("captain_id", row.captain_id) != -1 and row.delivery_port_id != -1:
		return reject()
	for key: String in values:
		row.set(key, values[key])
	return true


static func inventory_valid(state: GameState, values: Dictionary) -> bool:
	if not bounded(values, INVENTORY_FIELDS):
		return false
	var captain: int = values.get("captain_id", -1)
	return captain == -1 or state.person(captain) != null


static func person(state: GameState, person_id: int, values: Dictionary) -> bool:
	var row: Person = state.person(person_id)
	var numeric: Dictionary = values.duplicate()
	if numeric.has("fleet_interaction_eligible"):
		if not numeric["fleet_interaction_eligible"] is bool:
			return reject()
		numeric.erase("fleet_interaction_eligible")
	if (
		row == null
		or (not numeric.is_empty() and not bounded(numeric, PERSON_FIELDS))
		or values.is_empty()
	):
		return reject()
	var link: int = values.get("fleet_link", row.fleet_link)
	var uid: int = values.get("fleet_uid", row.fleet_uid)
	if (
		(link == Person.FleetLink.FLEET and state.fleet(uid) == null)
		or (link != Person.FleetLink.FLEET and uid != -1)
	):
		return reject()
	for key: String in values:
		row.set(key, values[key])
	return true


## 中文俘获复制实例22字节；复用槽保留figurehead，复制敌船而不是移走敌实体。
static func capture(
	state: GameState,
	source_uid: int,
	slot: int,
	captain_id: int,
	condition: Dictionary,
	supplies: Dictionary,
	source_desc_uid: int = -1
) -> int:
	var source: Ship = state.ship(source_uid)
	var owner: Fleet = state.player_fleet()
	var captain: Person = state.person(captain_id)
	var instance_slot: int = ShipRules.free_instance(state)
	if (
		source == null
		or source.type_id in [-1, StateReferences.NONE_BYTE]
		or owner == null
		or captain == null
		or instance_slot < 0
		or slot < 0
		or slot >= ShipRules.ACTIVE_CAPACITY
	):
		reject()
		return -1
	var previous: FleetShip = ShipSlotRules.at_slot(state, slot)
	if (
		(previous != null and previous.activity in [1, 2])
		or (
			captain.post <= Person.Post.CAPTAIN
			and not RosterRules.auto_captain_candidates(state).has(captain_id)
		)
	):
		reject()
		return -1
	if (
		not bounded(condition, SHIP_FIELDS)
		or not inventory_valid(state, supplies)
		or supplies.has("captain_id")
	):
		reject()
		return -1
	var source_desc: FleetShip = null
	for group: Fleet in state.fleets:
		for desc: FleetShip in group.ships:
			# NPC船槽共用模板船记录（COMBAT-21）：给出船槽uid时按它取，不取同ship_uid的别的船槽。
			if (
				desc.ship_link == "ship"
				and desc.ship_uid == source_uid
				and (source_desc_uid < 0 or desc.uid == source_desc_uid)
			):
				source_desc = desc
	if source_desc == null:
		reject()
		return -1
	var copy: Ship = Ship.from_dict(source.to_dict())
	var new_desc: FleetShip = FleetShip.from_dict(source_desc.to_dict())
	if copy == null or new_desc == null:
		reject()
		return -1
	var cargo: ShipInventory = ShipInventory.new()
	cargo.slot = slot
	cargo.captain_id = captain_id
	cargo.delivery_port_id = -1
	cargo.cargo_goods_ids.assign([-1, -1, -1, -1, -1])
	cargo.cargo_amounts.assign([0, 0, 0, 0, 0])
	for old: ShipInventory in state.inventories:
		if old.slot == slot:
			cargo.figurehead = old.figurehead
	for key: String in condition:
		new_desc.set(key, condition[key])
	for key: String in supplies:
		cargo.set(key, supplies[key])
	# 全部校验完成后才分配身份、写入；失败不消耗uid或留下半条捕获记录。
	ShipRules.retire_reused_instance(state, instance_slot)
	copy.uid = state.alloc_uid()
	copy.slot = instance_slot
	new_desc.uid = state.alloc_uid()
	new_desc.ship_uid = copy.uid
	new_desc.ship_link = "ship"
	new_desc.raw_ship_index = instance_slot
	new_desc.slot = slot
	cargo.uid = state.alloc_uid()
	cargo.ship_uid = copy.uid
	if previous != null:
		owner.ships.erase(previous)
	for old: ShipInventory in state.inventories.duplicate():
		if old.slot == slot:
			state.inventories.erase(old)
	state.ships.append(copy)
	state.inventories.append(cargo)
	owner.ships.append(new_desc)
	# 原版 15361 写 duty2：大副、会计、航海长、无职伙伴改任船长；主角提督不降职（同 ShipSlotRules）。
	if captain.post != Person.Post.ADMIRAL:
		captain.post = Person.Post.CAPTAIN
	ShipSlotRules.sort_slots(state)
	return copy.uid


## 解散只清描述符活动和负责人；实例与人物释放分别提交，不删除实体。
static func disband(state: GameState, fleet_uid: int) -> bool:
	var owner: Fleet = state.fleet(fleet_uid)
	if owner == null:
		return reject()
	for desc: FleetShip in owner.ships:
		desc.activity = 0
		desc.cannon_type = 0
		desc.equipment_condition_8 = false
		desc.equipment_condition_64 = false
		desc.equipment_condition_128 = false
	owner.admiral_id = -1
	return true


## 中文AFEB..B0C4：保留记录/uid；+08连续写25/50，+09确实不写。
static func release(state: GameState, ship_uid: int) -> bool:
	var ship_row: Ship = state.ship(ship_uid)
	var desc: FleetShip = ShipRules.descriptor(state, ship_uid)
	var cargo: ShipInventory = ShipRules.inventory(state, ship_uid)
	if ship_row == null or desc == null or cargo == null:
		return reject()
	var captain: Person = state.person(cargo.captain_id)
	if captain == null:
		return reject()
	ship_row.type_id = -1
	ship_row.material = 0
	ship_row.wind_floor_disabled = false
	ship_row.navigation_condition_8 = false
	ship_row.navigation_condition_32 = false
	ship_row.navigation_condition_64 = false
	ship_row.navigation_condition_128 = false
	ship_row.cannon_capacity = 0
	ship_row.crew_capacity = 0
	ship_row.cargo_capacity = 0
	desc.crew = 0
	for key: String in ["durability", "max_durability", "rudder", "sails", "cannons"]:
		desc.set(key, 255)
	desc.cannon_type = 0
	desc.activity = 0
	desc.equipment_condition_8 = false
	desc.equipment_condition_64 = false
	desc.equipment_condition_128 = false
	for key: String in [
		"water", "food", "materials", "ammunition", "load_cache", "crew_health", "figurehead"
	]:
		cargo.set(key, 0)
	cargo.cargo_goods_ids.fill(-1)
	cargo.cargo_amounts.fill(0)
	cargo.captain_id = -1
	cargo.delivery_port_id = -1
	cargo.secondary_crew_percent = 50
	if captain.id != state.player.hero_id:
		captain.post = Person.Post.UNASSIGNED
	return true
