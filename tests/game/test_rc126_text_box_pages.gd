# 验收：无（RC-126：1280×720 若昂海战败北叙事一页三行，第三行只露上半截、右侧出竖滚动条，框下半还空着）
# 真实 main 的文字框（HD 通用版式，设施外、黑底叙事同实机）。1280×720、1600×900、1920×1080 × 100/125/150%：
# 三行一页整页显示，不出竖滚动条，框在窗口内；四行一页放得下就整页，放不下按页翻（确认翻到下一页、
# 每页至少三行、整行不露半截），翻完再确认才收起。用户定例：不出竖滚动条。
extends UiWalkTest

const SIZES: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080)]
const PERCENTS: Array[int] = [100, 125, 150]
## 实机 RCW 原文（若昂海战败北叙事）。
const THREE: String = "1530年8月13日\n若昂・法雷尔的舰队海战失利。\n后来，沉船被打捞上来，但没有人再见到若昂・法雷尔。"
const FOUR: String = THREE + "\n他的名字从此只在水手们的传闻里出现。"
## 十二行：框长到上限也放不下，必须按页翻。
const LONG: String = FOUR + "\n五\n六\n七\n八\n九\n十\n十一\n十二"


func test_three_and_four_lines_fit_or_page() -> void:
	if not is_instance_valid(main):
		pending("需要真实内容（NEWKOUKAI2_DATA）")
		return
	var box: GameTextBox = main.text_box
	box.set_layout(&"classic")
	for window: Vector2i in SIZES:
		get_window().size = window
		await get_tree().process_frame
		var viewport: Vector2 = get_viewport().get_visible_rect().size
		for percent: int in PERCENTS:
			await _set_percent(percent)
			for text: String in [THREE, FOUR, LONG]:
				var lines: int = text.count("\n") + 1
				var tag: String = "%dx%d %d%% %d 行" % [window.x, window.y, percent, lines]
				await _check_page(box, viewport, text, tag)
	await _set_percent(100)


## 实机那一屏：GAME_OVER 0x1a 进结局舞台（黑底、深色框），EndingFlow.run 用 ctx.ui.show_text 出败北叙事。
## 走同一入口，1280×720 100%：通用版式、深色框，三行整页、不出竖滚动条，确认后收起。
func test_ending_stage_terminal_text_fits() -> void:
	if not ready_to_walk():
		return
	get_window().size = Vector2i(1280, 720)
	await get_tree().process_frame
	await _set_percent(100)
	session.phase = GameFlow.Phase.ENDING
	main.switch_stage(GameFlow.Phase.ENDING)
	await get_tree().process_frame
	var box: GameTextBox = main.text_box
	var state: GameState = session.ctx.state
	var message: StringName = EndingFlow.TERMINAL_MESSAGES[0x1a]
	var args: Array = EndingFlow.terminal_arguments(state, 0x1a)
	var done: Array[bool] = [false]
	var task: Callable = func() -> void:
		await session.ctx.ui.show_text(TextRef.of(message, args))
		done[0] = true
	task.call()
	for frame: int in 30:
		await get_tree().process_frame
		if box.active:
			break
	assert_true(box.active, "结局舞台出败北叙事")
	var paper: bool = box._sea_paper()
	assert_false(paper, "结局舞台是深色框，不是海上羊皮纸")
	assert_eq(String(box.layout), "classic", "败北叙事走通用版式")
	box.advance()
	for frame: int in 4:
		box.tick(10.0)
		await get_tree().process_frame
	var body: RichTextLabel = box._body
	assert_false(body.get_v_scroll_bar().visible, "不出竖滚动条")
	var total: int = body.get_line_count()
	assert_gte(total, 3, "败北叙事至少三行")
	assert_eq(box._page_rows, total, "一页放下全部 %d 行" % total)
	var font: Font = body.get_theme_font(&"normal_font")
	var line: float = font.get_height(body.get_theme_font_size(&"normal_font_size"))
	var spacing: float = body.get_theme_constant(&"line_separation")
	assert_gte(body.size.y + 0.5, total * line + (total - 1) * spacing, "整行显示，不露半截")
	box.advance()
	for frame: int in 10:
		await get_tree().process_frame
	var closed: bool = done[0]
	assert_true(closed, "确认后叙事结束")


## RC26 实机条件：1920×1080 下出过剧情对白（story_* 版式），设置里把窗口改成 1280×720，
## 再出通用版式三行。字号要等于直接在 720 下的字号（不留剧情版式按 1080 倍率加的 36 号覆盖），
## ▼ 回到通用版式的默认位置，三行一页放下、不出竖滚动条。
func test_story_at_1080_then_window_720_keeps_classic_size() -> void:
	if not ready_to_walk():
		return
	var box: GameTextBox = main.text_box
	get_window().size = Vector2i(1280, 720)
	await _set_percent(100)
	await _settle()
	box.set_layout(&"classic")
	await _show(box, THREE)
	var direct: int = box._body.get_theme_font_size(&"normal_font_size")
	var arrow: int = box._advance_row.size_flags_horizontal
	var row: HBoxContainer = box.portrait.get_parent() as HBoxContainer
	var gap: int = row.get_theme_constant(&"separation")
	box.dismiss()
	get_window().size = Vector2i(1920, 1080)
	await _settle()
	box.set_layout(&"story_narration")
	await _show(box, "里斯本的港口，晨雾还没散。")
	var story_size: int = box._body.get_theme_font_size(&"normal_font_size")
	assert_gt(story_size, direct, "1080 下剧情正文按倍率放大（前提）")
	box.advance()
	await get_tree().process_frame
	box.set_layout(&"classic")
	get_window().size = Vector2i(1280, 720)
	await _settle()
	await _show(box, THREE)
	var body: RichTextLabel = box._body
	assert_false(body.has_theme_font_size_override(&"normal_font_size"), "通用框不留剧情字号覆盖")
	assert_eq(body.get_theme_font_size(&"normal_font_size"), direct, "字号等于直接在 720 下的字号")
	assert_eq(box._advance_row.size_flags_horizontal, arrow, "▼ 回到通用版式的位置")
	assert_false(body.has_theme_font_override(&"normal_font"), "通用框不留剧情正文字体覆盖")
	assert_eq(row.get_theme_constant(&"separation"), gap, "头像列间距回到通用版式")
	assert_false(box.portrait.visible, "通用框不显示剧情头像")
	assert_false(body.get_v_scroll_bar().visible, "不出竖滚动条")
	assert_eq(box._page_rows, body.get_line_count(), "三行一页放下")
	box.dismiss()


func _show(box: GameTextBox, text: String) -> void:
	box.dismiss()
	var page: FormattedText = FormattedText.new()
	page.text = text
	box.append(page)
	box.advance()
	for frame: int in 4:
		box.tick(10.0)
		await get_tree().process_frame


## 窗口尺寸变化后协调器延迟一帧整套重排（同设置面板改尺寸）。
func _settle() -> void:
	for frame: int in 4:
		await get_tree().process_frame


## 走设置面板同一路径改界面倍率（偏好存内存），字号、框样式跟实机一致；直接调 UiScale.configure 字号偏小。
func _set_percent(percent: int) -> void:
	var coordinator: GameUiCoordinator = main.presentation
	var store: AppSettings = AppSettings.new(MemorySaveBackend.new())
	store.save_settings(coordinator.preferences)
	coordinator.settings = store
	var values: Dictionary = coordinator.preferences.duplicate(true)
	values["ui_scale_percent"] = percent
	coordinator._save_preferences(values)
	for frame: int in 3:
		await get_tree().process_frame


func _check_page(box: GameTextBox, viewport: Vector2, text: String, tag: String) -> void:
	box.dismiss()
	var page: FormattedText = FormattedText.new()
	page.text = text
	box.append(page)
	# 打完整页（同玩家先按一次确认快进）。
	box.advance()
	for frame: int in 4:
		box.tick(10.0)
		await get_tree().process_frame
	var body: RichTextLabel = box._body
	var frame: Rect2 = box.panel_rect()
	assert_true(
		Rect2(Vector2.ZERO, viewport).grow(0.5).encloses(frame), "%s：框在窗口内 %s" % [tag, frame]
	)
	assert_false(body.get_v_scroll_bar().visible, "%s：不出竖滚动条" % tag)
	var total: int = body.get_line_count()
	var rows: int = box._page_rows
	assert_gte(rows, mini(total, GameTextBox.MIN_PAGE_ROWS), "%s：一页至少三行（或整页）" % tag)
	# 一页的行都完整：正文区高度容得下 rows 整行。
	var font: Font = body.get_theme_font(&"normal_font")
	var line: float = font.get_height(body.get_theme_font_size(&"normal_font_size"))
	var spacing: float = body.get_theme_constant(&"line_separation")
	assert_gte(body.size.y + 0.5, rows * line + (rows - 1) * spacing, "%s：%d 行整行显示" % [tag, rows])
	assert_lte(
		frame.size.y,
		maxf(viewport.y * GameTextBox.MAX_GROW_SHARE, viewport.y * 0.36) + 1.0,
		"%s：框往上长不超过上限 %s" % [tag, frame]
	)
	var pages: int = ceili(float(total) / float(rows))
	var source_lines: int = text.count("\n") + 1
	if source_lines <= 3 and total <= 4:
		assert_eq(pages, 1, "%s：三行（含一处折行）框长高后一页放得下" % tag)
	if source_lines > 4:
		assert_gt(pages, 1, "%s：放不下按页翻" % tag)
	if pages > 1:
		assert_eq(total % rows, 0, "%s：末页补齐整页" % tag)
	for turn: int in pages - 1:
		box.advance()
		await get_tree().process_frame
		await get_tree().process_frame
		assert_true(box.active, "%s：第 %d 页确认后翻页、不收起" % [tag, turn + 1])
		assert_eq(box._page_top, rows * (turn + 1), "%s：翻到下一页首行" % tag)
		# 滚动真的停在本页首行、没被夹回（夹回时末页会重复上一页的行，RC-126 结局 150% 实拍）。
		var top: float = body.get_line_offset(box._page_top)
		var scroll: float = body.get_v_scroll_bar().value
		assert_almost_eq(scroll, top, 1.0, "%s：第 %d 页从本页首行起" % [tag, turn + 2])
	box.advance()
	await get_tree().process_frame
	assert_false(box.active, "%s：最后一页确认后收起" % tag)


## SUS-001/002：逐字打字未结束时继续三角保持透明（占原位不跳高），打完瞬间亮出；追加文字时重新隐藏直至打完。
func test_continue_indicator_waits_for_typewriter_completion() -> void:
	if not ready_to_walk():
		return
	var box: GameTextBox = main.text_box
	box.speed = 1
	box.set_layout(&"classic")
	var sample: FormattedText = FormattedText.new()
	sample.text = "那我们就承认你作船长。但是，跟西班牙的那帮家伙交手时，你还要加把劲呀。"
	box.present(sample)
	await get_tree().process_frame
	box.tick(0.5)
	assert_true(box._advance_row.visible, "布局保持占位不跳框高")
	assert_eq(box._advance_row.modulate.a, 0.0, "打字未完时不亮续页三角")
	box.tick(2.0)
	assert_eq(box._advance_row.modulate.a, 1.0, "打完后亮出续页三角")
	var more: FormattedText = FormattedText.new()
	more.text = "（如果使用“委任”命令是很方便的）"
	box.append(more)
	assert_eq(box._advance_row.modulate.a, 0.0, "追加新字期间收起续页三角")
	box.tick(2.0)
	assert_eq(box._advance_row.modulate.a, 1.0, "追加字打完后再亮起")
	box.dismiss()
