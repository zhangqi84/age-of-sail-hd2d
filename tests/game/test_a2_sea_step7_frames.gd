# 验收：无（A2 海上定稿帧 15、21 实拍后的还原调整：木画框、事件期间收起“菜单”钮、悬停登陆格高亮）
extends GutTest

var _size: Vector2i


func before_each() -> void:
	_size = get_tree().root.size
	get_tree().root.size = Vector2i(1920, 1080)
	UiScale.configure(1.5, 100, Vector2(1920, 1080))
	await get_tree().process_frame


func after_each() -> void:
	get_tree().root.size = _size
	UiScale.configure(1.0, 100)
	await get_tree().process_frame


func _event(type: StringName, payload: Dictionary) -> GameEvent:
	var event: GameEvent = GameEvent.new()
	event.type = type
	event.data = payload
	return event


## 定稿帧 21：插图套棕色木画框（dialog.frame 九宫格），显隐经 picture_toggled 通知 HUD。
func test_event_picture_uses_wood_frame_and_reports_toggle() -> void:
	var overlay: SeaOverlay = SeaOverlay.new()
	overlay.resolver = ArtResolver.new()
	add_child_autofree(overlay)
	watch_signals(overlay)
	overlay.on_event(_event(&"world.sea_event", {"picture_id": "sea_event:kraken"}))
	assert_true(overlay._panel.visible)
	var frame: StyleBox = overlay._panel.get_theme_stylebox(&"panel")
	assert_true(frame is StyleBoxTexture, "木画框切图")
	assert_true(overlay._dim.visible, "插图期间海图压暗")
	assert_signal_emitted_with_parameters(overlay, "picture_toggled", [true])
	overlay.clear_picture()
	assert_signal_emitted_with_parameters(overlay, "picture_toggled", [false])
	assert_false(overlay._dim.visible, "插图收起后不再压暗")


## 事件期间收起“菜单”钮：SeaMenu.quiet 为真时 HUD 排版不再显示它。
func test_quiet_sea_menu_hides_button() -> void:
	var hud: GameHud = GameHud.new()
	add_child_autofree(hud)
	hud.set_phase(GameFlow.Phase.SEA)
	await get_tree().process_frame
	assert_true(hud.sea_menu.button.visible, "前提：海上有“菜单”钮")
	hud.sea_menu.quiet = true
	hud.set_overlay("x")
	assert_false(hud.sea_menu.button.visible)
	hud.sea_menu.quiet = false
	hud.set_overlay("")
	assert_true(hud.sea_menu.button.visible)
	# 插图开关直接改 quiet（不等 HUD 重排）：立即收起，收起插图后恢复原样。
	hud.sea_menu.quiet = true
	assert_false(hud.sea_menu.button.visible, "插图期间立即收起")
	assert_almost_eq(hud.top_bar.modulate.r, SeaMenu.QUIET_TINT, 0.01, "插图期间 HUD 压暗")
	hud.sea_menu.quiet = false
	assert_true(hud.sea_menu.button.visible, "插图收起后恢复")
	assert_eq(hud.top_bar.modulate, Color.WHITE, "插图收起后 HUD 亮度恢复")


## 悬停的登陆格（hot）放大绘制，不报错。
func test_hot_landing_mark_draws() -> void:
	var overlay: Hd2dSeaWayfindingOverlay = Hd2dSeaWayfindingOverlay.new()
	add_child_autofree(overlay)
	overlay.landing = [
		{"point": Vector2(400, 300), "ok": true, "hot": true},
		{"point": Vector2(500, 300), "ok": true, "hot": false},
	]
	overlay.queue_redraw()
	await wait_process_frames(2)
	assert_eq(overlay.landing.size(), 2)


## 定稿帧 21：海上羊皮纸对白框的翻页标记是右下角小实心深色三角，不占正文下面一行；行距加宽。
func test_sea_paper_box_arrow_in_corner() -> void:
	var art: ArtResolver = HdMenuLayout.art
	HdMenuLayout.art = ArtResolver.new()
	var box: GameTextBox = GameTextBox.new()
	box.speed = 0
	add_child_autofree(box)
	box.set_continue_art(HdMenuLayout.art)
	box.at_sea = func() -> bool: return true
	var text: FormattedText = FormattedText.new()
	text.text = "波浪中闪烁着一只巨大的眼睛。\n它突然伸出触手，好像要把我们抓走。"
	box.present(text)
	await wait_process_frames(3)
	assert_true(box._sea_paper())
	assert_eq(box._advance_row.get_parent(), box, "翻页标记挂在框外层，不在正文列里")
	var panel: Rect2 = box.panel_rect()
	var mark: Rect2 = box._continue.get_global_rect()
	assert_true(panel.encloses(mark), "三角在框内")
	var k: float = UiScale.factor / 1.5
	assert_almost_eq(
		mark.get_center().x,
		panel.end.x - (GameTextBox.SEA_ARROW_INSET.x + GameTextBox.SEA_ARROW.x * 0.5) * k,
		2.0,
		"贴右下角"
	)
	assert_almost_eq(mark.size.x, GameTextBox.SEA_ARROW.x * k, 1.0, "小三角")
	assert_false(box._body.get_v_scroll_bar().visible, "两行字放得下，不出滚动条")
	box.at_sea = func() -> bool: return false
	box.dismiss()
	box.present(text)
	await wait_process_frames(3)
	assert_eq(box._advance_row.get_parent(), box._body_column, "港内照旧")
	box.dismiss()
	HdMenuLayout.art = art


## 用户 2026-11-20：插图放画面中央。画框按 HD_TEXT_TOP 常量估对白框上沿（不跟随每页框高，免得翻页时画框跳动），
## 这里用真实对白框核对：两行、三行正文时画框下沿都不压对白框上沿（1920、1280 两档）。
func test_centered_picture_clears_sea_dialog() -> void:
	var art: ArtResolver = HdMenuLayout.art
	HdMenuLayout.art = ArtResolver.new()
	var lines: Array[String] = [
		"波浪中闪烁着一只巨大的眼睛。\n它突然伸出触手，好像要把我们抓走。", "波浪中闪烁着一只巨大的眼睛。\n它突然伸出触手，好像要把我们抓走。\n水手们吓得说不出话来。"
	]
	for view: Vector2i in [Vector2i(1920, 1080), Vector2i(1280, 720)]:
		get_tree().root.size = view
		UiScale.configure(1.5 * view.x / 1920.0, 100, Vector2(view))
		await wait_process_frames(2)
		var overlay: SeaOverlay = SeaOverlay.new()
		overlay.resolver = ArtResolver.new()
		add_child_autofree(overlay)
		overlay.on_event(_event(&"world.sea_event", {"picture_id": "sea_event:kraken"}))
		var picture: Rect2 = Rect2(overlay._panel.position, overlay._panel.size)
		assert_true(overlay._panel.visible, str(view))
		for body: String in lines:
			var box: GameTextBox = GameTextBox.new()
			box.speed = 0
			add_child_autofree(box)
			box.set_continue_art(HdMenuLayout.art)
			box.at_sea = func() -> bool: return true
			var text: FormattedText = FormattedText.new()
			text.text = body
			box.present(text)
			await wait_process_frames(3)
			var panel: Rect2 = box.panel_rect()
			assert_lt(
				picture.end.y,
				panel.position.y,
				"%s %d 行：画框下沿不压对白框 %s %s" % [view, body.count("\n") + 1, picture, panel]
			)
			box.dismiss()
			box.free()
		overlay.free()
	HdMenuLayout.art = art
