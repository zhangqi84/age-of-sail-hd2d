# K02：由 tools/schema/generate_models.py 生成；字段来源见 data-fields.md。
# 原记录族：MOD03:DOS-CH:FIELD:port-locations
class_name PortLocation
extends RefCounted

## 现代身份/派生；写入者 K10
var id: int = 0
## 0x04 名称域可写投影；SNR1:2AC8 / five-string-writer-proof；写入者 K10
var custom_name: String = ""
## port-locations:04；写入者 K10
var name_text_id: String = ""
## port-locations:15；写入者 K10
var nation_id: int = 0
## port-locations:15；写入者 K10
var selected: bool = false
## port-locations:15；写入者 K10
var known: bool = false
## port-locations:15；写入者 K10
var lookout_excluded: bool = false
## port-locations:15；写入者 K10
var visited: bool = false
## port-locations:15；写入者 K10
var colonial_label: bool = false


func to_dict() -> Dictionary:
	var result: Dictionary = {}
	result["id"] = id
	if not custom_name.is_empty():
		result["custom_name"] = custom_name
	result["name_text_id"] = name_text_id
	result["nation_id"] = nation_id
	result["selected"] = selected
	result["known"] = known
	result["lookout_excluded"] = lookout_excluded
	result["visited"] = visited
	result["colonial_label"] = colonial_label
	return result


static func from_dict(data: Dictionary) -> PortLocation:
	var spec: Dictionary = ContentSpecs.DEFINITIONS["PortLocation"]
	if not RecordValidation.check(data, spec, ContentSpecs.DEFINITIONS):
		return null
	var result: PortLocation = PortLocation.new()
	result.id = data["id"]
	result.custom_name = data.get("custom_name", "")
	result.name_text_id = data["name_text_id"]
	result.nation_id = data["nation_id"]
	result.selected = data["selected"]
	result.known = data["known"]
	result.lookout_excluded = data["lookout_excluded"]
	result.visited = data["visited"]
	result.colonial_label = data["colonial_label"]
	return result
