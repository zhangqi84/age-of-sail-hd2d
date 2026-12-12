# 验收：无（RC-260：环境设定“调低/调高”成对两行、数值重复、看不懂；用户 11-09 定方案 B 与项名）
# 三项并入设置面板：“游戏”页“镜头跟船”（紧……松）、“自动航行快慢”（快……慢），“声音”页“背景音乐”开关；
# 刻度条不显示内部数值；面板经 OptionsFlow.apply 改存档；环境设定入口打开“游戏”页、关上才返回。
extends UiWalkTest


func _panel() -> PreferencesPanel:
	return main.presentation.preferences_panel


func _row(node: String) -> Button:
	return _panel()._column.get_node_or_null(NodePath(node)) as Button


func _end(row: Button, side: String) -> String:
	var label: Label = row.get_node_or_null(NodePath("SettingsRow/Value/" + side)) as Label
	return label.text if label != null else ""


func _page(row: Button) -> int:
	var page: int = row.get_meta(&"page", -1)
	return page


func _text(end: String) -> String:
	return main.ui.label(TextRef.ui("preferences.scale." + end))


func _fill(row: Button) -> float:
	var fill: Control = row.get_node_or_null(^"SettingsRow/Value/Track/Fill") as Control
	return fill.anchor_right if fill != null else -1.0


func test_rows_sit_on_game_and_sound_pages_with_plain_ends() -> void:
	if not ready_to_walk():
		return
	var settings: SessionSettings = main.session.ctx.state.settings
	settings.scroll_range = 3
	settings.sea_delay = 2
	main.presentation._open_preferences()
	await get_tree().process_frame
	var follow: Button = _row("SeaFollow")
	var speed: Button = _row("SeaSpeed")
	var music: Button = _row("MusicSwitch")
	assert_not_null(follow)
	assert_not_null(speed)
	assert_not_null(music)
	if follow == null or speed == null or music == null:
		return
	assert_eq(_page(follow), 0, "镜头跟船在“游戏”页")
	assert_eq(_page(speed), 0, "自动航行快慢在“游戏”页")
	assert_eq(_page(music), 1, "背景音乐在“声音”页")
	assert_eq(_end(follow, "Low"), _text("tight"))
	assert_eq(_end(follow, "High"), _text("loose"))
	assert_eq(_end(speed, "Low"), _text("fast"), "用户定稿：快 ↔ 慢")
	assert_eq(_end(speed, "High"), _text("slow"))
	for row: Button in [follow, speed]:
		var texts: Array = row.find_children("*", "Label", true, false).map(
			func(node: Node) -> String: return (node as Label).text
		)
		for text: String in texts:
			assert_false(text.is_valid_int(), "不显示内部数值：%s" % text)
	assert_almost_eq(_fill(follow), 0.3, 0.001, "镜头跟船 3：条三成")
	assert_almost_eq(_fill(speed), 0.2, 0.001, "sea_delay 2：条两成，越满越慢")
	_panel()._close()


func test_steps_write_save_through_rules() -> void:
	if not ready_to_walk():
		return
	var ctx: FlowContext = main.session.ctx
	ctx.state.settings.scroll_range = 3
	ctx.state.settings.sea_delay = 2
	main.presentation._open_preferences()
	await get_tree().process_frame
	var follow: Button = _row("SeaFollow")
	var speed: Button = _row("SeaSpeed")
	var music: Button = _row("MusicSwitch")
	if follow == null or speed == null or music == null:
		fail_test("缺行")
		return
	var step: Callable = follow.get_meta(&"adjust")
	step.call(1, false)
	assert_eq(ctx.state.settings.scroll_range, 4, "往右更松")
	var slower: Callable = speed.get_meta(&"adjust")
	slower.call(1, false)
	assert_eq(ctx.state.settings.sea_delay, 3, "往右更慢：每步等得更久")
	for press: int in 10:
		slower.call(1, false)
	assert_eq(ctx.state.settings.sea_delay, 10, "到头停住，不越过 10")
	slower.call(-1, false)
	assert_eq(ctx.state.settings.sea_delay, 9, "往左更快")
	var before: bool = ctx.state.settings.enabled_option_2
	var allowed: bool = ctx.music_can_toggle.is_valid() and ctx.music_can_toggle.call()
	var toggle: Callable = music.get_meta(&"adjust")
	toggle.call(1, true)
	assert_eq(ctx.state.settings.enabled_option_2, before != allowed, "背景音乐照原版守卫切换")
	_panel()._close()


func test_options_entry_opens_game_page_and_returns_on_close() -> void:
	if not ready_to_walk():
		return
	var done: Array[Choice] = []
	var task: Callable = func() -> void: done.append(await main.interaction.open_settings())
	task.call()
	await get_tree().process_frame
	assert_true(_panel().visible, "环境设定打开设置面板")
	assert_eq(_panel().page, 0, "打开在“游戏”页")
	assert_true(done.is_empty(), "面板开着时不返回")
	_panel()._close()
	await get_tree().process_frame
	assert_eq(done.size(), 1, "关上才返回")
	if done.size() == 1:
		assert_true(done[0].cancelled)
		assert_gt(done[0].wait_units, 0, "停留时间按菜单轮询计等待")


## 用户 11-10 选一行版：每条说明在 1280 档放得下一行（实测约 22 个全角字；数字、空格算半格）。
func test_every_settings_note_fits_one_line() -> void:
	for locale: String in ["zh_hans", "zh_hant"]:
		var parsed: Variant = JSON.parse_string(
			FileAccess.get_file_as_string("res://content/text/ui/%s.json" % locale)
		)
		var document: Dictionary = parsed if parsed is Dictionary else {}
		var entries: Dictionary = document.get("entries", {})
		var checked: int = 0
		for key: String in entries:
			if not key.begins_with("ui:preferences.desc."):
				continue
			var entry: Dictionary = entries[key]
			var text: String = entry["text"]
			var width: float = 0.0
			for index: int in text.length():
				width += 0.5 if text.unicode_at(index) < 0x2000 else 1.0
			assert_true(width <= 22.0, "%s %s 超过一行：%s" % [locale, key, text])
			checked += 1
		assert_gt(checked, 10, "%s 读到了说明" % locale)
