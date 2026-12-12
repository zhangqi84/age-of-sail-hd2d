# K02：由 tools/schema/generate_models.py 生成；字段来源见 data-fields.md。
# 原记录族：MOD03:DOS-CH:FIELD:prefix
class_name StoryState
extends RefCounted

# K11：有名引用与扩展变量的持久覆盖；旧数值槽格式保持兼容。
var runtime_slots: Array[Dictionary] = []
## prefix:30；写入者 K11
var personal_phase: int = 0
## prefix:BA；写入者 K11
var public_phase: int = 0
## prefix:32；写入者 K11
var personal_flags: Array[bool] = []
## prefix:BC；写入者 K11
var public_flags: Array[bool] = []
## prefix:3A；写入者 K11
var personal_values: Array[int] = []
## prefix:C4；写入者 K11
var public_values: Array[int] = []


func to_dict() -> Dictionary:
	var result: Dictionary = {}
	result["personal_phase"] = personal_phase
	result["public_phase"] = public_phase
	result["personal_flags"] = personal_flags.duplicate()
	result["public_flags"] = public_flags.duplicate()
	result["personal_values"] = personal_values.duplicate()
	result["public_values"] = public_values.duplicate()
	if not runtime_slots.is_empty():
		result["runtime_slots"] = runtime_slots.duplicate(true)
	return result


static func from_dict(data: Dictionary) -> StoryState:
	var spec: Dictionary = ContentSpecs.DEFINITIONS["StoryState"]
	if not RecordValidation.check(data, spec, ContentSpecs.DEFINITIONS):
		return null
	var result: StoryState = StoryState.new()
	result.personal_phase = data["personal_phase"]
	result.public_phase = data["public_phase"]
	var personal_flags_values: Array = data["personal_flags"]
	result.personal_flags.assign(personal_flags_values)
	var public_flags_values: Array = data["public_flags"]
	result.public_flags.assign(public_flags_values)
	var personal_values_values: Array = data["personal_values"]
	result.personal_values.assign(personal_values_values)
	var public_values_values: Array = data["public_values"]
	result.public_values.assign(public_values_values)
	var slots: Array = data.get("runtime_slots", [])
	var seen: Dictionary = {}
	for slot: Dictionary in slots:
		var identity: String = JSON.stringify([slot["bank"], slot["name"]])
		if seen.has(identity):
			Diagnostics.error(&"story.duplicate_slot")
			return null
		seen[identity] = true
	var normalized: Array = _slot_json(slots)
	result.runtime_slots.assign(normalized)
	return result


# Schema校验后的引用JSON只含整数；恢复静态数值类型，避免字典身份受float影响。
static func _slot_json(value: Variant) -> Variant:
	if value is float:
		var number: float = value
		return int(number)
	if value is Array:
		var result: Array = []
		for child: Variant in value:
			result.append(_slot_json(child))
		return result
	if value is Dictionary:
		var result: Dictionary = {}
		var record: Dictionary = value
		for key: String in record:
			result[key] = _slot_json(record[key])
		return result
	return value
