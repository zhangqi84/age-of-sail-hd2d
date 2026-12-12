# MOD07:B01/B02/B06/B07：实例和船槽独立，现代身份采用uid。
class_name ShipRules
extends RefCounted

const ACTIVE_CAPACITY: int = 10
const INSTANCE_CAPACITY: int = 40
const RESERVE_CAPACITY: int = 30
const CARGO_SLOTS: int = 5
const NAME_BYTES: int = 14  # 只作原记录布局证据；现代文本按格校验。
const NAME_CELLS: int = 7  # 7为#121裁定；中文15324 AL=7用途待查。


## 中文1D438..1D499只填9字节槽，1D583/1E056直接引用40..64的模板。
## 不分配0..39动态实例或玩家库存；现代描述符身份在首次使用该槽时分配。
static func fill_npc_template(
	state: GameState,
	data: GameData,
	fleet_uid: int,
	slot: int,
	template_slot: int,
	cannon_type: int
) -> bool:
	var fleet: Fleet = state.fleet(fleet_uid)
	if (
		fleet == null
		or fleet == state.player_fleet()
		or slot < 0
		or slot >= ACTIVE_CAPACITY
		or cannon_type < 1
		or cannon_type > 6
	):
		return false
	var template: Ship = npc_template(state, template_slot)
	if template == null or not data.has_id(&"ship_types", template.type_id):
		return false
	var definition: ShipTypeDef = data.ship_type(template.type_id)
	var desc: FleetShip
	for row: FleetShip in fleet.ships:
		if row.slot == slot:
			desc = row
	var created: bool = desc == null
	if created:
		desc = FleetShip.new()
		desc.slot = slot
		desc.uid = state.alloc_uid()
	desc.ship_link = "ship"
	desc.ship_uid = template.uid
	desc.raw_ship_index = template_slot
	desc.crew = IntOps.s16(template.crew_capacity)
	desc.cannons = template.cannon_capacity
	desc.durability = definition.base_durability
	desc.max_durability = definition.base_durability
	desc.rudder = definition.base_rudder
	desc.sails = definition.base_sails
	desc.cannon_type = cannon_type
	desc.activity = 1
	desc.equipment_condition_8 = false
	desc.equipment_condition_64 = false
	desc.equipment_condition_128 = false
	if created:
		fleet.ships.append(desc)
	return true


static func npc_template(state: GameState, slot: int) -> Ship:
	# 这是原版静态模板域，不把此边界用作扩展船型身份推断。
	if slot < 40 or slot > 64:
		return null
	for ship: Ship in state.ships:
		if ship.slot == slot and ship.type_id == slot - 40:
			return ship
	return null


static func inventory(state: GameState, ship_uid: int) -> ShipInventory:
	for value: ShipInventory in state.inventories:
		if value.ship_uid == ship_uid:
			return value
	return null


static func descriptor(state: GameState, ship_uid: int) -> FleetShip:
	var fleet: Fleet = state.player_fleet()
	if fleet != null:
		for value: FleetShip in fleet.ships:
			if value.ship_uid == ship_uid and value.ship_link == "ship":
				return value
	for value: FleetShip in state.reserve_ships:
		if value.ship_uid == ship_uid and value.ship_link == "ship":
			return value
	return null


static func free_current(fleet: Fleet) -> int:
	for slot: int in ACTIVE_CAPACITY:
		var occupied: bool = false
		for row: FleetShip in fleet.ships:
			if row.slot == slot and row.activity in [1, 2]:
				occupied = true
		if not occupied:
			return slot
	return -1


static func free_instance(state: GameState) -> int:
	for slot: int in INSTANCE_CAPACITY:
		var occupied: bool = false
		for row: Ship in state.ships:
			if row.slot == slot and row.type_id not in [-1, StateReferences.NONE_BYTE]:
				occupied = true
		if not occupied:
			return slot
	# DEC-DEFECTS：不复现满40覆盖实例0；不破坏既存实体。
	return -1


## DEC-DEFECTS：仅在空实例槽真正复用时结束旧身份；释放/解散时仍保留记录。
## 旧描述符保留raw索引但改为悬空，绝不能让旧uid或旧槽偷偷指向新俘获船。
static func retire_reused_instance(state: GameState, slot: int) -> void:
	for old: Ship in state.ships.duplicate():
		if old.slot != slot or old.type_id not in [-1, StateReferences.NONE_BYTE]:
			continue
		var descriptors: Array[FleetShip] = state.reserve_ships.duplicate()
		for fleet: Fleet in state.fleets:
			descriptors.append_array(fleet.ships)
		for desc: FleetShip in descriptors:
			if desc.ship_uid == old.uid:
				desc.ship_uid = -1
				desc.ship_link = "dangling"
		for inventory_row: ShipInventory in state.inventories:
			if inventory_row.ship_uid == old.uid:
				inventory_row.ship_uid = -1
		state.ships.erase(old)


static func acquire(state: GameState, data: GameData, type_id: int) -> int:
	var fleet: Fleet = state.player_fleet()
	if fleet == null:
		return -1
	return acquire_at(state, data, type_id, free_current(fleet))


## MOD07 B02/B03：指定逻辑槽；换购仅覆盖描述符/库存，旧实例不释放。
static func acquire_at(
	state: GameState, data: GameData, type_id: int, slot: int, replace: bool = false
) -> int:
	var fleet: Fleet = state.player_fleet()
	var definition: ShipTypeDef = data.ship_type(type_id)
	if fleet == null or definition == null:
		return -1
	var instance_slot: int = free_instance(state)
	if slot < 0 or slot >= ACTIVE_CAPACITY + RESERVE_CAPACITY or instance_slot < 0:
		return -1
	var previous: FleetShip = ShipSlotRules.at_slot(state, slot)
	if previous != null and previous.activity in [1, 2] and not replace:
		return -1
	# B01/B02：创建参数属于静态船型，不从动态首艘同型船反推；扩展走同一合同。
	var ship: Ship = Ship.new()
	ship.type_id = type_id
	ship.name_text_id = definition.template_name_text_id
	ship.material = definition.template_material
	ship.crew_capacity = definition.template_crew_capacity
	ship.wind_floor_disabled = definition.template_wind_floor_disabled
	ship.navigation_condition_8 = definition.template_navigation_condition_8
	ship.navigation_condition_32 = definition.template_navigation_condition_32
	ship.navigation_condition_64 = definition.template_navigation_condition_64
	ship.navigation_condition_128 = definition.template_navigation_condition_128
	# 所有获得路径共用：释放时保留记录，复用前才结束旧身份。
	retire_reused_instance(state, instance_slot)
	ship.uid = state.alloc_uid()
	ship.slot = instance_slot
	ship.cannon_capacity = definition.cannon_slots
	# B02用实例模板的船员容量，不能误用型号最大船员数。
	ship.cargo_capacity = IntOps.u16(
		definition.capacity - ship.crew_capacity - ship.cannon_capacity
	)
	var desc: FleetShip = FleetShip.new()
	if previous != null:
		desc = FleetShip.from_dict(previous.to_dict())
	desc.uid = state.alloc_uid()
	desc.slot = slot if slot < ACTIVE_CAPACITY else slot - ACTIVE_CAPACITY
	desc.ship_link = "ship"
	desc.ship_uid = ship.uid
	desc.raw_ship_index = instance_slot
	desc.activity = 1
	desc.durability = definition.base_durability
	desc.max_durability = definition.base_durability
	desc.rudder = definition.base_rudder
	desc.sails = definition.base_sails
	desc.crew = mini(desc.crew, ship.crew_capacity)
	desc.cannons = mini(desc.cannons, ship.cannon_capacity)
	if desc.cannons == 0:
		desc.cannon_type = 0
	var cargo: ShipInventory = ShipInventory.new()
	cargo.uid = state.alloc_uid()
	cargo.slot = slot
	cargo.ship_uid = ship.uid
	cargo.captain_id = -1
	cargo.delivery_port_id = -1
	# MOD07 B02/EN30C2A共用初始化：副职25%、航行50%；不是FL4调整菜单。
	cargo.secondary_crew_percent = 25
	cargo.sailing_crew_percent = 50
	cargo.cargo_goods_ids.assign([-1, -1, -1, -1, -1])
	cargo.cargo_amounts.assign([0, 0, 0, 0, 0])
	# 获得实例不虚构船员/船长，不执行交易付款、谈判或剧情赠船副作用。
	# B03：可复用非1/2描述符槽，旧实例仍保留；替换描述符/货舱，不叠加同槽记录。
	if previous != null:
		fleet.ships.erase(previous)
		state.reserve_ships.erase(previous)
	# 中文2FD9:AF82（EN30C2A）不初始化库存+1C；复用槽保留既有值：同槽仍有库存取其值，
	# 否则取该槽残留值（开局模板或上次释放时留下的值）。
	var reused: bool = false
	for old: ShipInventory in state.inventories.duplicate():
		if old.slot == slot:
			cargo.crew_health = old.crew_health
			reused = true
			state.inventories.erase(old)
	if not reused:
		cargo.crew_health = slot_health(state, slot)
	state.ships.append(ship)
	state.inventories.append(cargo)
	if slot < ACTIVE_CAPACITY:
		fleet.ships.append(desc)
	else:
		state.reserve_ships.append(desc)
	ShipSlotRules.sort_slots(state)
	return ship.uid


## 逻辑库存槽的残留 +1C；槽超出开局表（旧数据包缺表或扩展槽）时按 0 并诊断一次。
static func slot_health(state: GameState, slot: int) -> int:
	if slot >= 0 and slot < state.inventory_slot_health.size():
		return state.inventory_slot_health[slot]
	Diagnostics.warn(&"fleet.inventory_slot_health_missing", {"slot": slot})
	return 0


static func remember_slot_health(state: GameState, slot: int, health: int) -> void:
	if slot >= 0 and slot < state.inventory_slot_health.size():
		state.inventory_slot_health[slot] = health


static func release(state: GameState, ship_uid: int) -> bool:
	var ship: Ship = state.ship(ship_uid)
	var desc: FleetShip = descriptor(state, ship_uid)
	var cargo: ShipInventory = inventory(state, ship_uid)
	if ship == null or desc == null:
		return false
	if cargo != null:
		var captain: Person = state.person(cargo.captain_id)
		if captain != null and captain.id != state.player.hero_id:
			captain.post = Person.Post.UNASSIGNED
		# 原版释放后库存记录仍在内存，+1C 留给下次复用此槽的船（见 acquire_at）。
		remember_slot_health(state, cargo.slot, cargo.crew_health)
		state.inventories.erase(cargo)
	var fleet: Fleet = state.player_fleet()
	if fleet != null:
		fleet.ships.erase(desc)
	state.reserve_ships.erase(desc)
	# 现代模型只保存有效实例；删除后uid永不复用，旧句柄失效。
	state.ships.erase(ship)
	return true


static func set_cannon(state: GameState, ship_uid: int, cannon_type: int, count: int) -> bool:
	var ship: Ship = state.ship(ship_uid)
	var desc: FleetShip = descriptor(state, ship_uid)
	if ship == null or desc == null or cannon_type < 1 or cannon_type > 7 or count <= 0:
		return false
	# MOD07:C:DOS-EN:RULE:equipment：同型累加，换型替换；只写低3位类型字段。
	var total: int = count + (desc.cannons if desc.cannon_type == cannon_type else 0)
	if total > ship.cannon_capacity:
		return false
	desc.cannon_type = cannon_type
	desc.cannons = total
	return true


static func valid_name(value: String) -> bool:
	if value.is_empty() or value.length() > NAME_CELLS:
		return false
	for character: String in value:
		var code: int = character.unicode_at(0)
		if code < 32 or (code >= 127 and code <= 159):
			return false
	return true
