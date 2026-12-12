# 需求：REQ-M13-HELP   验收：ACC-M13-HELP
extends GutTest


## ACC-M13-HELP-C01
func test_help_page_is_ui_only_with_runtime_key_names() -> void:
	assert_true(ResourceLoader.exists("res://game/ui/help/modern_help.gd"))
	if not ResourceLoader.exists("res://game/ui/help/modern_help.gd"):
		return
	var script: GDScript = load("res://game/ui/help/modern_help.gd")
	var panel: Control = script.new()
	add_child_autofree(panel)
	var text: TextService = TextService.load_from("res://content/text")
	panel.call("open", text, &"classic")
	var controls: String = panel.call("controls_text")
	for action: StringName in [
		&"app_confirm", &"app_cancel", &"app_menu", &"app_page_up", &"app_page_down"
	]:
		for device: String in ["keyboard", "gamepad"]:
			var displayed: String = GameInputBindings.binding_text(action, device, text)
			assert_false(displayed.is_empty())
			assert_string_contains(controls, displayed, "帮助展示真实映射的本地化按键名")
	for name: String in ["enter", "escape", "pageup", "pagedown"]:
		var localized: String = text.plain(TextRef.ui("bindings.key." + name))
		assert_string_contains(controls, localized, "默认功能键必须显示可读中文名称")
	panel.call("turn_page", 1)
	var current: int = panel.get("page")
	assert_eq(current, 1)
	panel.call("turn_page", -1)
	current = panel.get("page")
	assert_eq(current, 0)


func test_help_confirm_name_tracks_runtime_keyboard_rebinding() -> void:
	GameInputActions.ensure()
	var previous: Array[InputEvent] = InputMap.action_get_events(&"app_confirm")
	InputMap.action_erase_events(&"app_confirm")
	for event: InputEvent in previous:
		if not event is InputEventKey:
			InputMap.action_add_event(&"app_confirm", event)
	var replacement: InputEventKey = InputEventKey.new()
	replacement.physical_keycode = KEY_TAB
	InputMap.action_add_event(&"app_confirm", replacement)
	var panel: ModernHelp = ModernHelp.new()
	add_child_autofree(panel)
	var text: TextService = TextService.load_from("res://content/text")
	panel.open(text, &"classic")
	var confirm_line: String = panel.controls_text().split("\n")[0]
	var expected: String = text.plain(TextRef.ui("bindings.key.tab"))
	assert_ne(expected, OS.get_keycode_string(KEY_TAB), "中文键名不是OS英文名称")
	assert_string_contains(confirm_line, expected, "帮助的确认说明随真实按键变化")
	assert_false(confirm_line.contains(text.plain(TextRef.ui("bindings.key.enter"))))
	InputMap.action_erase_events(&"app_confirm")
	for event: InputEvent in previous:
		InputMap.action_add_event(&"app_confirm", event)


## APP-18：操作页列出目的地、停船、偏好、八方向和全屏，键名随真实映射。
func test_controls_page_lists_sea_and_window_keys() -> void:
	GameInputActions.ensure()
	var panel: ModernHelp = ModernHelp.new()
	add_child_autofree(panel)
	var text: TextService = TextService.load_from("res://content/text")
	panel.open(text, &"classic")
	var controls: String = panel.controls_text()
	for action: StringName in [&"app_destination", &"app_stop", &"app_preferences"]:
		for device: String in ["keyboard", "gamepad"]:
			var displayed: String = GameInputBindings.binding_text(action, device, text)
			assert_false(displayed.is_empty(), "%s %s" % [action, device])
			assert_string_contains(controls, displayed)
	assert_string_contains(
		controls, GameInputBindings.binding_text(&"app_fullscreen", "keyboard", text)
	)
	assert_string_contains(controls, "8 9 6 3 2 1 4 7")
