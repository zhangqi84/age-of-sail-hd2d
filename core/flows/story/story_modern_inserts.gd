# 现代插句表（DEC-MODERNIZE，RC-054 起）：在原版剧情某个等键（C7）之后插一句现代提示。
# 表由表现层从 content/story/modern_inserts.json 读入后交给这里；核心只按表执行，不读 res://。
# 插句只开窗、站头像、出字、等键，不取随机、不改领域状态；事件里原有的窗口在插句后切回。
class_name StoryModernInserts
extends RefCounted

const FORMAT_VERSION: int = 1
const REQUIRED: Array[String] = ["event", "after", "after_text", "text"]

## 当前生效的插句行；默认空（无插句），测试可替换后自行还原。
static var rows: Array[Dictionary] = []


## 读表文件；格式不符的行跳过并申报，整份不合格返回空表。
static func load_from(path: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not PackFiles.exists(path):
		return result
	var raw: Variant = JSON.parse_string(PackFiles.read_text(path))
	if not raw is Dictionary:
		Diagnostics.warn(&"story.modern_inserts_invalid", {"path": path})
		return result
	var document: Dictionary = raw
	if _number(document.get("format_version"), 0) != FORMAT_VERSION:
		Diagnostics.warn(&"story.modern_inserts_version", {"path": path})
		return result
	var inserts: Variant = document.get("inserts", [])
	if not inserts is Array:
		Diagnostics.warn(&"story.modern_inserts_invalid", {"path": path})
		return result
	for candidate: Variant in inserts:
		var row: Dictionary = parse_row(candidate)
		if row.is_empty():
			Diagnostics.warn(&"story.modern_insert_row_invalid", {"path": path})
			continue
		result.append(row)
	return result


## 一行：event、after（等键 C7 的指令节点 ID）、after_text（等键前那句的文本 ID，回想重看按它定位）、
## text（story: 前缀文案键）必填；window 0..3、face 可选，缺省 -1（旁白窗）。
static func parse_row(candidate: Variant) -> Dictionary:
	if not candidate is Dictionary:
		return {}
	var raw: Dictionary = candidate
	var fields: Dictionary = {}
	for key: String in REQUIRED:
		var value: Variant = raw.get(key)
		if not value is String:
			return {}
		var text: String = value
		if text.is_empty():
			return {}
		fields[key] = text
	var text_key: String = fields["text"]
	if not text_key.begins_with(TextService.STORY_PREFIX):
		return {}
	var window: int = _number(raw.get("window"), 0)
	if window < 0 or window >= StoryWindowStack.SLOT_COUNT:
		return {}
	return {
		"event": fields["event"],
		"after": fields["after"],
		"after_text": fields["after_text"],
		"text": StringName(text_key),
		"window": window,
		"face": _number(raw.get("face"), -1),
	}


## JSON 数字读成 float；缺项或不是数字时用缺省值。
static func _number(value: Variant, fallback: int) -> int:
	if value is int or value is float:
		var number: float = value
		return int(number)
	return fallback


## 事件 entry_id 里执行完节点 node_id 之后要插的行，按表顺序。
static func after(entry_id: String, node_id: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for row: Dictionary in rows:
		if row["event"] == entry_id and row["after"] == node_id:
			result.append(row)
	return result
