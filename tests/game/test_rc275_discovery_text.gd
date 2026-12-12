# 验收：无（RC-275，RCW-0156：发现物详情有图，下方说明框空白）
# HD 皮肤、真实数据下打开巨石阵，即发现物 0：
# 说明全文写进详情区并且看得见；表格摘空后不留一个空框。
extends UiWalkTest


func test_stonehenge_description_is_visible_in_hd() -> void:
	await _check_stonehenge()


## 1280×720：说明三行，详情区跟着撑开，不出滚动条。
func test_stonehenge_description_fits_at_1280() -> void:
	get_window().size = Vector2i(1280, 720)
	for frame: int in 3:
		await get_tree().process_frame
	await _check_stonehenge()
	get_window().size = Vector2i(1920, 1080)


func _check_stonehenge() -> void:
	if not ready_to_walk():
		return
	# 正式启动由 GameSession 按内容目录装剧情目录（发现物名与说明）；走查会话没装，这里照样装上。
	var story: StoryService = StoryCatalog.load_from(main.content_directory, data)
	assert_not_null(story, "剧情目录装得上")
	if story == null:
		return
	session.ctx.services.story = story
	var spec: InfoPanelSpec = WorldText.discovery_card(
		session.ctx, 0, &"fleet.information.discovery"
	)
	var open: Callable = func() -> void: await session.ctx.ui.choose(spec)
	open.call()
	for frame: int in 4:
		await get_tree().process_frame
	var info: InfoWindow = main.ui._table_panel as InfoWindow
	assert_not_null(info, "发现物详情用 InfoWindow")
	if info == null:
		return
	var text: String = info.selected_text.text.strip_edges()
	assert_true(text.contains("环状列石"), "说明是真实正文：%s" % text.left(24))
	assert_true(info.selected_text.is_visible_in_tree(), "说明框可见")
	assert_gt(info.selected_text.size.y, 0.0, "说明有高度")
	var ink: Color = info.selected_text.get_theme_color(&"font_color")
	assert_gt(ink.a, 0.5, "字不透明")
	assert_false(info._frame.is_visible_in_tree(), "表格摘空后不留空框")
	assert_eq(info.selected_text.text, text, "正文前后不带空格，最后一个词不会被挤到单独一行")
	await get_tree().process_frame
	assert_false(info._detail.get_v_scroll_bar().visible, "说明放得下，不用滚动")
	main.ui.submit(Choice.cancel())
	await get_tree().process_frame
