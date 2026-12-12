# 验收：无（#681 复验回归：关偏好面板的松手漏到城市被当成点地）
# 解除暂停后、本层收到下一次按下之前的松手不算点地；之后按下再松开照常选格。
extends GutTest


func _touch(controls: TravelInput, pressed: bool) -> void:
	var touch: InputEventScreenTouch = InputEventScreenTouch.new()
	touch.pressed = pressed
	controls._unhandled_input(touch)


func test_release_leaking_after_pause_is_not_a_target() -> void:
	var controls: TravelInput = TravelInput.new()
	add_child_autofree(controls)
	watch_signals(controls)
	controls.waiting = true
	controls.set_paused(true)
	controls.set_paused(false)
	_touch(controls, false)
	assert_signal_emit_count(controls, "target_selected", 0, "漏下来的松手不选格")
	_touch(controls, true)
	_touch(controls, false)
	assert_signal_emit_count(controls, "target_selected", 1, "按下再松开照常选格")
