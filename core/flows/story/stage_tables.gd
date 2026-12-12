# C4 剧情演出统一解析：说话人表（构建产物 data/events/stage.json，tools/story/stage_tables.py 生成）。
# 只读查表，不做认人；认人顺序在 StageResolver。
class_name StageTables
extends RefCounted

const FORMAT_VERSION: int = 1

## 事件键（“SNR1:00000032”）→ 行数组 {face, window?, hero | name}。
var events: Dictionary = {}
## 剧本（“SNR1”）→ 行数组 {face, hero | name}，不分窗口。
var defaults: Dictionary = {}
## 文本键（或“键#变体号”）→ {speaker}、{face} 或 {name}（头像照画、名牌改挂，null 不挂）。
var overrides: Dictionary = {}


## 文档格式不对返回 null；调用方按目录残缺处理。
static func from_dict(document: Dictionary) -> StageTables:
	if document.get("format_version") != FORMAT_VERSION:
		return null
	for key: String in ["events", "defaults", "overrides"]:
		if not document.get(key) is Dictionary:
			return null
	var tables: StageTables = StageTables.new()
	tables.events = document["events"]
	tables.defaults = document["defaults"]
	tables.overrides = document["overrides"]
	return tables


## 只装说话人表（数据目录 events/stage.json），不装剧本；读不到返回空表。
## 设施对白在没有剧情目录的会话里（走查用例注入数据）也要按逐句换人表认人。
static func load_from(directory: String) -> StageTables:
	var path: String = directory.path_join("events/stage.json")
	if directory.is_empty() or not PackFiles.exists(path):
		return StageTables.new()
	var parsed: Variant = JSON.parse_string(PackFiles.read_text(path))
	if not parsed is Dictionary:
		return StageTables.new()
	var document: Dictionary = parsed
	var tables: StageTables = from_dict(document)
	return tables if tables != null else StageTables.new()


func is_empty() -> bool:
	return events.is_empty() and defaults.is_empty() and overrides.is_empty()


## 先查事件表（同头像同窗口优先，其次同头像不写窗口），再查剧本默认表；都没有返回 {}。
## 返回的行带 "table": &"event" 或 &"default"。
func lookup(event_key: String, face: int, window: int) -> Dictionary:
	if event_key.is_empty() or face < 0:
		return {}
	var found: Dictionary = _match(events.get(event_key, []), face, window)
	if not found.is_empty():
		found["table"] = &"event"
		return found
	found = _match(defaults.get(event_key.get_slice(":", 0), []), face, -1)
	if not found.is_empty():
		found["table"] = &"default"
	return found


## 逐句换人：先按完整文本键，再按“键#变体号”（变体号为第一个整数参数）。
func override(text_key: String, variant: int = -1) -> Dictionary:
	if overrides.has(text_key):
		return overrides[text_key]
	if variant >= 0:
		return overrides.get("%s#%d" % [text_key, variant], {})
	return {}


static func _match(rows: Variant, face: int, window: int) -> Dictionary:
	if not rows is Array:
		return {}
	var list: Array = rows
	var fallback: Dictionary = {}
	for raw: Variant in list:
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		if _number(row.get("face")) != face:
			continue
		if row.has("window"):
			if _number(row["window"]) == window:
				return row.duplicate()
		elif fallback.is_empty():
			fallback = row.duplicate()
	return fallback


## JSON 数字读进来是 float；不是数字返回 -1。
static func _number(value: Variant) -> int:
	if value is int:
		var whole: int = value
		return whole
	if value is float:
		var real: float = value
		return roundi(real)
	return -1
