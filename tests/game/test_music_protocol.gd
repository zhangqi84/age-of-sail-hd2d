# 需求：REQ-M13-AUDIO   验收：ACC-M13-AUDIO、ACC-X-AUDIO-GATE
# 中文E870/265C5/1BEBC，手写边界期望；不覆盖效果音。
extends GutTest


func test_disabled_request_precedes_range_guard_and_toggle_gate() -> void:
	var state: MusicRequestState = MusicRequestState.new()
	assert_false(state.can_toggle())
	assert_eq(state.request(255), [])
	assert_eq(state.current, 255)
	assert_true(state.dirty)
	assert_false(state.can_toggle())
	assert_eq(state.request(5), [])
	assert_true(state.can_toggle())
	assert_eq(str(state.set_enabled(true)[0]["kind"]), "play")
	assert_eq(state.current, 5)
	assert_false(state.dirty)
	assert_true(state.request(5).is_empty())
	assert_true(state.request(24).is_empty())
	assert_eq(state.current, 5)


func test_restart_wrapper_noop_and_finished_replay() -> void:
	var state: MusicRequestState = MusicRequestState.new()
	state.enabled = true
	var commands: Array[Dictionary] = state.request(21, true)
	assert_eq(str(commands[0]["kind"]), "play")
	assert_false(_boolean(commands[0]["restart"]))
	state.mark_finished()
	assert_eq(str(state.request(21, true)[0]["kind"]), "play")
	commands = state.request(22)
	assert_eq(str(commands[0]["kind"]), "fade")
	assert_eq(str(commands[1]["kind"]), "noop")
	assert_eq(state.current, 22)
	assert_false(state.active)
	assert_false(state.dirty)


func test_load_and_disable_preserve_runtime_identity() -> void:
	var state: MusicRequestState = MusicRequestState.new()
	state.enabled = true
	state.request(4)
	assert_eq(_number(state.set_enabled(false)[0]["count"]), 5)
	assert_eq(state.current, 4)
	assert_false(state.dirty)
	state.set_enabled(true)
	assert_true(state.on_loaded(true).is_empty())
	assert_eq(state.current, 4)
	assert_eq(_number(state.on_loaded(false)[0]["count"]), 20)
	assert_eq(state.current, 4)
	assert_false(state.dirty)


func test_no_driver_never_records_and_wrapper_still_runs_when_disabled() -> void:
	var state: MusicRequestState = MusicRequestState.new()
	state.driver_available = false
	assert_true(state.request(3).is_empty())
	assert_eq(state.current, 255)
	state.driver_available = true
	assert_eq(str(state.request(21, true)[0]["kind"]), "restart_off")
	assert_eq(state.current, 21)
	assert_true(state.dirty)


func _number(value: Variant) -> int:
	var result: int = value
	return result


func _boolean(value: Variant) -> bool:
	var result: bool = value
	return result
