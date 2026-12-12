# 中文MAIN E870..E8EA、265DC..2662E、1BEBC..1BED1。
class_name MusicRequestState
extends RefCounted

var current: int = 255
var dirty: bool = false
var enabled: bool = false
var driver_available: bool = true
var active: bool = false
var restart: bool = true


func can_toggle() -> bool:
	return current != 255 and driver_available


func request(identifier: int, restart_off: bool = false) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not driver_available:
		return result
	# E87E禁用分支先于E885范围检查，保留全部BYTE。
	if not enabled:
		current = identifier & 255
		dirty = true
	elif identifier >= 0 and identifier <= 23:
		if not (active and current == identifier and not dirty):
			if active:
				result.append({"kind": "fade", "count": 20})
			active = identifier < 22
			restart = true
			result.append(
				{
					"kind": "play" if active else "noop",
					"request": identifier,
					"restart": not restart_off
				}
			)
			current = identifier
			dirty = false
	# 37070：中央提前返回后仍执行原包装repeat-off。
	if restart_off:
		restart = false
		result.append({"kind": "restart_off"})
	return result


func set_enabled(value: bool) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not can_toggle() or enabled == value:
		return result
	enabled = value
	if value:
		return request(current)
	active = false
	result.append({"kind": "fade", "count": 5})
	return result


func on_loaded(value: bool) -> Array[Dictionary]:
	enabled = value
	var result: Array[Dictionary] = []
	if not value and driver_available:
		active = false
		result.append({"kind": "fade", "count": 20})
	return result


func mark_finished() -> void:
	active = false
