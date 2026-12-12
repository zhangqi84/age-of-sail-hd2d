# MOD09 DOS binding-validity-ledger type18：共用临时名称缓冲，不写入存档。
class_name StoryTextContext
extends RefCounted
var colony_names: Dictionary[int, String] = {}
## #312 契约24：离线原卡说明映射；扩展内容可登记自己的文本ID，不写原偏移。
var colony_descriptions: Dictionary[int, String] = {}
var colony_name_text_id: String = ""


func load_colony(identifier: int) -> bool:
	colony_name_text_id = colony_names.get(identifier, "")
	if colony_name_text_id.is_empty():
		Diagnostics.warn(&"story.colony_text_missing", {"id": identifier})
		return false
	return true
