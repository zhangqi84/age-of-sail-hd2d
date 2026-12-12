# MOD07 B06、冻结ship-cargo-transfer/cargo-quantity/cargo-new-item/cargo-writeback。
# 只保留有效编号，不合并重复项；有效零量商品保留。水粮以十单位进出，个位留在船上。
class_name ShipCargoPool
extends RefCounted

const SUPPLIES: Array[StringName] = [&"water", &"food", &"materials", &"ammunition"]
var items: Array[ShipCargoAmount] = []


static func read_inventory(inventory: ShipInventory, include_zero_supplies: bool) -> ShipCargoPool:
	var result: ShipCargoPool = ShipCargoPool.new()
	if inventory == null:
		return result
	for index: int in SUPPLIES.size():
		var quantity: int = inventory.get(SUPPLIES[index])
		if index < 2:
			quantity = IntOps.div_trunc(quantity, 10)
		if quantity != 0 or include_zero_supplies:
			result.items.append(ShipCargoAmount.new(SUPPLIES[index], -1, quantity))
	for index: int in inventory.cargo_goods_ids.size():
		if inventory.cargo_goods_ids[index] != -1:
			result.items.append(
				ShipCargoAmount.new(
					&"goods", inventory.cargo_goods_ids[index], inventory.cargo_amounts[index]
				)
			)
	return result


func find(item: ShipCargoAmount) -> ShipCargoAmount:
	for existing: ShipCargoAmount in items:
		if existing.matches(item):
			return existing
	return null


func total() -> int:
	var value: int = 0
	for item: ShipCargoAmount in items:
		value += item.amount
	return value


func limit(ship: ShipCargoPool, item: ShipCargoAmount, capacity: int) -> int:
	var pending: ShipCargoAmount = find(item)
	var aboard: ShipCargoAmount = ship.find(item)
	if pending == null and items.size() >= 9:
		return -1
	if aboard == null and item.kind == &"goods" and ship.items.size() >= 9:
		return -1
	var old: int = aboard.amount if aboard != null else 0
	var available: int = pending.amount if pending != null else 0
	return maxi(0, mini(old + available, capacity - ship.total() + old))


func assign(ship: ShipCargoPool, item: ShipCargoAmount, quantity: int, capacity: int) -> bool:
	var upper: int = limit(ship, item, capacity)
	if quantity < 0 or quantity > upper:
		return false
	var pending: ShipCargoAmount = find(item)
	var aboard: ShipCargoAmount = ship.find(item)
	if pending == null:
		pending = ShipCargoAmount.new(item.kind, item.goods_id, 0)
		items.append(pending)
	if aboard == null:
		aboard = ShipCargoAmount.new(item.kind, item.goods_id, 0)
		ship.items.append(aboard)
	pending.amount += aboard.amount - quantity
	aboard.amount = quantity
	if pending.amount == 0:
		items.erase(pending)
	if aboard.amount == 0 and aboard.kind == &"goods":
		ship.items.erase(aboard)
	return true


func write_inventory(inventory: ShipInventory) -> void:
	inventory.cargo_goods_ids.fill(-1)
	inventory.cargo_amounts.fill(0)
	var cargo_index: int = 0
	for item: ShipCargoAmount in items:
		if item.kind == &"goods":
			inventory.cargo_goods_ids[cargo_index] = item.goods_id
			inventory.cargo_amounts[cargo_index] = IntOps.u16(item.amount)
			cargo_index += 1
		else:
			# 现代化改动（RC-222，用户定）：水粮按份调整，个位留在船上，原版 24A51 在此截掉。
			var unit: int = 10 if item.kind in [&"water", &"food"] else 1
			var held: int = inventory.get(item.kind)
			inventory.set(item.kind, IntOps.u16(item.amount * unit + held % unit))
