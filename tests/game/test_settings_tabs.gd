# 验收：无（设置画面第二轮版式，ui-hd2d.md §6.13.1，用户 2026-10-27 选 A）
# 四个分页签、每页只显示本页的行、左右键调值、Q/E 翻页、恢复默认只恢复当前页、说明栏跟随选中项。
extends HdReleaseTest


## 动作表平时由 main 注册；单独跑本文件时没有别的用例先注册，这里自己来。
func before_each() -> void:
	await super.before_each()
	GameInputActions.register()


func _open() -> PreferencesPanel:
	var panel: PreferencesPanel = PreferencesPanel.new()
	panel.platform = DesktopPlatformServices.new()
	add_child_autofree(panel)
	panel.open(AppSettings.defaults(), TextService.load_from("res://content/text"))
	panel.fit_area(Rect2(Vector2.ZERO, Vector2(1280, 720)))
	return panel


func _visible_rows(panel: PreferencesPanel) -> Array[String]:
	var names: Array[String] = []
	for child: Node in panel._column.get_children():
		if child is Button and (child as Button).visible:
			names.append(str((child as Button).get_meta(&"note")))
	return names


func _key(panel: PreferencesPanel, code: Key) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	panel._unhandled_input(event)


func test_four_tabs_and_pages_hold_their_rows() -> void:
	var panel: PreferencesPanel = _open()
	assert_eq(panel._tabs.size(), 4)
	assert_eq(panel._tabs[0].text, "游戏")
	assert_eq(
		_visible_rows(panel),
		["preferences.desc.locale", "preferences.desc.text_speed", "preferences.desc.anim_speed"]
	)
	_key(panel, KEY_E)
	assert_eq(panel.page, 1, "E 翻到下一页")
	assert_eq(
		_visible_rows(panel),
		[
			"preferences.desc.music_volume",
			"preferences.desc.sfx_volume",
			"preferences.desc.original_sfx"
		]
	)
	_key(panel, KEY_Q)
	_key(panel, KEY_Q)
	assert_eq(panel.page, 3, "Q 从第一页往回翻到最后一页")
	assert_eq(
		_visible_rows(panel),
		[
			"preferences.desc.city_default_run",
			"preferences.desc.sea_steering",
			"preferences.desc.bindings",
			"preferences.desc.help"
		]
	)
	await RealInput.press(self, panel._tabs[2])
	assert_eq(panel.page, 2, "点页签直接切换")
	assert_true(_visible_rows(panel).has("preferences.desc.quality_tier"))


func test_left_right_adjust_and_volume_stops_at_ends() -> void:
	var panel: PreferencesPanel = _open()
	var speed: Button = panel._column.get_child(1) as Button
	speed.grab_focus()
	var note: String = panel._label("preferences.desc.text_speed")
	assert_eq(panel._note.text, note, "说明栏写选中项")
	assert_false(note.is_empty() or note.begins_with("preferences."), "说明取自文案包")
	var right: Callable = speed.get_meta(&"adjust")
	right.call(1, false)
	var faster: int = panel.values["text_speed"]
	assert_eq(faster, 2)
	right.call(-1, false)
	right.call(-1, false)
	var instant: int = panel.values["text_speed"]
	assert_eq(instant, 0)
	var music: Button = panel.find_child("MusicVolume", true, false) as Button
	var adjust: Callable = music.get_meta(&"adjust")
	for step: int in 5:
		adjust.call(1, false)
	var loudest: int = panel.values["volume"]["music"]
	assert_eq(loudest, 100, "音量到 100 停住，不绕回 0")
	await RealInput.press(self, panel._tabs[1])
	var row: Rect2 = music.get_global_rect()
	var label_side: Vector2 = row.position + Vector2(30.0, row.size.y / 2.0)
	await RealInput.click(get_tree(), get_viewport(), label_side)
	var wrapped: int = panel.values["volume"]["music"]
	assert_eq(wrapped, 0, "按下整行仍循环，回车也能调到每一档")
	adjust.call(-1, false)
	adjust.call(1, false)
	for step: int in 10:
		adjust.call(1, false)
	var fill: Control = music.get_node(^"SettingsRow/Value/Track/Fill")
	assert_almost_eq(fill.anchor_right, 1.0, 0.001, "进度条随值")


func test_restore_defaults_only_current_page() -> void:
	var panel: PreferencesPanel = _open()
	panel.values["text_speed"] = 4
	panel.values["volume"]["music"] = 30
	panel._show_page(1)
	panel._restore_answered(true)
	var music: int = panel.values["volume"]["music"]
	var speed: int = panel.values["text_speed"]
	assert_eq(music, 80, "声音页恢复默认")
	assert_eq(speed, 4, "别的页不动")
	assert_eq(panel.page, 1, "恢复后停在当前页")


func test_window_size_is_grayed_not_hidden_in_fullscreen() -> void:
	var panel: PreferencesPanel = PreferencesPanel.new()
	panel.platform = DesktopPlatformServices.new()
	add_child_autofree(panel)
	var document: Dictionary = AppSettings.defaults()
	document["window"]["mode"] = "fullscreen"
	panel.open(document, TextService.load_from("res://content/text"))
	var size_row: Button = panel.find_child("WindowSize", true, false) as Button
	if not panel.platform.supports_window_settings():
		assert_null(size_row)
		return
	assert_not_null(size_row, "全屏时窗口尺寸仍在")
	assert_true(size_row.disabled, "全屏时灰显")


func test_selected_rows_and_tabs_use_paper_with_device_hints() -> void:
	var panel: PreferencesPanel = _open()
	var row: Button = panel._column.get_child(0) as Button
	var focus: StyleBox = row.get_theme_stylebox(&"focus")
	assert_true(focus is StyleBoxTexture)
	assert_true(panel._tabs[0].get_theme_stylebox(&"normal") is StyleBoxTexture)
	assert_eq(panel._note.get_theme_color(&"font_color"), ParchmentSkin.MUTED)
	var hints: HdKeyHints = panel._hints
	hints.set_device(&"keyboard")
	assert_eq(str(hints.items()[0][1]), "Q / E")
	hints.set_device(&"controller")
	assert_eq(str(hints.items()[0][0]), "rb")
	hints.set_device(&"mouse")
	await wait_process_frames(3)
	assert_eq(str(hints.items()[0][0]), "mouse_left")
	assert_false(panel.get_global_rect().intersects(hints.get_global_rect()))


## RCW-0264：150% 界面缩放下设置列表溢出时，上翻页铆扣透明热区不得压住上方页签；
## 1080p 与 720p 左键单击各页签中央均可正常切页，且上下翻页铆扣本身仍可滚页。
func test_tabs_center_clickable_at_150_scale_when_list_overflows() -> void:
	var saved_size: Vector2i = get_window().size
	for win: Vector2i in [Vector2i(1920, 1080), Vector2i(1280, 720)]:
		get_window().size = win
		await wait_process_frames(2)
		var view_size: Vector2 = get_viewport().get_visible_rect().size
		UiScale.configure(1.0, 150, view_size)
		var panel: PreferencesPanel = PreferencesPanel.new()
		panel.platform = DesktopPlatformServices.new()
		add_child_autofree(panel)
		var doc: Dictionary = AppSettings.defaults()
		doc["ui_scale_percent"] = 150
		panel.open(doc, TextService.load_from("res://content/text"))
		var safe: Rect2 = DisplayLayout.safe_rect(view_size)
		panel.fit_area(
			Rect2(safe.position + UiScale.size(16, 60), safe.size - UiScale.size(32, 76))
		)
		await wait_process_frames(4)
		panel._show_page(2)
		await wait_process_frames(4)
		var up_rect: Rect2 = panel._frame_scroll.up.get_global_rect()
		var down_rect: Rect2 = panel._frame_scroll.down.get_global_rect()
		assert_true(panel._frame_scroll.up.visible, "%s 150%% 画面页应出现翻页铆扣（复现前提）" % [win])
		for tab: Button in panel._tabs:
			assert_false(
				up_rect.intersects(tab.get_global_rect()),
				"%s 150%% 上铆扣热区 %s 不得压住页签 %s" % [win, up_rect, tab.name]
			)
		for footer_btn: Button in [panel._restore, panel._back]:
			assert_false(
				down_rect.intersects(footer_btn.get_global_rect()),
				"%s 150%% 下铆扣热区不得压住底部按钮 %s" % [win, footer_btn.name]
			)
		for target: int in [0, 3, 2, 1]:
			var center: Vector2 = panel._tabs[target].get_global_rect().get_center()
			await RealInput.click(get_tree(), get_viewport(), center)
			await wait_process_frames(2)
			assert_eq(panel.page, target, "%s 150%% 单击页签 %d 中央应立即切页" % [win, target])
		await RealInput.click(
			get_tree(), get_viewport(), panel._tabs[2].get_global_rect().get_center()
		)
		await wait_process_frames(3)
		assert_eq(panel.page, 2)
		await RealInput.click(
			get_tree(), get_viewport(), panel._frame_scroll.down.get_global_rect().get_center()
		)
		await wait_process_frames(3)
		assert_gt(panel._scroll.scroll_vertical, 0, "%s 150%% 下翻页铆扣仍可向下滚页" % [win])
		await RealInput.click(
			get_tree(), get_viewport(), panel._frame_scroll.up.get_global_rect().get_center()
		)
		await wait_process_frames(3)
		assert_eq(panel._scroll.scroll_vertical, 0, "%s 150%% 上翻页铆扣仍可向上滚回顶部" % [win])
		panel.queue_free()
		await wait_process_frames(2)
	get_window().size = saved_size
	UiScale.configure(1.0, 100, Vector2(saved_size))


func test_steering_changes_on_controls_page_and_restores_classic() -> void:
	var panel: PreferencesPanel = _open()
	panel._show_page(3)
	await wait_process_frames(2)
	var row: Button = panel.find_child("SeaSteering", true, false) as Button
	assert_not_null(row)
	if row == null:
		return
	assert_string_contains(row.text, "经典八向")
	await RealInput.press(self, row.get_node(^"SettingsRow/Value/Next") as Button)
	assert_string_contains(row.text, "自由转舵")
	var enabled: bool = panel.values["sea_steering"]
	assert_true(enabled)
	panel._restore_answered(true)
	enabled = panel.values["sea_steering"]
	assert_false(enabled)
