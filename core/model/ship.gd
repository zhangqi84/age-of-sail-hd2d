# K02：由 tools/schema/generate_models.py 生成；字段来源见 data-fields.md。
# 原记录族：MOD03:DOS-CH:FIELD:ship-instances
class_name Ship
extends RefCounted

## 现代身份/派生；写入者 K09
var slot: int = 0
## 现代身份/派生；写入者 K09
var uid: int = 0
## ship-instances:00；写入者 K09
var name_text_id: String = ""
## 现代身份/派生；写入者 K09
var custom_name: String = ""
## ship-instances:0F；写入者 K09
var type_id: int = 0
## ship-instances:10；写入者 K09
var material: int = 0
## ship-instances:10；写入者 K09
var wind_floor_disabled: bool = false
## ship-instances:11；写入者 K09
var cannon_capacity: int = 0
## ship-instances:12；写入者 K09
var crew_capacity: int = 0
## ship-instances:14；写入者 K09
var cargo_capacity: int = 0
## ship-instances:10；写入者 K09
var navigation_condition_8: bool = false
## ship-instances:10；写入者 K09
var navigation_condition_32: bool = false
## ship-instances:10；写入者 K09
var navigation_condition_64: bool = false
## ship-instances:10；写入者 K09
var navigation_condition_128: bool = false


func to_dict() -> Dictionary:
	var result: Dictionary = {}
	result["slot"] = slot
	result["uid"] = uid
	result["name_text_id"] = name_text_id
	result["custom_name"] = custom_name
	result["type_id"] = type_id
	result["material"] = material
	result["wind_floor_disabled"] = wind_floor_disabled
	result["cannon_capacity"] = cannon_capacity
	result["crew_capacity"] = crew_capacity
	result["cargo_capacity"] = cargo_capacity
	result["navigation_condition_8"] = navigation_condition_8
	result["navigation_condition_32"] = navigation_condition_32
	result["navigation_condition_64"] = navigation_condition_64
	result["navigation_condition_128"] = navigation_condition_128
	return result


static func from_dict(data: Dictionary) -> Ship:
	var spec: Dictionary = ContentSpecs.DEFINITIONS["Ship"]
	if not RecordValidation.check(data, spec, ContentSpecs.DEFINITIONS):
		return null
	var result: Ship = Ship.new()
	result.slot = data["slot"]
	result.uid = data["uid"]
	result.name_text_id = data["name_text_id"]
	result.custom_name = data["custom_name"]
	result.type_id = data["type_id"]
	result.material = data["material"]
	result.wind_floor_disabled = data["wind_floor_disabled"]
	result.cannon_capacity = data["cannon_capacity"]
	result.crew_capacity = data["crew_capacity"]
	result.cargo_capacity = data["cargo_capacity"]
	result.navigation_condition_8 = data["navigation_condition_8"]
	result.navigation_condition_32 = data["navigation_condition_32"]
	result.navigation_condition_64 = data["navigation_condition_64"]
	result.navigation_condition_128 = data["navigation_condition_128"]
	return result
