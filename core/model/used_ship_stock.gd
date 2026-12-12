# K02：由 tools/schema/generate_models.py 生成；字段来源见 data-fields.md。
# 原记录族：MOD03:DOS-CH:FIELD:region-aux
class_name UsedShipStock
extends RefCounted

## 现代身份/派生；写入者 K09
var id: int = 0
## region-aux:00；写入者 K09
var ship_type_ids: Array[int] = []
## region-aux:05；写入者 K09
var port_id: int = 0


func to_dict() -> Dictionary:
	var result: Dictionary = {}
	result["id"] = id
	result["ship_type_ids"] = ship_type_ids.duplicate()
	result["port_id"] = port_id
	return result


static func from_dict(data: Dictionary) -> UsedShipStock:
	var spec: Dictionary = ContentSpecs.DEFINITIONS["UsedShipStock"]
	if not RecordValidation.check(data, spec, ContentSpecs.DEFINITIONS):
		return null
	var result: UsedShipStock = UsedShipStock.new()
	result.id = data["id"]
	var ship_type_ids_values: Array = data["ship_type_ids"]
	result.ship_type_ids.assign(ship_type_ids_values)
	result.port_id = data["port_id"]
	return result
