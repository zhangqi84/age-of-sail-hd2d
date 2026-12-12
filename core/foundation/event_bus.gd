# K01 F-3：同步通知表现层，历史开关不影响订阅者。
# 历史只给测试与排查回看用，默认开；生产会话（GameMain 装配）建时关掉：
# 每发一个事件留一个 GameEvent，开着会随游戏时间无上限增长（RC-414，约每小时 1 万个）。
class_name EventBus
extends RefCounted

signal emitted(event: GameEvent)

var _history_enabled: bool = true
var _history: Array[GameEvent] = []


func _init(keep_history: bool = true) -> void:
	_history_enabled = keep_history


func emit(event_type: StringName, payload: Dictionary = {}) -> void:
	var event: GameEvent = GameEvent.new()
	event.type = event_type
	event.data = payload.duplicate(true)
	if _history_enabled:
		_history.append(event)
	emitted.emit(event)


func history() -> Array[GameEvent]:
	return _history.duplicate()


func set_history_enabled(enabled: bool) -> void:
	_history_enabled = enabled


func clear_history() -> void:
	_history.clear()
