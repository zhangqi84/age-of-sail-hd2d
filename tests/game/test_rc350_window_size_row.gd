# 验收：无（RC-350 回归：全屏时窗口尺寸行灰显，行按钮自身的整句文字不能透出来压在名称上）
# 设置面板每行由 SettingsRows 在按钮上叠“名称 + 值”，按钮自身文字（“窗口尺寸：2048 × 1152”）各态字色都是透明。
# RCW-0211：全屏 2048×1152、界面 125% 时，左侧“窗口尺寸”笔画重叠且显示成整句——禁用字色被改回可见。
extends UiWalkTest

var _document: Dictionary


func before_each() -> void:
	await super.before_each()
	if main != null and main.presentation != null:
		_document = main.presentation.preferences.duplicate(true)


func after_each() -> void:
	if main != null and main.presentation != null:
		var panel: PreferencesPanel = main.presentation.preferences_panel
		if is_instance_valid(panel) and panel.visible:
			panel._close()
		main.presentation.preferences = _document
	UiScale.configure(1.0, 100, get_viewport().get_visible_rect().size)
	await super.after_each()


func test_fullscreen_window_size_row_keeps_own_text_hidden_at_every_scale() -> void:
	if not ready_to_walk():
		return
	var coordinator: GameUiCoordinator = main.presentation
	var panel: PreferencesPanel = coordinator.preferences_panel
	if panel.platform == null or not panel.platform.supports_window_settings():
		pass_test("本平台没有窗口设置")
		return
	for percent: int in [100, 125, 150]:
		UiScale.configure(1.0, percent, Vector2(2048, 1152))
		var document: Dictionary = _document.duplicate(true)
		var window: Dictionary = document.get("window", {})
		window["mode"] = "fullscreen"
		document["window"] = window
		coordinator.preferences = document
		coordinator._open_preferences()
		panel._show_page(2)
		for frame: int in 6:
			await get_tree().process_frame
		var row: Button = panel.find_child("WindowSize", true, false) as Button
		assert_not_null(row, "%d%% 有窗口尺寸行" % percent)
		if row == null:
			panel._close()
			continue
		assert_true(row.disabled, "%d%% 全屏时灰显" % percent)
		for state: StringName in [&"font_disabled_color", &"font_color", &"font_focus_color"]:
			assert_eq(
				row.get_theme_color(state).a,
				0.0,
				"%d%% 行按钮自身文字 %s 透明（只画叠上的名称与值）" % [percent, state]
			)
		var name: Label = row.get_node(^"SettingsRow/Name") as Label
		assert_eq(name.text, panel._label("preferences.name.window_size"), "左侧只写名称")
		panel._close()
		for frame: int in 2:
			await get_tree().process_frame
