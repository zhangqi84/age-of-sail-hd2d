class_name SaveData
extends RefCounted
const SAVE_VERSION: int = 6
const RULES_VERSION: String = "2"
## 缩略图 PNG 上限（字节）；超过就不写，读回时也按没有处理。
const THUMBNAIL_MAX_BYTES: int = 196608
const PNG_SIGNATURE: PackedByteArray = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]
const CITY_SPEC: Dictionary = {
	"type": "object",
	"properties":
	{
		"port_id": {"type": "integer", "minimum": 0},
		"camera_x": {"type": "integer", "minimum": 0, "maximum": 255},
		"camera_y": {"type": "integer", "minimum": 0, "maximum": 255},
		"relative_x": {"type": "integer", "minimum": 0, "maximum": 255},
		"relative_y": {"type": "integer", "minimum": 0, "maximum": 255},
		"fraction_x": {"type": "integer", "minimum": 0, "maximum": 59},
		"fraction_y": {"type": "integer", "minimum": 0, "maximum": 59},
		"direction": {"type": "integer", "minimum": 0, "maximum": 3}
	},
	"required":
	[
		"port_id",
		"camera_x",
		"camera_y",
		"relative_x",
		"relative_y",
		"fraction_x",
		"fraction_y",
		"direction"
	],
	"additionalProperties": false
}
var save_version: int = SAVE_VERSION
var rules_version: String = RULES_VERSION
var data_version: String = ""
var kind: StringName = &"manual"
var resume_point: StringName = &"port"
var saved_at_unix: int = 0
var game_time_seconds: int = 0
var content_packs: Array[Dictionary] = []
var state: Dictionary = {}
## C1终局存档标记（可选新增字段，不升SAVE_VERSION）：{param:16, source:"terminal"}。
## 只有退休存档写入；空表示普通存档（含主线/0F结局存档，照原版可继续）。
## 旧档没有此键照常读取。读回时直接重放生涯画面后回标题。
var ending: Dictionary = {}
## DEC-CITY-SAVE（RC-133，用户 2026-10-30）：城内存档的站位，可选新增字段，不升 SAVE_VERSION。
## 只在 resume_point == &"city" 时写入：{port_id, camera_x, camera_y, relative_x, relative_y,
## fraction_x, fraction_y, direction}。旧档没有此键照常读取；路人不存，读回时按进港初态重摆。
var city: Dictionary = {}
## A2 城市帧 16（11-12）：存档列表的缩略图，PNG 字节；可选新增字段，不升 SAVE_VERSION。
## 文件里以 base64 存在可选键 thumbnail；旧档没有此键照常读取，为空表示没有缩略图。
var thumbnail: PackedByteArray = PackedByteArray()


static func capture(
	game_state: GameState,
	timestamp: int,
	save_kind: StringName = &"manual",
	resume: StringName = &"port",
	ending_mark: Dictionary = {},
	city_mark: Dictionary = {}
) -> SaveData:
	var result: SaveData = SaveData.new()
	result.state = game_state.to_dict()
	result.data_version = game_state.meta.data_version
	result.content_packs = game_state.meta.content_packs.duplicate(true)
	result.saved_at_unix = timestamp
	result.kind = save_kind
	result.resume_point = resume
	result.ending = ending_mark.duplicate(true)
	result.city = city_mark.duplicate(true)
	return result


func to_dict() -> Dictionary:
	var result: Dictionary = {
		"save_version": save_version,
		"rules_version": rules_version,
		"data_version": data_version,
		"kind": String(kind),
		"resume_point": String(resume_point),
		"saved_at_unix": saved_at_unix,
		"game_time_seconds": game_time_seconds,
		"content_packs": content_packs.duplicate(true),
		"state": state.duplicate(true)
	}
	if not ending.is_empty():
		result["ending"] = ending.duplicate(true)
	if not city.is_empty():
		result["city"] = city.duplicate(true)
	if valid_thumbnail(thumbnail):
		result["thumbnail"] = Marshalls.raw_to_base64(thumbnail)
	return result


## 缩略图是否可写：非空、不超上限、带 PNG 文件头。
static func valid_thumbnail(bytes: PackedByteArray) -> bool:
	if bytes.is_empty() or bytes.size() > THUMBNAIL_MAX_BYTES:
		return false
	return bytes.slice(0, PNG_SIGNATURE.size()) == PNG_SIGNATURE


static func from_dict(document: Dictionary) -> SaveData:
	var pack_spec: Dictionary = (
		ContentSpecs.INITIAL["properties"]["meta"]["properties"]["content_packs"]
	)
	var properties: Dictionary = {
		"save_version": {"const": SAVE_VERSION},
		"rules_version": {"type": "string", "minLength": 1},
		"data_version": {"type": "string", "minLength": 1},
		"kind": {"enum": ["manual", "auto", "ending", "suspend"]},
		"resume_point": {"enum": ["port", "sea", "city", "ending_choice"]},
		"saved_at_unix": {"type": "integer", "minimum": 0, "maximum": 9007199254740991},
		"game_time_seconds": {"type": "integer", "minimum": 0, "maximum": 9007199254740991},
		"content_packs": pack_spec,
		"state": {"type": "object"}
	}
	var required: Array = properties.keys()
	# 可选终局标记只出现在kind=ending的退休存档里；字段集合封闭。
	properties["ending"] = {
		"type": "object",
		"properties":
		{"param": {"type": "integer", "const": 0x10}, "source": {"enum": ["terminal"]}},
		"required": ["param", "source"],
		"additionalProperties": false
	}
	properties["city"] = CITY_SPEC
	# base64 长度为字节数的 4/3（向上取整到 4 的倍数）。
	properties["thumbnail"] = {
		"type": "string", "minLength": 1, "maxLength": (THUMBNAIL_MAX_BYTES + 2) / 3 * 4
	}
	var spec: Dictionary = {
		"type": "object",
		"properties": properties,
		"required": required,
		"additionalProperties": false
	}
	if not RecordValidation.check(document, spec, {}):
		return null
	var result: SaveData = SaveData.new()
	result.rules_version = document["rules_version"]
	result.data_version = document["data_version"]
	var kind_value: String = document["kind"]
	var resume_value: String = document["resume_point"]
	result.kind = StringName(kind_value)
	result.resume_point = StringName(resume_value)
	result.saved_at_unix = document["saved_at_unix"]
	result.game_time_seconds = document["game_time_seconds"]
	var packs: Array = document["content_packs"]
	var seen: Dictionary = {}
	for row: Dictionary in packs:
		if seen.has(row["id"]):
			return null
		seen[row["id"]] = true
		result.content_packs.append(row.duplicate(true))
	var state_document: Dictionary = document["state"]
	result.state = state_document.duplicate(true)
	if document.has("ending"):
		if result.kind != &"ending":
			return null
		var mark: Dictionary = document["ending"]
		var param: int = mark["param"]
		var source: String = mark["source"]
		result.ending = {"param": param, "source": source}
	# 城内站位与恢复点必须成对出现。
	if document.has("city") != (result.resume_point == &"city"):
		return null
	if document.has("city"):
		var mark: Dictionary = document["city"]
		result.city = mark.duplicate(true)
	# 缩略图只是显示用：解不开或不是 PNG 时当作没有，不拒读整份存档。
	if document.has("thumbnail"):
		var encoded: String = document["thumbnail"]
		# 先校验 base64 字符集与长度，非法串交给引擎解码会报 ERROR。
		var base64: RegEx = RegEx.create_from_string("^[A-Za-z0-9+/]*={0,2}$")
		var bytes: PackedByteArray = PackedByteArray()
		if encoded.length() % 4 == 0 and base64.search(encoded) != null:
			bytes = Marshalls.base64_to_raw(encoded)
		if valid_thumbnail(bytes):
			result.thumbnail = bytes
		else:
			Diagnostics.warn(&"persist.thumbnail_invalid")
	return result
