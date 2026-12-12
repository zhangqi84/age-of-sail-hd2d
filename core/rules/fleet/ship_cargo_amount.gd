# 内部配货条目：补给种类与商品ID分离，扩展商品不会撞原0x80..83标签。
class_name ShipCargoAmount
extends RefCounted

var kind: StringName
var goods_id: int
var amount: int


func _init(item_kind: StringName, identifier: int, count: int) -> void:
	kind = item_kind
	goods_id = identifier
	amount = count


func matches(other: ShipCargoAmount) -> bool:
	return kind == other.kind and goods_id == other.goods_id
