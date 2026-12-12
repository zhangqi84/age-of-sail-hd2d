# K02：由 tools/schema/generate_models.py 生成；字段来源见 data-fields.md。
# 原记录族：MOD03:DOS-CH:FIELD:notables
class_name Notable
extends RefCounted

## 现代身份/派生；写入者 K10
var id: int = 0
## notables:00；写入者 K10
var name_text_id: String = ""
## notables:11；写入者 K10
var category: int = 0
## notables:12；写入者 K10
var portrait_id: int = 0
## notables:15；写入者 K10
var port_id: int = 0
## notables:14；写入者 K10
var contract_condition_0: bool = false
## notables:14；写入者 K10
var contract_condition_1: bool = false
## notables:14；写入者 K10
var contract_condition_2: bool = false
## notables:14；写入者 K10
var contract_condition_3: bool = false
## notables:14；写入者 K10
var contract_condition_4: bool = false
## notables:14；写入者 K10
var contract_condition_5: bool = false
## notables:14；写入者 K10
var contract_condition_6: bool = false
## notables:14；写入者 K10
var contract_condition_7: bool = false


func to_dict() -> Dictionary:
	var result: Dictionary = {}
	result["id"] = id
	result["name_text_id"] = name_text_id
	result["category"] = category
	result["portrait_id"] = portrait_id
	result["port_id"] = port_id
	result["contract_condition_0"] = contract_condition_0
	result["contract_condition_1"] = contract_condition_1
	result["contract_condition_2"] = contract_condition_2
	result["contract_condition_3"] = contract_condition_3
	result["contract_condition_4"] = contract_condition_4
	result["contract_condition_5"] = contract_condition_5
	result["contract_condition_6"] = contract_condition_6
	result["contract_condition_7"] = contract_condition_7
	return result


static func from_dict(data: Dictionary) -> Notable:
	var spec: Dictionary = ContentSpecs.DEFINITIONS["Notable"]
	if not RecordValidation.check(data, spec, ContentSpecs.DEFINITIONS):
		return null
	var result: Notable = Notable.new()
	result.id = data["id"]
	result.name_text_id = data["name_text_id"]
	result.category = data["category"]
	result.portrait_id = data["portrait_id"]
	result.port_id = data["port_id"]
	result.contract_condition_0 = data["contract_condition_0"]
	result.contract_condition_1 = data["contract_condition_1"]
	result.contract_condition_2 = data["contract_condition_2"]
	result.contract_condition_3 = data["contract_condition_3"]
	result.contract_condition_4 = data["contract_condition_4"]
	result.contract_condition_5 = data["contract_condition_5"]
	result.contract_condition_6 = data["contract_condition_6"]
	result.contract_condition_7 = data["contract_condition_7"]
	return result
