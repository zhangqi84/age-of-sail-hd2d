# 验收：无（RC-127：交易所行情表在设施对话框里只露两行半，第三行被裁）
# 设施对话区里的正文区按整行高度显示：放不下的内容靠滚动/翻看，不露半行字。
extends GutTest

const TABLE: String = "香料（行情99）\n商品　售价　收购价\n丁香　138　120\n肉豆蔻　150　131\n胡椒　96　84\n肉桂　110　96"


func _line_height(box: GameTextBox) -> float:
	var font: Font = box._body.get_theme_font(&"normal_font")
	var font_size: int = box._body.get_theme_font_size(&"normal_font_size")
	return font.get_height(font_size) + box._body.get_theme_constant(&"line_separation")


func test_facility_dialogue_body_shows_whole_lines() -> void:
	var theme: Theme = Theme.new()
	theme.default_font = FontResolver.new().resolve(&"zh_Hans")
	UiSkin.apply(theme, ArtResolver.new())
	for area: Rect2 in [
		Rect2(380, 880, 1100, 190), Rect2(254, 586, 734, 127), Rect2(30, 450, 1200, 230)
	]:
		for size: int in [20, 24, 30]:
			var box: GameTextBox = GameTextBox.new()
			add_child_autofree(box)
			var facility: Theme = UiSkin.facility_theme(theme).duplicate() as Theme
			facility.default_font_size = size
			box._panel.theme = facility
			box.presentation_area = area
			box.speed = 0
			var message: FormattedText = FormattedText.new()
			message.text = TABLE
			box.append(message)
			await wait_process_frames(5)
			var body: RichTextLabel = box._body
			var why: String = "%s 字号 %d" % [area, size]
			assert_true(
				box._panel.get_global_rect().grow(0.5).encloses(body.get_global_rect()),
				"%s：正文区在框内" % why
			)
			if body.get_content_height() <= body.size.y + 0.5:
				continue
			var rows: float = body.size.y / _line_height(box)
			assert_almost_eq(rows, roundf(rows), 0.08, "%s：正文区 %.2f 行，露出半行" % [why, rows])
			assert_gte(rows, 0.92, "%s：至少一整行" % why)
			box.queue_free()
			await get_tree().process_frame
