# K11 ST-2：MOD09:A 共享bank；数值覆盖捕获引用，原bank容量64不是实体数。
class_name StoryVars
extends RefCounted
const SLOT_COUNT: int = 64
var _state: StoryState
var _scope: String


func _init(state: StoryState, scope: String) -> void:
	_state = state
	_scope = scope


## 原数值bank保持旧档兼容；runtime_slots只是同一槽的有名引用/扩展值覆盖。
func write(name: String, value: Variant) -> void:
	for index: int in range(_state.runtime_slots.size() - 1, -1, -1):
		var row: Dictionary = _state.runtime_slots[index]
		if row["bank"] == _scope and row["name"] == name:
			_state.runtime_slots.remove_at(index)
	var slot: int = _original_slot(name)
	if value is Dictionary:
		var reference: Dictionary = value
		_state.runtime_slots.append(
			{
				"bank": _scope,
				"name": name,
				"kind": "reference",
				"value": 0,
				"reference": reference.duplicate(true)
			}
		)
		if slot >= 0:
			_values()[slot] = 0
	elif value is int or value is float:
		var number: int = value
		if slot >= 0:
			_values()[slot] = IntOps.u16(number)
		else:
			_state.runtime_slots.append(
				{
					"bank": _scope,
					"name": name,
					"kind": "number",
					"value": IntOps.u16(number),
					"reference": {}
				}
			)
	else:
		Diagnostics.error(&"story.slot_type", {"name": name})


func read(name: String) -> Variant:
	for row: Dictionary in _state.runtime_slots:
		if row["bank"] == _scope and row["name"] == name:
			if row["kind"] == "reference":
				var reference: Dictionary = row["reference"]
				return reference.duplicate(true)
			var number: int = row["value"]
			return number
	var slot: int = _original_slot(name)
	return _values()[slot] if slot >= 0 else 0


func enter() -> void:
	write("v63", 0)


## MOD09:R04：F1仅清四字节，不清全部bank/后四字节旗标。
func clear_chapter_flags() -> void:
	if _scope.contains(":"):
		for index: int in 32:
			set_flag("flag_%d" % index, false)
		return
	var flags: Array[bool] = _flags()
	for index: int in mini(32, flags.size()):
		flags[index] = false


func flag(name: String) -> bool:
	var index: int = _flag_index(name)
	if index >= 0:
		return _flags()[index]
	return read("flag:" + name) == 1


func set_flag(name: String, value: bool) -> void:
	var index: int = _flag_index(name)
	if index >= 0:
		_flags()[index] = value
	else:
		write("flag:" + name, 1 if value else 0)


func _flag_index(name: String) -> int:
	if _scope not in ["public", "personal"] or not name.begins_with("flag_"):
		return -1
	var suffix: String = name.trim_prefix("flag_")
	if not suffix.is_valid_int():
		return -1
	var index: int = suffix.to_int()
	return index if index >= 0 and index < _flags().size() else -1


func _original_slot(name: String) -> int:
	if _scope not in ["public", "personal"] or not name.begins_with("v"):
		return -1
	var suffix: String = name.substr(1)
	if not suffix.is_valid_int():
		return -1
	var index: int = suffix.to_int()
	return index if index >= 0 and index < SLOT_COUNT else -1


func _values() -> Array[int]:
	var values: Array[int] = _state.public_values if _scope == "public" else _state.personal_values
	if values.size() < SLOT_COUNT:
		values.resize(SLOT_COUNT)
	return values


func _flags() -> Array[bool]:
	return _state.public_flags if _scope == "public" else _state.personal_flags
