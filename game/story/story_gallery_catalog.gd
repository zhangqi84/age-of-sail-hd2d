# K15 表现层 · 回想画廊事件清单（#220，DEC-STORY-MODERN）。
# 事件来自 content/story/presentation/ 下的 A 级描述文件（有文件、格式有效才列出），
# 主角分组、顺序与标题键取自分级清单元数据 content/story/tiers.json。不写死事件数量（R9）：
# 增删描述文件，清单随之增删；元数据里有、但没有描述文件的事件不列出。
class_name StoryGalleryCatalog
extends RefCounted

const FORMAT: int = 1
const METADATA: String = "res://content/story/tiers.json"
## 描述文件名：<脚本小写>_<偏移小写十六进制>.json（StoryPresentation.file_name_of）。
const FILE_PATTERN: String = "^snr[0-9]_[0-9a-f]{8}\\.json$"
## 元数据里没有的描述文件归入此组，标题显示事件键。
const OTHER_HERO: String = "other"

var directory: String = StoryPresentation.DIRECTORY
var metadata_path: String = METADATA


## 主角分组：[{hero, name（文本键，可空）, events: [{event, title（文本键，可空）}]}]，
## 组按元数据中的主角顺序，组内按元数据中的事件顺序；元数据未登记的排在后面、按事件键升序。
func groups() -> Array[Dictionary]:
	var metadata: Dictionary = _metadata()
	var heroes: Array = metadata.get("heroes", [])
	var rows: Array = metadata.get("events", [])
	var listed: Dictionary = {}
	for key: String in _description_keys():
		listed[key] = true
	var by_hero: Dictionary = {}
	var order: Array[String] = []
	var scripts: Dictionary = {}
	var names: Dictionary = {}
	for raw: Variant in heroes:
		if not raw is Dictionary:
			continue
		var hero: Dictionary = raw
		var hero_id: String = _hero_key(hero)
		if hero_id.is_empty() or by_hero.has(hero_id):
			continue
		by_hero[hero_id] = []
		order.append(hero_id)
		names[hero_id] = StoryBeat._string(hero, "name")
		var script: String = StoryBeat._string(hero, "script")
		if not script.is_empty():
			scripts[script] = hero_id
	var placed: Dictionary = {}
	for raw: Variant in rows:
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		var key: String = StoryBeat._string(row, "event")
		var hero_id: String = _hero_key(row)
		if not listed.has(key) or placed.has(key) or not by_hero.has(hero_id):
			continue
		placed[key] = true
		var bucket: Array = by_hero[hero_id]
		bucket.append({"event": key, "title": StoryBeat._string(row, "title")})
	var leftovers: Array[String] = []
	for key: String in listed:
		if not placed.has(key):
			leftovers.append(key)
	leftovers.sort()
	for key: String in leftovers:
		# 未登记元数据：按脚本号归到对应主角，否则归“其他”；标题退回事件键。
		var hero_id: String = scripts.get(key.get_slice(":", 0), OTHER_HERO)
		if not by_hero.has(hero_id):
			by_hero[hero_id] = []
			order.append(hero_id)
			names[hero_id] = ""
		var bucket: Array = by_hero[hero_id]
		bucket.append({"event": key, "title": ""})
	var result: Array[Dictionary] = []
	for hero_id: String in order:
		var events: Array = by_hero[hero_id]
		if not events.is_empty():
			result.append({"hero": hero_id, "name": names[hero_id], "events": events})
	return result


## 全部可列出的事件键（各组按顺序展开）。
func event_keys() -> PackedStringArray:
	var keys: PackedStringArray = []
	for group: Dictionary in groups():
		var events: Array = group["events"]
		for raw: Variant in events:
			var row: Dictionary = raw
			var key: String = row["event"]
			keys.append(key)
	return keys


## 按事件键读取描述，供重看；无文件或格式错误返回 null。
func description(event_key: String) -> StoryPresentation:
	return StoryPresentation.load_for(event_key, directory)


func _description_keys() -> PackedStringArray:
	var keys: PackedStringArray = []
	PackFiles.mount_catalog(StoryPresentation.PACK_ROOT)
	# 散放文件与包里的文件合起来列（打包后目录里没有散放文件）。
	var files: PackedStringArray = PackFiles.files_at(directory)
	if files.is_empty():
		return keys
	var pattern: RegEx = RegEx.create_from_string(FILE_PATTERN)
	files.sort()
	for file_name: String in files:
		if pattern.search(file_name) == null:
			continue
		var stem: String = file_name.get_basename()
		var key: String = (
			stem.get_slice("_", 0).to_upper() + ":" + stem.get_slice("_", 1).to_upper()
		)
		# 只列出能播放的描述：格式错误的文件在游戏中也退回 B 级，不进画廊。
		if StoryPresentation.load_for(key, directory) != null:
			keys.append(key)
	return keys


func _metadata() -> Dictionary:
	PackFiles.mount_catalog(StoryPresentation.PACK_ROOT)
	if not PackFiles.exists(metadata_path):
		Diagnostics.warn(&"story.gallery_metadata_missing", {"path": metadata_path})
		return {}
	var parsed: Variant = JSON.parse_string(PackFiles.read_text(metadata_path))
	if not parsed is Dictionary:
		Diagnostics.warn(&"story.gallery_metadata_invalid", {"path": metadata_path})
		return {}
	var document: Dictionary = parsed
	if document.get("format") != FORMAT and document.get("format") != float(FORMAT):
		Diagnostics.warn(&"story.gallery_metadata_invalid", {"path": metadata_path})
		return {}
	var heroes: Variant = document.get("heroes", [])
	var events: Variant = document.get("events", [])
	return {
		"heroes": heroes if heroes is Array else [],
		"events": events if events is Array else [],
	}


# #292：历史元数据仍可读取；画廊解锁以事件键持久化，主角别名无需改存档。
static func _hero_key(row: Dictionary) -> String:
	var key: String = StoryBeat._string(row, "hero")
	return "pieter" if key == "pietro" else key
