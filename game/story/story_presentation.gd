# K15 表现层 · A 级演出描述（#204，DEC-STORY-MODERN）。
# 文件：content/story/presentation/<脚本小写>_<偏移>.json，例如事件键 SNR1:00000032 →
# snr1_00000032.json（路径只用小写 ASCII，事件键的冒号不进文件名）。schema 见
# tools/schema/story-presentation.schema.json，格式说明见 docs/story/presentation-format.md。
class_name StoryPresentation
extends RefCounted

## 最新格式；第 1 版（插图与镜头）照常有效，第 2 版加 HD-2D 舞台与人物走位（docs/story/presentation-format.md §3.2）。
const FORMAT: int = 2
const FORMATS: Array[int] = [1, 2]
const DIRECTORY: String = "res://content/story/presentation"
## 剧情元数据的包清单目录：演出描述、说话人表、tiers.json、tier_c.json、modern_inserts.json
## 打包后由这里的 packs.json 挂载，条目 ID 保留原相对路径（docs/architecture/nkp-format.md）。
const PACK_ROOT: String = "res://content/story"
## A 级底幕：沿用当前舞台再压暗（默认，RC-049），或全黑底幕（若昂开场等）。
const BACKDROP_STAGE: StringName = &"stage"
const BACKDROP_BLACK: StringName = &"black"

## 事件键，形如 SNR1:00000032。
var event_key: String = ""
var tier: StringName = &"A"
var skippable: bool = true
var backdrop: StringName = BACKDROP_STAGE
var format: int = FORMAT
var beats: Array[StoryBeat] = []


## 原版事件入口 ID（dos-zh:SNR1.DAT:event:00000032）→ 事件键；不是原版事件返回空串。
static func event_key_of(entry_id: String) -> String:
	var pattern: RegEx = RegEx.create_from_string(":(SNR[0-9])\\.DAT:event:([0-9A-F]{8})$")
	var found: RegExMatch = pattern.search(entry_id)
	if found == null:
		return ""
	return found.get_string(1) + ":" + found.get_string(2)


## 事件键 → 描述文件名。
static func file_name_of(key: String) -> String:
	return key.to_lower().replace(":", "_") + ".json"


## 按事件键读取描述；没有文件返回 null（导演组件据此退回 B 级），格式错误也返回 null 并诊断。
static func load_for(key: String, directory: String = DIRECTORY) -> StoryPresentation:
	if key.is_empty():
		return null
	var path: String = directory.path_join(file_name_of(key))
	PackFiles.mount_catalog(PACK_ROOT)
	if not PackFiles.exists(path):
		return null
	var parsed: Variant = JSON.parse_string(PackFiles.read_text(path))
	var errors: Array[String] = []
	var result: StoryPresentation = parse(parsed, errors)
	if result != null and result.event_key != key:
		errors.append("event 与文件名不符")
		result = null
	if result == null:
		Diagnostics.warn(&"story.presentation_invalid", {"event": key, "errors": errors})
	return result


static func parse(raw: Variant, errors: Array[String]) -> StoryPresentation:
	if not raw is Dictionary:
		errors.append("根不是对象")
		return null
	var row: Dictionary = raw
	var format_value: Variant = row.get("format")
	var number: float = format_value if format_value is int or format_value is float else 0.0
	var version: int = int(number)
	if version not in FORMATS or float(version) != number:
		errors.append("format 不是 %s" % str(FORMATS))
		return null
	var key: String = StoryBeat._string(row, "event")
	if event_key_of(":%s.DAT:event:%s" % _split(key)).is_empty():
		errors.append("event 无效")
		return null
	if row.get("tier", "A") != "A":
		errors.append("只有 A 级事件需要描述")
		return null
	var raw_backdrop: Variant = row.get("backdrop", "stage")
	if not raw_backdrop is String or not raw_backdrop in ["stage", "black"]:
		errors.append("backdrop 不是 stage 或 black")
		return null
	var backdrop_name: String = raw_backdrop
	var raw_beats: Variant = row.get("beats", [])
	if not raw_beats is Array:
		errors.append("beats 不是数组")
		return null
	var items: Array = raw_beats
	if items.is_empty():
		errors.append("beats 为空")
		return null
	var result: StoryPresentation = StoryPresentation.new()
	result.event_key = key
	result.skippable = row.get("skippable", true) == true
	result.backdrop = StringName(backdrop_name)
	result.format = version
	var position: int = 0
	for item: Variant in items:
		var beat: StoryBeat = StoryBeat.parse(item, position, errors)
		if beat == null:
			return null
		if version < 2 and beat.uses_format_2():
			errors.append("beats[%d] 用了第 2 版字段，format 须为 2" % position)
			return null
		result.beats.append(beat)
		position += 1
	return result


## 某个提示点（开始、文本节点、结束）上的全部拍，按文件顺序。
func beats_at(cue: StringName, text_id: String = "") -> Array[StoryBeat]:
	var found: Array[StoryBeat] = []
	for beat: StoryBeat in beats:
		if beat.cue == cue and (cue != StoryBeat.CUE_TEXT or beat.text_id == text_id):
			found.append(beat)
	return found


static func _split(key: String) -> Array:
	var parts: PackedStringArray = key.split(":")
	if parts.size() != 2:
		return ["", ""]
	return [parts[0], parts[1]]
