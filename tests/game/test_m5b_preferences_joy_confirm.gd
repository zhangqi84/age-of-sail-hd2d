# 需求：REQ-M13-INPUT、REQ-M13-HELP   验收：ACC-M13-INPUT、ACC-M13-HELP、ACC-X-DEVICE
extends GutTest


func test_preferences_actual_joy_button_changes_once_and_opens_help_once() -> void:
	GameInputActions.register()
	var panel: PreferencesPanel = PreferencesPanel.new()
	add_child_autofree(panel)
	panel.open(AppSettings.defaults(), TextService.load_from("res://content/text"))
	var volume: Button = panel.find_child("MusicVolume", true, false) as Button
	var changes: Array[Dictionary] = []
	panel.changed.connect(func(values: Dictionary) -> void: changes.append(values))
	volume.grab_focus()
	await _press(JOY_BUTTON_A)
	assert_eq(changes.size(), 1)
	var levels: Dictionary = panel.values["volume"]
	var music: int = levels["music"]
	assert_eq(music, 90)
	var help: Button = panel.find_child("Help", true, false) as Button
	var requests: Array[int] = []
	panel.help_requested.connect(func() -> void: requests.append(1))
	help.grab_focus()
	await _press(JOY_BUTTON_A)
	assert_eq(requests.size(), 1)


func test_help_actual_joy_confirm_page_shoulders_and_cancel() -> void:
	GameInputActions.register()
	var panel: ModernHelp = ModernHelp.new()
	add_child_autofree(panel)
	panel.open(TextService.load_from("res://content/text"), &"classic")
	panel._next.grab_focus()
	await _press(JOY_BUTTON_A)
	assert_eq(panel.page, 1)
	await _press(JOY_BUTTON_RIGHT_SHOULDER)
	assert_eq(panel.page, 2)
	await _press(JOY_BUTTON_LEFT_SHOULDER)
	assert_eq(panel.page, 1)
	var closes: Array[int] = []
	panel.closed.connect(func() -> void: closes.append(1))
	panel._done.grab_focus()
	await _press(JOY_BUTTON_A)
	assert_eq(closes.size(), 1)
	assert_false(panel.visible)
	panel.open(TextService.load_from("res://content/text"), &"classic")
	await _press(JOY_BUTTON_B)
	assert_eq(closes.size(), 2)
	assert_false(panel.visible)


func _press(button: JoyButton) -> void:
	for down: bool in [true, false]:
		var event: InputEventJoypadButton = InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = down
		Input.parse_input_event(event)
		await get_tree().process_frame
