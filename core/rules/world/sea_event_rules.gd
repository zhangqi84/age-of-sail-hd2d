# MOD08:DOS-EN:WORLD:RULE:sea-event / SEA-EVENT:TYPE:0..9。
# 坐标0并非空槽哨兵；EOF只清坐标，类型保留，BYTE游标照常回绕。
class_name SeaEventRules
extends RefCounted


static func matching_slot(world: WorldState, pos: Vector2i) -> int:
	for slot: int in world.event_types.size():
		if world.event_x[slot] == pos.x and world.event_y[slot] == pos.y:
			return slot
	return -1


static func clear_position(world: WorldState, slot: int) -> void:
	world.event_x[slot] = 0
	world.event_y[slot] = 0


static func refill(world: WorldState, slot: int, queue: Array[Vector3i]) -> void:
	if world.event_cursor < queue.size():
		var next: Vector3i = queue[world.event_cursor]
		world.event_x[slot] = next.x
		world.event_y[slot] = next.y
		world.event_types[slot] = next.z
	else:
		clear_position(world, slot)
	world.event_cursor = IntOps.u8(world.event_cursor + 1)


## crew-percentage：16位乘积再有符号除100，不先用现代大整数算百分比。
static func crew_after(crew: int, percentage: int) -> int:
	var loss: int = IntOps.div_trunc(IntOps.s16(crew * percentage), 100)
	return IntOps.u16(crew - loss)


## TYPE2/5/8：倒序选最高逻辑槽，排除主角船长；不按实例uid排序。
static func last_nonhero(state: GameState) -> FleetShip:
	var ships: Array[FleetShip] = SupplyRules.active(state)
	ships.reverse()
	for desc: FleetShip in ships:
		var inventory: ShipInventory = ShipRules.inventory(state, desc.ship_uid)
		if (
			inventory != null
			and inventory.captain_id >= 0
			and inventory.captain_id != state.player.hero_id
		):
			return desc
	return null
