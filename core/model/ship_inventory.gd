# K02：由 tools/schema/generate_models.py 生成；字段来源见 data-fields.md。
# 原记录族：MOD03:DOS-CH:FIELD:ship-inventory
class_name ShipInventory
extends RefCounted

## 现代身份/派生；写入者 K09
var slot: int = 0
## 现代身份/派生；写入者 K09
var uid: int = 0
## 现代身份/派生；写入者 K09
var ship_uid: int = 0
## ship-inventory:00；写入者 K09
var water: int = 0
## ship-inventory:02；写入者 K09
var food: int = 0
## ship-inventory:04；写入者 K09
var materials: int = 0
## ship-inventory:06；写入者 K09
var ammunition: int = 0
## ship-inventory:0A；写入者 K09
var load_cache: int = 0
## ship-inventory:08；写入者 K09
var secondary_crew_percent: int = 0
## ship-inventory:09；写入者 K09
var sailing_crew_percent: int = 0
## ship-inventory:0C；写入者 K09
var cargo_amounts: Array[int] = []
## ship-inventory:16；写入者 K09
var cargo_goods_ids: Array[int] = []
## ship-inventory:1B；写入者 K09
var captain_id: int = 0
## ship-inventory:1B；写入者 K09
var delivery_port_id: int = 0
## ship-inventory:1C；写入者 K09
var crew_health: int = 0
## ship-inventory:1D；写入者 K09
var figurehead: int = 0


func to_dict() -> Dictionary:
	var result: Dictionary = {}
	result["slot"] = slot
	result["uid"] = uid
	result["ship_uid"] = ship_uid
	result["water"] = water
	result["food"] = food
	result["materials"] = materials
	result["ammunition"] = ammunition
	result["load_cache"] = load_cache
	result["secondary_crew_percent"] = secondary_crew_percent
	result["sailing_crew_percent"] = sailing_crew_percent
	result["cargo_amounts"] = cargo_amounts.duplicate()
	result["cargo_goods_ids"] = cargo_goods_ids.duplicate()
	result["captain_id"] = captain_id
	result["delivery_port_id"] = delivery_port_id
	result["crew_health"] = crew_health
	result["figurehead"] = figurehead
	return result


static func from_dict(data: Dictionary) -> ShipInventory:
	var spec: Dictionary = ContentSpecs.DEFINITIONS["ShipInventory"]
	if not RecordValidation.check(data, spec, ContentSpecs.DEFINITIONS):
		return null
	var result: ShipInventory = ShipInventory.new()
	result.slot = data["slot"]
	result.uid = data["uid"]
	result.ship_uid = data["ship_uid"]
	result.water = data["water"]
	result.food = data["food"]
	result.materials = data["materials"]
	result.ammunition = data["ammunition"]
	result.load_cache = data["load_cache"]
	result.secondary_crew_percent = data["secondary_crew_percent"]
	result.sailing_crew_percent = data["sailing_crew_percent"]
	var cargo_amounts_values: Array = data["cargo_amounts"]
	result.cargo_amounts.assign(cargo_amounts_values)
	var cargo_goods_ids_values: Array = data["cargo_goods_ids"]
	result.cargo_goods_ids.assign(cargo_goods_ids_values)
	result.captain_id = data["captain_id"]
	result.delivery_port_id = data["delivery_port_id"]
	result.crew_health = data["crew_health"]
	result.figurehead = data["figurehead"]
	return result
