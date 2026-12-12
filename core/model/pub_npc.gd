# K02：由 tools/schema/generate_models.py 生成；字段来源见 data-fields.md。
# 原记录族：MOD03:DOS-CH:FIELD:port-NPCs
class_name PubNpc
extends RefCounted

## 现代身份/派生；写入者 K08
var id: int = 0
## port-NPCs:00；写入者 K08
var name_text_id: String = ""
## port-NPCs:0D；写入者 K05
var age: int = 0
## port-NPCs:0E；写入者 K08
var port_id: int = 0
## port-NPCs:0F；写入者 K08
var favor: int = 0
## port-NPCs:10；写入者 K08
var investigation_target: int = 0
## port-NPCs:10；写入者 K08
var investigation_class: int = 0
## port-NPCs:11；写入者 K08
var investigation_days: int = 0
## port-NPCs:12；写入者 K08
var role: int = 0
## port-NPCs:12；写入者 K08
var eligible: bool = false
## port-NPCs:12；写入者 K08
var level: int = 0
## port-NPCs:12；写入者 K08
var excluded: bool = false
## port-NPCs:12；写入者 K08；TODO(needs-research)：未知条件位原样保留，不赋业务含义
var unresolved_condition_02: bool = false
## port-NPCs:12；写入者 K08；TODO(needs-research)：未知条件位原样保留，不赋业务含义
var unresolved_condition_04: bool = false
## port-NPCs:12；写入者 K08；TODO(needs-research)：未知条件位原样保留，不赋业务含义
var unresolved_condition_80: bool = false


func to_dict() -> Dictionary:
	var result: Dictionary = {}
	result["id"] = id
	result["name_text_id"] = name_text_id
	result["age"] = age
	result["port_id"] = port_id
	result["favor"] = favor
	result["investigation_target"] = investigation_target
	result["investigation_class"] = investigation_class
	result["investigation_days"] = investigation_days
	result["role"] = role
	result["eligible"] = eligible
	result["level"] = level
	result["excluded"] = excluded
	result["unresolved_condition_02"] = unresolved_condition_02
	result["unresolved_condition_04"] = unresolved_condition_04
	result["unresolved_condition_80"] = unresolved_condition_80
	return result


static func from_dict(data: Dictionary) -> PubNpc:
	var spec: Dictionary = ContentSpecs.DEFINITIONS["PubNpc"]
	if not RecordValidation.check(data, spec, ContentSpecs.DEFINITIONS):
		return null
	var result: PubNpc = PubNpc.new()
	result.id = data["id"]
	result.name_text_id = data["name_text_id"]
	result.age = data["age"]
	result.port_id = data["port_id"]
	result.favor = data["favor"]
	result.investigation_target = data["investigation_target"]
	result.investigation_class = data["investigation_class"]
	result.investigation_days = data["investigation_days"]
	result.role = data["role"]
	result.eligible = data["eligible"]
	result.level = data["level"]
	result.excluded = data["excluded"]
	result.unresolved_condition_02 = data["unresolved_condition_02"]
	result.unresolved_condition_04 = data["unresolved_condition_04"]
	result.unresolved_condition_80 = data["unresolved_condition_80"]
	return result
