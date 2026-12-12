# #60 comment6200728727，中文版MAIN 0xAFB1，SHA5854c3fc…499bc。
# 食水分别unsigned/10；炮重乘法低16再signed/10，最终存signed低16。
class_name ShipLoadRules
extends RefCounted


static func calculate(inventory: ShipInventory, desc: FleetShip, gun_weight: int) -> int:
	var value: int = IntOps.div_trunc(inventory.food, 10)
	value += inventory.materials + inventory.ammunition + IntOps.div_trunc(inventory.water, 10)
	for index: int in inventory.cargo_goods_ids.size():
		if inventory.cargo_goods_ids[index] != -1:
			value += inventory.cargo_amounts[index]
	value += desc.crew + IntOps.div_trunc(IntOps.s16(gun_weight * desc.cannons), 10)
	return IntOps.s16(value)
