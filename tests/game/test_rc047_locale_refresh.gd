# 验收：无（RC-047：切换简繁后偏好页其余选项仍是旧语言，关掉重开才刷新，RCW-0002）
# 偏好页改“语言”后，宿主按 changed 切换语言；面板整页按新语言重建，焦点留在“语言”行。
extends HdReleaseTest


func test_other_rows_follow_new_locale_immediately() -> void:
	var text: TextService = TextService.load_from("res://content/text")
	var locales: Array[StringName] = text.available_locales()
	if locales.size() < 2:
		pending("需要简繁两个语言包")
		return
	var values: Dictionary = AppSettings.new(MemorySaveBackend.new()).load_settings()
	values["locale"] = String(locales[0]).to_lower()
	text.set_locale(text.package_for(str(values["locale"])))
	var panel: PreferencesPanel = PreferencesPanel.new()
	add_child_autofree(panel)
	panel.changed.connect(
		func(changed: Dictionary) -> void: text.set_locale(text.package_for(str(changed["locale"])))
	)
	panel.open(values, text)
	panel.fit_area(Rect2(Vector2.ZERO, Vector2(1280, 720)))
	await get_tree().process_frame
	var before: String = _row_text(panel, "AnimSpeed")
	assert_eq(before, text.plain(TextRef.ui("preferences.name.anim_speed")))
	for side: String in ["Next", "Previous"]:
		var locale: Button = panel.find_child("Locale", true, false) as Button
		var step: Button = locale.get_node(NodePath("SettingsRow/Value/" + side)) as Button
		await RealInput.press(self, step)
		await get_tree().process_frame
		if side == "Next":
			assert_ne(_row_text(panel, "AnimSpeed"), before, "简繁写法不同的一行要换字")
		var expected: String = text.plain(TextRef.ui("preferences.name.anim_speed"))
		assert_eq(_row_text(panel, "AnimSpeed"), expected, "%s 后其余行换成当前语言" % side)
		var focus: Control = get_viewport().gui_get_focus_owner()
		assert_eq(focus.name if focus != null else &"", &"Locale", "焦点留在语言行")
	assert_eq(_row_text(panel, "AnimSpeed"), before, "切回原语言后与打开时一致")


func _row_text(panel: PreferencesPanel, node: String) -> String:
	var row: Button = panel.find_child(node, true, false) as Button
	return (row.get_node(^"SettingsRow/Name") as Label).text
