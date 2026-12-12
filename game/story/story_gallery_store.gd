# K15 表现层 · 回想画廊解锁记录（#220，DEC-STORY-MODERN）。
# A 级演出按描述播放完一次（跳过也算）后记下事件键。解锁是设备本地偏好：经 SaveBackend
# 写在偏好目录（user://settings/story_gallery.json，P4），不写入存档、不进 GameState、不碰随机。
# 同时记下该次播放中描述各文本拍的格式化参数（如主角名），重看时不运行剧情 VM 也能还原台词。
class_name StoryGalleryStore
extends RefCounted

const FORMAT: int = 1
## 与 AppSettings 同一偏好目录，文件名独立，互不覆盖。
const NAME: String = "story_gallery"
## 参数嵌套深度上限（TextRef 参数里再套 TextRef）。
const MAX_DEPTH: int = 4

var _backend: SaveBackend
## 事件键 → {"args": {文本 ID: 编码后的参数数组}, "backdrop": 底图美术键（RC-301，可缺）}。
var _unlocked: Dictionary = {}
var _loaded: bool = false


func _init(backend: SaveBackend) -> void:
	_backend = backend


## 已解锁的事件键，升序。
func unlocked() -> PackedStringArray:
	_ensure_loaded()
	var keys: PackedStringArray = PackedStringArray(_unlocked.keys())
	keys.sort()
	return keys


func is_unlocked(event_key: String) -> bool:
	_ensure_loaded()
	return _unlocked.has(event_key)


## 记下解锁；args 为 文本 ID → 参数数组（TextRef.args）。内容不变时不写盘。
## RC-301：backdrop 为这次实玩垫的底图美术键，重看照它铺底图；为空时保留以前记下的。
func unlock(event_key: String, args: Dictionary = {}, backdrop: StringName = &"") -> Error:
	_ensure_loaded()
	if event_key.is_empty():
		return ERR_INVALID_PARAMETER
	var existing: Dictionary = _unlocked.get(event_key, {"args": {}})
	var record: Dictionary = existing.duplicate(true)
	var stored: Dictionary = record["args"]
	for text_id: Variant in args:
		var values: Variant = args[text_id]
		if values is Array:
			var list: Array = values
			stored[str(text_id)] = encode_args(list)
	record["args"] = stored
	if not backdrop.is_empty():
		record["backdrop"] = String(backdrop)
	if _unlocked.get(event_key) == record:
		return OK
	_unlocked[event_key] = record
	var error: Error = _backend.write_atomic(NAME, JSON.stringify(_document()).to_utf8_buffer())
	if error != OK:
		Diagnostics.warn(&"story.gallery_write_failed", {"event": event_key, "error": error})
	return error


## 重看时取某个文本节点的参数；没有记录（该分支未经过）时返回空数组。
func args_for(event_key: String, text_id: String) -> Array:
	_ensure_loaded()
	var record: Dictionary = _unlocked.get(event_key, {})
	var stored: Dictionary = record.get("args", {})
	var values: Variant = stored.get(text_id, [])
	if values is Array:
		var list: Array = values
		return decode_args(list)
	return []


## RC-301：解锁时记下的底图美术键；没有记录（街上、海上剧情或旧版本解锁）时为空。
func backdrop_for(event_key: String) -> StringName:
	_ensure_loaded()
	var record: Dictionary = _unlocked.get(event_key, {})
	return StringName(str(record.get("backdrop", "")))


func _document() -> Dictionary:
	var events: Dictionary = {}
	for key: String in unlocked():
		events[key] = _unlocked[key]
	return {"format": FORMAT, "unlocked": events}


func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_unlocked = _read(NAME)
	if _unlocked.is_empty():
		_unlocked = _read(NAME + ".bak")


func _read(name: String) -> Dictionary:
	var bytes: PackedByteArray = _backend.read(name)
	if bytes.is_empty():
		return {}
	var parsed: Variant = JSON.parse_string(bytes.get_string_from_utf8())
	if not parsed is Dictionary:
		Diagnostics.warn(&"story.gallery_corrupt", {"file": name})
		return {}
	var document: Dictionary = parsed
	var events: Variant = document.get("unlocked", {})
	if not events is Dictionary:
		Diagnostics.warn(&"story.gallery_corrupt", {"file": name})
		return {}
	var result: Dictionary = {}
	var rows: Dictionary = events
	for key: Variant in rows:
		var row: Variant = rows[key]
		if not key is String or not row is Dictionary:
			continue
		var record: Dictionary = row
		var stored: Variant = record.get("args", {})
		var kept: Dictionary = {"args": stored if stored is Dictionary else {}}
		var backdrop: Variant = record.get("backdrop", "")
		if backdrop is String and not str(backdrop).is_empty():
			kept["backdrop"] = backdrop
		result[key] = kept
	return result


## 参数 → 可写入 JSON 的值：字符串、整数、布尔原样；TextRef 记为 {"ref","args","line"}。
static func encode_args(values: Array, depth: int = 0) -> Array:
	var result: Array = []
	for value: Variant in values:
		if value is TextRef and depth < MAX_DEPTH:
			var ref: TextRef = value
			result.append(
				{"ref": String(ref.id), "args": encode_args(ref.args, depth + 1), "line": ref.line}
			)
		elif value is String or value is StringName:
			result.append(str(value))
		elif value is int or value is bool:
			result.append(value)
		elif value is float:
			var number: float = value
			result.append(int(number))
		else:
			result.append(str(value))
	return result


## encode_args 的逆变换；JSON 读回的数字为 float，按整数还原（参数只用整数，P3）。
static func decode_args(values: Array, depth: int = 0) -> Array:
	var result: Array = []
	for value: Variant in values:
		if value is Dictionary and depth < MAX_DEPTH:
			var row: Dictionary = value
			var nested: Variant = row.get("args", [])
			var inner: Array = nested if nested is Array else []
			var ref: TextRef = TextRef.of(
				StringName(str(row.get("ref", ""))), decode_args(inner, depth + 1)
			)
			var line: Variant = row.get("line", -1)
			if line is float or line is int:
				var number: float = line
				ref.line = int(number)
			result.append(ref)
		elif value is float:
			var number: float = value
			result.append(int(number))
		else:
			result.append(value)
	return result
