# 通知卡片（11-03 用户定，界面由线 4 做）：名声与爵位变化的事件，界面不必解析对话文字。
# 只发事件，不改规则、不碰随机。事件清单见 docs/architecture/notice-events.md。
class_name FameEvents
extends RefCounted

const KINDS: Array[StringName] = [&"trade", &"piracy", &"adventure"]


static func snapshot(fame: HeroFame) -> Dictionary:
	var result: Dictionary = {}
	if fame == null:
		return result
	for kind: StringName in KINDS:
		var value: int = fame.get(kind)
		result[kind] = value
	result[&"rank"] = fame.rank
	return result


## world.fame_changed {kind, delta, value, source}；爵位走 fame.rank_changed {old, new, source}。
static func emit(
	events: EventBus, kind: StringName, old: int, value: int, source: StringName
) -> void:
	if events == null or old == value:
		return
	if kind == &"rank":
		events.emit(&"fame.rank_changed", {"old": old, "new": value, "source": source})
		return
	events.emit(
		&"world.fame_changed",
		{"kind": kind, "delta": value - old, "value": value, "source": source}
	)


static func emit_changes(
	events: EventBus, fame: HeroFame, before: Dictionary, source: StringName
) -> void:
	if fame == null:
		return
	var after: Dictionary = snapshot(fame)
	for key: StringName in after:
		var old: int = before.get(key, after[key])
		var value: int = after[key]
		emit(events, key, old, value, source)
