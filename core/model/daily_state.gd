# K02：由 tools/schema/generate_models.py 生成；字段来源见 data-fields.md。
# 原记录族：MOD03:DOS-CH:FIELD:prefix
class_name DailyState
extends RefCounted

## prefix:0C；写入者 K08
var action_condition_1: bool = false
## prefix:0C；写入者 K08
var action_condition_2: bool = false
## prefix:0C；写入者 K08
var action_condition_64: bool = false
## prefix:0C；写入者 K10
var action_condition_128: bool = false


func to_dict() -> Dictionary:
	var result: Dictionary = {}
	result["action_condition_1"] = action_condition_1
	result["action_condition_2"] = action_condition_2
	result["action_condition_64"] = action_condition_64
	result["action_condition_128"] = action_condition_128
	return result


static func from_dict(data: Dictionary) -> DailyState:
	var spec: Dictionary = ContentSpecs.DEFINITIONS["DailyState"]
	if not RecordValidation.check(data, spec, ContentSpecs.DEFINITIONS):
		return null
	var result: DailyState = DailyState.new()
	result.action_condition_1 = data["action_condition_1"]
	result.action_condition_2 = data["action_condition_2"]
	result.action_condition_64 = data["action_condition_64"]
	result.action_condition_128 = data["action_condition_128"]
	return result
