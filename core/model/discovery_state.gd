# K02：由 tools/schema/generate_models.py 生成；字段来源见 data-fields.md。
# 原记录族：MOD03:DOS-CH:FIELD:discoveries
class_name DiscoveryState
extends RefCounted

## 现代身份/派生；写入者 K10
var id: int = 0
## discoveries:04；写入者 K10
var content: int = 0
## discoveries:06；写入者 K10
var reported: bool = false
## discoveries:06；写入者 K10
var discovered: bool = false
## discoveries:06；写入者 K10
var rumor: bool = false
## discoveries:06；写入者 K10
var excluded: bool = false
## discoveries:06；写入者 K10；TODO(needs-research)：未知条件位原样保留，不赋业务含义
var unresolved_condition_08: bool = false


func to_dict() -> Dictionary:
	var result: Dictionary = {}
	result["id"] = id
	result["content"] = content
	result["reported"] = reported
	result["discovered"] = discovered
	result["rumor"] = rumor
	result["excluded"] = excluded
	result["unresolved_condition_08"] = unresolved_condition_08
	return result


static func from_dict(data: Dictionary) -> DiscoveryState:
	var spec: Dictionary = ContentSpecs.DEFINITIONS["DiscoveryState"]
	if not RecordValidation.check(data, spec, ContentSpecs.DEFINITIONS):
		return null
	var result: DiscoveryState = DiscoveryState.new()
	result.id = data["id"]
	result.content = data["content"]
	result.reported = data["reported"]
	result.discovered = data["discovered"]
	result.rumor = data["rumor"]
	result.excluded = data["excluded"]
	result.unresolved_condition_08 = data["unresolved_condition_08"]
	return result
