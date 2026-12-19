# K02：现代存档身份与版本，不对应原版内存布局。
class_name SaveMeta
extends RefCounted

var next_uid: int = 1
var hero: int = 0
var data_version: String = ""
var rules_version: String = "2"
var content_packs: Array[Dictionary] = []
var persist_content_packs: bool = false


func to_dict() -> Dictionary:
	var result: Dictionary = {
		"next_uid": next_uid,
		"hero": hero,
		"data_version": data_version,
		"rules_version": rules_version
	}
	if persist_content_packs or not content_packs.is_empty():
		result["content_packs"] = content_packs.duplicate(true)
	return result


static func from_dict(data: Dictionary) -> SaveMeta:
	var properties: Dictionary = ContentSpecs.INITIAL["properties"]
	var spec: Dictionary = properties["meta"]
	if not RecordValidation.check(data, spec, ContentSpecs.DEFINITIONS):
		return null
	var result: SaveMeta = SaveMeta.new()
	result.next_uid = data["next_uid"]
	result.hero = data["hero"]
	result.data_version = data["data_version"]
	result.rules_version = data["rules_version"]
	var pack_rows: Array = data.get("content_packs", [])
	result.content_packs.assign(pack_rows)
	result.persist_content_packs = data.has("content_packs")
	return result
