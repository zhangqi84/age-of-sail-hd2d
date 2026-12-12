# 需求：DEC-REBIND / PR306   验收：ACC-M13-INPUT、ACC-X-DEVICE
# 同族范围：GameTextBox继续、StoryOverlay跳过、EndingView跳过/统计卡。
# 指针触点不接原生焦点；统计卡保留焦点并只接受精确应用映射。无规则/外部剧情数据。
extends GutTest

var _snapshot: Dictionary = {}
var _events: int = 0


func before_each() -> void:
	GameInputActions.register()
	for action: StringName in InputMap.get_actions():
		_snapshot[action] = InputMap.action_get_events(action)
	_events = 0


func after_each() -> void:
	for action: StringName in _snapshot:
		InputMap.action_erase_events(action)
		for event: InputEvent in _snapshot[action]:
			InputMap.action_add_event(action, event)
	await wait_process_frames(2)


## ACC-M13-INPUT-C04
func test_text_continue_is_pointer_only_and_uses_mapped_q_once() -> void:
	_bind(&"app_confirm", KEY_Q)
	var box: GameTextBox = GameTextBox.new()
	box.speed = 0
	add_child_autofree(box)
	box.finished.connect(func() -> void: _events += 1)
	box.present(FormattedText.new())
	var button: Button = box._advance_row.get_child(0) as Button
	assert_eq(button.focus_mode, Control.FOCUS_NONE, "继续按钮仅提供指针触点")
	if button.focus_mode != Control.FOCUS_NONE:
		button.grab_focus()
	await wait_process_frames(2)
	if not await _old_accepts_blocked():
		return
	assert_true(box.active)
	await _press(KEY_Q, true)
	assert_true(box.active, "ShiftQ不能命中Q确认")
	assert_eq(_events, 0)
	await _press(KEY_Q)
	assert_false(box.active)
	assert_eq(_events, 1)


## ACC-X-DEVICE
func test_story_skip_is_pointer_only_and_uses_mapped_cancel_once() -> void:
	_bind(&"app_cancel", KEY_E)
	var overlay: StoryOverlay = StoryOverlay.new()
	overlay.time_scale = 0.0
	add_child_autofree(overlay)
	overlay.skip_requested.connect(func() -> void: _events += 1)
	overlay.begin_event("fixture:native_buttons", StoryPresenterBase.TIER_A, true)
	assert_eq(overlay._skip.focus_mode, Control.FOCUS_NONE, "剧情跳过仅提供指针触点")
	if overlay._skip.focus_mode != Control.FOCUS_NONE:
		overlay._skip.grab_focus()
	await wait_process_frames(2)
	if not await _old_accepts_blocked():
		return
	await _press(KEY_E, true)
	assert_eq(_events, 0, "ShiftE不能命中E取消")
	await _press(KEY_E)
	assert_eq(_events, 1, "按下/释放只发一次跳过")


## ACC-X-DEVICE
func test_ending_skip_is_pointer_only_and_uses_mapped_menu_once() -> void:
	_bind(&"app_menu", KEY_E)
	var ending: EndingView = _ending()
	assert_eq(ending._skip.focus_mode, Control.FOCUS_NONE, "结局跳过仅提供指针触点")
	if ending._skip.focus_mode != Control.FOCUS_NONE:
		ending._skip.grab_focus()
	await wait_process_frames(2)
	if not await _old_accepts_blocked():
		return
	assert_false(ending._skip_segment)
	await _press(KEY_E, true)
	assert_eq(_events, 0)
	assert_false(ending.skip_prompt.is_open(), "ShiftE不能命中E跳过")
	await _press(KEY_E)
	# A4 结-12（用户 11-14 定稿帧 12_跳过确认）：结局里 app_menu 先出跳过确认卡，不直接跳过本段；
	# 一次按下/释放只开一次确认卡、不推进演出。
	assert_true(ending.skip_prompt.is_open(), "结局沿用app_menu，按一次出跳过确认")
	assert_eq(_events, 0, "确认前不推进")
	assert_false(ending._skip_segment, "确认前不跳过本段")


## ACC-M13-INPUT-C04
func test_ending_card_keeps_focus_but_accepts_only_mapped_q_once() -> void:
	_bind(&"app_confirm", KEY_Q)
	var ending: EndingView = _ending()
	# 最小生产widget装配统计卡等待态，不执行规则/结局流程。A4 结-11 起统计卡到生涯段才建，
	# 这里按生产路径进卡（空画面、无数据行），不再预先隐藏挂着。
	var segment: EndingCutscenePlan.Segment = EndingCutscenePlan.Segment.new()
	segment.id = EndingCutscenePlan.SEGMENT_CARD
	ending._play_card_enter(segment, {})
	ending._set_waiting(true)
	ending._card_back.grab_focus()
	await wait_process_frames(2)
	assert_eq(get_viewport().gui_get_focus_owner(), ending._card_back)
	if not await _old_accepts_blocked():
		return
	assert_true(ending._card.is_visible_in_tree())
	await _press(KEY_Q, true)
	assert_eq(_events, 0, "ShiftQ不能命中Q确认")
	await _press(KEY_Q)
	assert_eq(_events, 1, "统计卡一次确认只推进一次")


func _ending() -> EndingView:
	var ending: EndingView = EndingView.new()
	ending.time_scale = 0.0
	add_child_autofree(ending)
	ending.advanced.connect(func() -> void: _events += 1)
	ending.playing = true
	ending._begin()
	return ending


func _bind(action: StringName, code: Key) -> void:
	var result: Dictionary = GameInputBindings.rebind({}, action, "keyboard", _key(code))
	var accepted: bool = result.ok
	assert_true(accepted, "最小夹具必须成功改绑")
	GameInputBindings.apply(result.keymaps)


func _old_accepts_blocked() -> bool:
	for event: InputEventKey in [_key(KEY_ENTER), _key(KEY_SPACE), _key(KEY_ENTER, true)]:
		await _send(event)
		assert_eq(_events, 0, "旧Enter/Space/ShiftEnter不得穿透原生ui_accept")
		if _events != 0:
			return false
	return true


func _key(code: Key, shift: bool = false) -> InputEventKey:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.shift_pressed = shift
	event.pressed = true
	return event


func _press(code: Key, shift: bool = false) -> void:
	await _send(_key(code, shift))


func _send(event: InputEventKey) -> void:
	Input.parse_input_event(event)
	await wait_process_frames(2)
	event.pressed = false
	Input.parse_input_event(event)
	await wait_process_frames(2)


## ACC-X-DEVICE
func test_help_native_guard_blocks_modified_old_accept_but_keeps_mapped_confirm_exact() -> void:
	_bind(&"app_confirm", KEY_Q)
	var help: ModernHelp = ModernHelp.new()
	add_child_autofree(help)
	help.closed.connect(func() -> void: _events += 1)
	help.open(TextService.load_from("res://content/text"), &"classic")
	help.fit_area(DisplayLayout.safe_rect(get_viewport().get_visible_rect().size))
	await wait_process_frames(2)
	assert_eq(get_viewport().gui_get_focus_owner(), help._done)
	var ctrl_space: InputEventKey = _key(KEY_SPACE)
	ctrl_space.ctrl_pressed = true
	for event: InputEventKey in [_key(KEY_ENTER, true), ctrl_space]:
		await _send(event)
		assert_eq(_events, 0, "原生ui_accept的非精确旧组合也必须阻断")
		assert_true(help.visible)
		if not help.visible:
			return
	await _press(KEY_Q, true)
	assert_eq(_events, 0, "应用映射仍严格精确，ShiftQ不得确认")
	assert_true(help.visible)
	if not help.visible:
		return
	await _press(KEY_Q)
	assert_eq(_events, 1)
	assert_false(help.visible)
