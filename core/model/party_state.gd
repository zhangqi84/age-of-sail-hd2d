# K02：由 tools/schema/generate_models.py 生成；字段来源见 data-fields.md。
# 原记录族：MOD03:DOS-CH:FIELD:player-party-inventory
class_name PartyState
extends RefCounted

## player-party-inventory:00；写入者 K05
var days_at_sea: int = 0
## player-party-inventory:01；写入者 K09
var water_percent: int = 0
## player-party-inventory:02；写入者 K09
var food_percent: int = 0
## player-party-inventory:03；写入者 K09
var person_ids: Array[int] = []
## player-party-inventory:21；写入者 K09
var wages_tens: Array[int] = []
## player-party-inventory:3F；写入者 K08
var item_ids: Array[int] = []


func to_dict() -> Dictionary:
	var result: Dictionary = {}
	result["days_at_sea"] = days_at_sea
	result["water_percent"] = water_percent
	result["food_percent"] = food_percent
	result["person_ids"] = person_ids.duplicate()
	result["wages_tens"] = wages_tens.duplicate()
	result["item_ids"] = item_ids.duplicate()
	return result


static func from_dict(data: Dictionary) -> PartyState:
	var spec: Dictionary = ContentSpecs.DEFINITIONS["PartyState"]
	if not RecordValidation.check(data, spec, ContentSpecs.DEFINITIONS):
		return null
	var result: PartyState = PartyState.new()
	result.days_at_sea = data["days_at_sea"]
	result.water_percent = data["water_percent"]
	result.food_percent = data["food_percent"]
	var person_ids_values: Array = data["person_ids"]
	result.person_ids.assign(person_ids_values)
	var wages_tens_values: Array = data["wages_tens"]
	result.wages_tens.assign(wages_tens_values)
	var item_ids_values: Array = data["item_ids"]
	result.item_ids.assign(item_ids_values)
	return result
