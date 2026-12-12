# MOD06:SHIPYARD:DOS-EN:stock；native-evidence stock-cache 21159/2118A/211B3。
# 输出游标SI连续；localCount=0时共享项紧凑写0/1，不误读摘要成3/4。
class_name ShipyardStockRules
extends RefCounted


static func visit(state: GameState, data: GameData, port_id: int, rng: GameRng) -> UsedShipStock:
	var port: PortState = state.port(port_id)
	if port == null:
		return null
	var stocks: Array[UsedShipStock] = state.used_ship_stock
	for row: UsedShipStock in stocks:
		if row.port_id == port_id:
			stocks.erase(row)
			stocks.push_front(row)
			_reindex(stocks)
			return row
	var local: Array[int] = data.shipyard_models("used", port.ship_stock_selector)
	var shared: Array[int] = data.shipyard_models("shared", 0)
	if local.is_empty() or shared.is_empty():
		return null
	var count: int = 0
	for identifier: int in local:
		if (
			identifier != 255
			and data.ship_type(identifier).industry_requirement_factor * 10 <= port.industry
		):
			count += 1
	var result: UsedShipStock = UsedShipStock.new()
	result.port_id = port_id
	var values: Array[int] = []
	if count > 0:
		for index: int in 3:
			values.append(local[rng.roll(count, &"shipyard.local_stock")])
	var shared_count: int = IntOps.div_trunc(mini(port.commerce, 680), 40) + 1
	for index: int in 2:
		values.append(shared[rng.roll(shared_count, &"shipyard.shared_stock")])
	while values.size() < 5:
		values.append(-1)
	# 模型引用FF映射-1；原行prefix缺陷可能抽到FF，不把它当船型255。
	for index: int in values.size():
		if values[index] == 255:
			values[index] = -1
	result.ship_type_ids = values
	stocks.push_front(result)
	while stocks.size() > 3:
		stocks.pop_back()
	_reindex(stocks)
	return result


static func _reindex(stocks: Array[UsedShipStock]) -> void:
	for index: int in stocks.size():
		stocks[index].id = index
