## 本机诊断实现仅用于显式基准，不进入core运行时。
class_name WallClockLoadProfile
extends DataLoadProfile

var stages: Dictionary[String, int] = {}
var _start: int = Time.get_ticks_usec()
var _last: int = _start


func mark(stage: String) -> void:
	var now: int = Time.get_ticks_usec()
	stages[stage] = stages.get(stage, 0) + now - _last
	_last = now


func finish() -> void:
	Diagnostics.warn(
		&"data.load_profile", {"total_us": Time.get_ticks_usec() - _start, "stages_us": stages}
	)
