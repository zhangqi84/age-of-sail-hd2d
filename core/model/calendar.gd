# K02：由 tools/schema/generate_models.py 生成；字段来源见 data-fields.md。
# 原记录族：MOD03:DOS-CH:FIELD:prefix
class_name Calendar
extends RefCounted

## prefix:06；写入者 K05
var year_offset: int = 0
## prefix:07；写入者 K05
var month: int = 0
## prefix:08；写入者 K05
var day: int = 0
## prefix:09；写入者 K05
var tick: int = 0


func to_dict() -> Dictionary:
	var result: Dictionary = {}
	result["year_offset"] = year_offset
	result["month"] = month
	result["day"] = day
	result["tick"] = tick
	return result


static func from_dict(data: Dictionary) -> Calendar:
	var spec: Dictionary = ContentSpecs.DEFINITIONS["Calendar"]
	if not RecordValidation.check(data, spec, ContentSpecs.DEFINITIONS):
		return null
	var result: Calendar = Calendar.new()
	result.year_offset = data["year_offset"]
	result.month = data["month"]
	result.day = data["day"]
	result.tick = data["tick"]
	return result
