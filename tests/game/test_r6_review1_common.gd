# 验收：ACC-X-DEVICE、ACC-M13-INPUT
# PR306-R1：只选中行绘制A框；90%必须走真实偏好而非测试手改几何。
extends HdReleaseTest


func after_each() -> void:
	UiScale.configure(1.0, 100)
	await super.after_each()


func test_whole_rows_are_plain_except_one_focused_selection() -> void:
	UiScale.configure(1.0, 100)
	var theme: Theme = Theme.new()
	theme.default_font = FontResolver.new().resolve(&"zh_Hans")
	UiSkin.apply(theme, ArtResolver.new())
	var panel: PanelContainer = PanelContainer.new()
	panel.theme = theme
	panel.size = Vector2(500, 400)
	add_child_autofree(panel)
	var scroll: ScrollContainer = ScrollContainer.new()
	panel.add_child(scroll)
	var column: VBoxContainer = VBoxContainer.new()
	scroll.add_child(column)
	var buttons: Array[Button] = []
	for index: int in 3:
		var button: Button = Button.new()
		button.text = "列表项 %d" % index
		button.custom_minimum_size = Vector2(300, 60)
		button.disabled = index == 2
		column.add_child(button)
		buttons.append(button)
	var controller: FrameScrollController = FrameScrollController.new()
	panel.add_child(controller)
	controller.bind(scroll, column, panel, ArtResolver.new(), func() -> bool: return true)
	await wait_process_frames(5)
	controller.refresh()
	for button: Button in buttons:
		for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
			assert_true(button.get_theme_stylebox(state) is StyleBoxEmpty, "普通/悬停/禁用不叠画第二个框")
		var hit: Rect2 = button.get_meta(&"facility_hit_rect")
		assert_gte(hit.size.y, 44.0)
	buttons[0].grab_focus()
	# RC-120：悬停要鼠标真的移动过才改焦点。
	var moved: InputEventMouseMotion = InputEventMouseMotion.new()
	moved.position = get_viewport().get_mouse_position() + Vector2(0, 40)
	controller._input(moved)
	buttons[1].mouse_entered.emit()
	assert_eq(get_viewport().gui_get_focus_owner(), buttons[1], "鼠标悬停移动唯一选中态")
	buttons[2].mouse_entered.emit()
	assert_eq(get_viewport().gui_get_focus_owner(), buttons[1], "禁用项不夺取焦点")
	assert_eq(buttons[2].get_theme_color(&"font_disabled_color"), UiSkinHd.DISABLED)


func test_ninety_percent_survives_settings_and_is_reachable_from_eighty() -> void:
	var store: AppSettings = AppSettings.new(MemorySaveBackend.new())
	var settings: Dictionary = AppSettings.defaults()
	settings.ui_scale_percent = 90
	assert_eq(store.save_settings(settings), OK)
	var loaded_percent: int = store.load_settings().ui_scale_percent
	assert_eq(loaded_percent, 90)
	UiScale.configure(1.0, loaded_percent, Vector2(1280, 720))
	assert_eq(UiScale.user_factor, 0.9)
	var panel: PreferencesPanel = PreferencesPanel.new()
	add_child_autofree(panel)
	settings.ui_scale_percent = 80
	panel.open(settings, TextService.load_from("res://content/text"))
	panel.fit_area(Rect2(Vector2.ZERO, Vector2(1280, 720)))
	await RealInput.press(self, panel._tabs[2])
	var scale_button: Button = panel.find_child("UiScalePercent", true, false) as Button
	assert_not_null(scale_button)
	if scale_button != null:
		await RealInput.press(self, scale_button.get_node(^"SettingsRow/Value/Next") as BaseButton)
		var selected_percent: int = panel.values.ui_scale_percent
		assert_eq(selected_percent, 90, "生产偏好页80下一项为90")
