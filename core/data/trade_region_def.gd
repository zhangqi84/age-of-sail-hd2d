# C-8：静态定义只读副本；字段来自数据契约。
class_name TradeRegionDef
extends RefCounted

var id: int:
	get:
		return _values["id"]

var sell_prices: Array[Dictionary]:
	get:
		var result: Array[Dictionary] = []
		var values: Array = _values["sell_prices"]
		result.assign(values.duplicate(true))
		return result

var buy_prices: Array[int]:
	get:
		var values: Array = _values["buy_prices"]
		var result: Array[int] = []
		result.assign(values)
		return result

var goods_ids: Array[int]:
	get:
		var values: Array = _values["goods_ids"]
		var result: Array[int] = []
		result.assign(values)
		return result

var commerce_thresholds_tens: Array[int]:
	get:
		var values: Array = _values["commerce_thresholds_tens"]
		var result: Array[int] = []
		result.assign(values)
		return result

var _values: Dictionary = {}


func _init(values: Dictionary = {}) -> void:
	_values = values.duplicate(true)


## ID 集合查找，不把稀疏商品 ID 当数组下标。
func sell_price(goods_id: int) -> int:
	for row: Dictionary in sell_prices:
		if row["goods_id"] == goods_id:
			return row["price"]
	Diagnostics.error(&"data.region_price_missing", {"goods_id": goods_id})
	return -1
