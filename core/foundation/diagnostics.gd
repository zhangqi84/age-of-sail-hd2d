# K01 F-3：诊断以稳定代码和结构化参数保存，不拼接玩家文案。
class_name Diagnostics
extends RefCounted

static var _history: Array[Dictionary] = []
## 表现层会在后台线程搭场景（hd2d_city_view.gd 的城市几何）并记诊断，记录要加锁。
static var _lock: Mutex = Mutex.new()


static func warn(code: StringName, data: Dictionary = {}) -> void:
	_record(&"warning", code, data)


static func error(code: StringName, data: Dictionary = {}) -> void:
	_record(&"error", code, data)


static func history() -> Array[Dictionary]:
	_lock.lock()
	var result: Array[Dictionary] = _history.duplicate(true)
	_lock.unlock()
	return result


static func clear() -> void:
	_lock.lock()
	_history.clear()
	_lock.unlock()


static func _record(level: StringName, code: StringName, data: Dictionary) -> void:
	var entry: Dictionary = {"level": level, "code": code, "data": data.duplicate(true)}
	_lock.lock()
	_history.append(entry)
	_lock.unlock()
