# 验收：无（RC-050 RC4 补证：150% 缩放小窗下设置页底部按钮被操作提示条盖住）
extends GutTest


func after_each() -> void:
	UiScale.configure(1.0, 100, Vector2(1920, 1080))


func test_footer_stays_above_hint_bar_at_150_percent() -> void:
	var window: Vector2 = Vector2(1280, 686)
	UiScale.configure(1.0, 150, window)
	var panel: PreferencesPanel = PreferencesPanel.new()
	add_child_autofree(panel)
	panel.leave = {"show": true, "title_allowed": true, "quit_allowed": true}
	panel.open(AppSettings.defaults(), TextService.load_from("res://content/text"))
	var area: Rect2 = Rect2(UiScale.size(16, 60), window - UiScale.size(32, 76))
	panel.fit_area(area)
	await wait_process_frames(3)
	var hint_top: float = area.end.y - SettingsRows.px(64)
	assert_lte(panel.position.y + panel.size.y, hint_top + 0.5, "面板收在提示条以上")
	var outer: Rect2 = panel.get_global_rect().grow(0.5)
	for key: String in ["Restore", "Done", "ReturnTitle", "QuitGame"]:
		var button: Button = panel.find_child(key, true, false) as Button
		assert_true(outer.encloses(button.get_global_rect()), key + " 整个在面板内")
