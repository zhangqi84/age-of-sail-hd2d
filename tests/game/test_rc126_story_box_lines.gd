# 验收：无（RC-126：HD 剧情对话框在 1282×686 小窗口下正文区只有约 2.7 行高，一页 3 行时第 3 行露半截）
# HD 剧情版式下正文区至少放下 3 整行，并且是整行高度（不露半行）；框不超出窗口，大窗口仍贴下边。
extends GutTest

const PAGE: String = "第一行剧情对白\n第二行剧情对白\n第三行剧情对白\n第四行剧情对白"

var original_size: Vector2i


func before_each() -> void:
	original_size = get_window().size


func after_each() -> void:
	get_window().size = original_size
	UiScale.configure(1.0, 100, Vector2(original_size))


func _line_height(box: GameTextBox) -> float:
	var font: Font = box._body.get_theme_font(&"normal_font")
	var font_size: int = box._body.get_theme_font_size(&"normal_font_size")
	return font.get_height(font_size) + box._body.get_theme_constant(&"line_separation")


func test_story_box_body_holds_three_whole_lines() -> void:
	var theme: Theme = Theme.new()
	theme.default_font = FontResolver.new().resolve(&"zh_Hans")
	UiSkin.apply(theme, ArtResolver.new())
	for window: Vector2i in [
		Vector2i(1282, 686), Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080)
	]:
		for percent: int in [100, 125]:
			for face: bool in [true, false]:
				get_window().size = window
				await get_tree().process_frame
				var viewport: Vector2 = get_viewport().get_visible_rect().size
				UiScale.configure(1.0, percent, viewport)
				var box: GameTextBox = GameTextBox.new()
				add_child_autofree(box)
				box._panel.theme = theme
				box.speed = 0
				box.set_layout(&"story_dialog")
				box.set_speaker("马修", PlaceholderTexture2D.new() if face else null)
				var message: FormattedText = FormattedText.new()
				message.text = PAGE
				box.append(message)
				await wait_process_frames(5)
				var body: RichTextLabel = box._body
				var why: String = "%s %d%% 头像=%s" % [viewport, percent, face]
				var rows: float = body.size.y / _line_height(box)
				assert_gte(rows, 2.92, "%s：正文区 %.2f 行，至少 3 整行" % [why, rows])
				assert_almost_eq(rows, roundf(rows), 0.08, "%s：正文区 %.2f 行，露出半行" % [why, rows])
				var panel: Rect2 = box._panel.get_global_rect()
				assert_true(
					Rect2(Vector2.ZERO, viewport).grow(0.5).encloses(panel),
					"%s：对话框 %s 在窗口内" % [why, panel]
				)
				assert_true(panel.grow(0.5).encloses(body.get_global_rect()), "%s：正文在框内" % why)
				box.queue_free()
				await get_tree().process_frame


## A4 结-04：结局对白挂 story_parchment 时正文改深墨；换回非剧情版式（结局字幕）时还原原来的常态色。
func test_a4_parchment_ink_restored_after_story() -> void:
	var saved_art: ArtResolver = HdMenuLayout.art
	HdMenuLayout.art = ArtResolver.new()
	var theme: Theme = Theme.new()
	theme.default_font = FontResolver.new().resolve(&"zh_Hans")
	UiSkin.apply(theme, ArtResolver.new())
	var box: GameTextBox = GameTextBox.new()
	add_child_autofree(box)
	box._panel.theme = theme
	var before: Color = box.normal_ink
	box.set_meta(&"story_parchment", true)
	box.set_layout(&"story_ending")
	box.set_speaker("法雷尔公爵", null)
	await wait_process_frames(3)
	assert_eq(box.normal_ink, ParchmentSkin.INK, "羊皮纸框正文深墨")
	box.remove_meta(&"story_parchment")
	box.set_layout(&"ending_caption")
	await wait_process_frames(3)
	assert_eq(box.normal_ink, before, "回到字幕还原常态色")
	HdMenuLayout.art = saved_art
