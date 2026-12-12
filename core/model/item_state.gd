# K02：由 tools/schema/generate_models.py 生成；字段来源见 data-fields.md。
# 原记录族：MOD03:DOS-CH:FIELD:items
class_name ItemState
extends RefCounted

## 现代身份/派生；写入者 K08
var id: int = 0
## items:12；写入者 K08
var rating_or_discovery: int = 0
## items:13；写入者 K09
var equipped: bool = false
## items:13；写入者 K08；TODO(needs-research)：未知条件位原样保留，不赋业务含义
var unresolved_condition_20: bool = false
## items:13；写入者 K08；TODO(needs-research)：未知条件位原样保留，不赋业务含义
var unresolved_condition_40: bool = false
## items:13；写入者 K08；TODO(needs-research)：未知条件位原样保留，不赋业务含义
var unresolved_condition_80: bool = false


func to_dict() -> Dictionary:
	var result: Dictionary = {}
	result["id"] = id
	result["rating_or_discovery"] = rating_or_discovery
	result["equipped"] = equipped
	result["unresolved_condition_20"] = unresolved_condition_20
	result["unresolved_condition_40"] = unresolved_condition_40
	result["unresolved_condition_80"] = unresolved_condition_80
	return result


static func from_dict(data: Dictionary) -> ItemState:
	var spec: Dictionary = ContentSpecs.DEFINITIONS["ItemState"]
	if not RecordValidation.check(data, spec, ContentSpecs.DEFINITIONS):
		return null
	var result: ItemState = ItemState.new()
	result.id = data["id"]
	result.rating_or_discovery = data["rating_or_discovery"]
	result.equipped = data["equipped"]
	result.unresolved_condition_20 = data["unresolved_condition_20"]
	result.unresolved_condition_40 = data["unresolved_condition_40"]
	result.unresolved_condition_80 = data["unresolved_condition_80"]
	return result
