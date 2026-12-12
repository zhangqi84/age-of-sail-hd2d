# K09：ShipInventory货物数量唯一写入边界；K08交易只委托装卸。
# 本批不实现补给购买、航行日耗或其他舰队业务。
class_name FleetCargoService
extends RefCounted

var _state: GameState
var _events: EventBus


func _init(state: GameState, events: EventBus) -> void:
	_state = state
	_events = events


## COMMAND:00 / EN 2A051–2A0B7：调用方已完成交易边界检查；保留u16数量。
func load(inventory: ShipInventory, slot: int, goods_id: int, amount: int) -> void:
	if not _state.inventories.has(inventory) or amount <= 0:
		return
	inventory.cargo_goods_ids[slot] = goods_id
	inventory.cargo_amounts[slot] = IntOps.u16(inventory.cargo_amounts[slot] + amount)
	_events.emit(&"economy.cargo_changed", {"ship_uid": inventory.ship_uid})


## MOD09 callee-reconciliation E2：同货优先，WORD可用量；不写调用者数量槽。
func script_load(goods_id: int, amount: int) -> void:
	var remaining: int = IntOps.u16(amount)
	for inventory: ShipInventory in _active_inventories():
		if remaining == 0:
			break
		var empty: int = -1
		var slot: int = -1
		for index: int in inventory.cargo_goods_ids.size():
			if inventory.cargo_goods_ids[index] == goods_id:
				slot = index
				break
			if inventory.cargo_goods_ids[index] == -1 and empty < 0:
				empty = index
				inventory.cargo_amounts[index] = 0
		if slot < 0:
			slot = empty
		if slot < 0:
			continue
		var ship: Ship = _state.ship(inventory.ship_uid)
		if ship == null:
			continue
		var used: int = TradeRules.used_space(inventory)
		# 异常域缺少DOS容量生产者核验，不能把超载回绕成巨大空舱。
		if used > ship.cargo_capacity:
			Diagnostics.warn(&"story.cargo_overload_unverified")
			continue
		var take: int = mini(remaining, IntOps.u16(ship.cargo_capacity - used))
		self.load(inventory, slot, goods_id, take)
		remaining -= take


## MOD09 E3：请求零也查询；卸后各匹配槽余量按WORD累计。
func script_unload(goods_id: int, amount: int) -> int:
	var remaining: int = IntOps.u16(amount)
	var total: int = 0
	for inventory: ShipInventory in _active_inventories():
		for index: int in inventory.cargo_goods_ids.size():
			if inventory.cargo_goods_ids[index] != goods_id:
				continue
			var take: int = mini(remaining, inventory.cargo_amounts[index])
			unload(inventory, index, take)
			remaining -= take
			total = IntOps.u16(total + inventory.cargo_amounts[index])
	return total


func _active_inventories() -> Array[ShipInventory]:
	var result: Array[ShipInventory] = []
	var fleet: Fleet = _state.player_fleet()
	if fleet == null:
		return result
	var ordered: Array[FleetShip] = fleet.ships.duplicate()
	ordered.sort_custom(ShipSlotRules._slot_less)
	for desc: FleetShip in ordered:
		if desc.activity != 1:
			continue
		var inventory: ShipInventory = ShipRules.inventory(_state, desc.ship_uid)
		if inventory != null:
			result.append(inventory)
	return result


## COMMAND:01 / EN 2AA2D–2AA44：数量清空时将ID恢复空槽。
func unload(inventory: ShipInventory, slot: int, amount: int) -> void:
	if not _state.inventories.has(inventory):
		return
	inventory.cargo_amounts[slot] = IntOps.u16(inventory.cargo_amounts[slot] - amount)
	if inventory.cargo_amounts[slot] == 0:
		inventory.cargo_goods_ids[slot] = -1
	_events.emit(&"economy.cargo_changed", {"ship_uid": inventory.ship_uid})
