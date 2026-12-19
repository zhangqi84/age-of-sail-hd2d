# 验收：无（交付门槛实拍 11-23 结局三处“改”：结-08 历史滚动字幕列硬边、结-12 跳过确认卡按钮挤）
# 结-12：钮原来被 touch_minimum 覆盖成 44pt，只包住文字；现在按设计 240×62（1920）取大，文字不贴边。
# 结-08：字幕列暗底原来是硬边矩形，插画上看得出竖条；现在两侧渐隐，边缘完全透明。
# 用户 11-23 定：结-09“终”时遮幅收起、海图铺满；末帧标志下加一行献词；
# 主导 11-23 裁定：片尾不说“下一页”，许可一句改指标题画面“设置 ▸ 帮助 ▸ 许可证”。
extends GutTest

const ENDING_SCENE: PackedScene = preload("res://game/scenes/hd2d/ending.tscn")

var window_size: Vector2i


func before_each() -> void:
	GameInputActions.register()
	window_size = get_window().size


func after_each() -> void:
	get_window().size = window_size
	await get_tree().process_frame


func _open(size: Vector2i, allow_all: bool) -> EndingSkipPrompt:
	get_window().size = size
	await get_tree().process_frame
	var prompt: EndingSkipPrompt = EndingSkipPrompt.new()
	add_child_autofree(prompt)
	var text: TextService = TextService.load_from("res://content/text")
	var labels: Callable = func(ref: TextRef) -> String: return text.plain(ref)
	prompt.open(null, labels, allow_all, {}, &"mouse")
	await get_tree().process_frame
	await get_tree().process_frame
	return prompt


func test_skip_buttons_keep_design_width_and_padding() -> void:
	for size: Vector2i in [Vector2i(1920, 1080), Vector2i(1280, 720)]:
		for allow_all: bool in [false, true]:
			var prompt: EndingSkipPrompt = await _open(size, allow_all)
			var k: float = minf(size.x / 1920.0, size.y / 1080.0)
			var what: String = "%s 跳过全部=%s" % [size, allow_all]
			assert_eq(prompt.buttons.size(), 3 if allow_all else 2, what)
			for button: Button in prompt.buttons:
				assert_gte(button.size.x, EndingSkipPrompt.BUTTON.x * k - 0.5, "钮宽不小于设计值：" + what)
				assert_gte(button.size.y, EndingSkipPrompt.BUTTON.y * k - 0.5, "钮高不小于设计值：" + what)
				var font: Font = button.get_theme_font(&"font")
				var font_size: int = button.get_theme_font_size(&"font_size")
				assert_false(button.text.begins_with("ui:"), "用真实文案：" + button.text)
				var text_width: float = font.get_string_size(button.text, 0, -1, font_size).x
				assert_gt(button.size.x - text_width, 24.0 * k, "文字两侧留白：" + what)
			prompt.close()


func test_history_column_has_soft_edges() -> void:
	var texture: GradientTexture2D = EndingCredits.column_texture(0.2) as GradientTexture2D
	assert_not_null(texture)
	if texture == null:
		return
	var gradient: Gradient = texture.gradient
	assert_almost_eq(gradient.sample(0.0).a, 0.0, 0.001, "左缘完全透明")
	assert_almost_eq(gradient.sample(1.0).a, 0.0, 0.001, "右缘完全透明")
	assert_almost_eq(gradient.sample(0.5).a, EndingCredits.COLUMN_ALPHA, 0.001, "中段照旧压暗")
	assert_lt(gradient.sample(0.1).a, EndingCredits.COLUMN_ALPHA, "两侧渐隐")
	var credits: EndingCredits = EndingCredits.new()
	add_child_autofree(credits)
	credits.place(Rect2(0, 0, 1920, 840), 1.0, 1.0)
	var column: TextureRect = credits.get_node(^"Column") as TextureRect
	assert_not_null(column)
	if column != null:
		assert_eq(column.size.x, 1920.0, "1920 下暗底铺满整幅，两侧渐隐到画面边缘")


func test_skip_card_width_and_padding_follow_mockup() -> void:
	# 定稿：两钮卡宽 636、三钮 896；钮下面不再垫空隔，下留白只剩框体边距。
	for allow_all: bool in [false, true]:
		var prompt: EndingSkipPrompt = await _open(Vector2i(1920, 1080), allow_all)
		var panel: PanelContainer = prompt.find_child("EndingSkipPrompt", true, false)
		assert_not_null(panel)
		if panel == null:
			return
		var want: float = EndingSkipPrompt.WIDTH if allow_all else EndingSkipPrompt.WIDTH_TWO
		assert_almost_eq(panel.size.x, want, 0.5, "卡宽：跳过全部=%s" % allow_all)
		var body: VBoxContainer = panel.get_child(0) as VBoxContainer
		var last: Node = body.get_child(body.get_child_count() - 1)
		assert_true(last is HBoxContainer, "钮行是最后一行，下面没有空隔")
		var button: Button = prompt.buttons[0]
		var top: float = button.global_position.y - panel.global_position.y
		var bottom: float = panel.size.y - top - button.size.y
		assert_lt(bottom, 1.0, "无框体时钮下沿贴卡底")
		prompt.close()


func _view() -> EndingView:
	var scene: Node2D = ENDING_SCENE.instantiate()
	add_child_autofree(scene)
	return scene.get_node("View")


func test_fin_retracts_letterbox_to_full_screen() -> void:
	get_window().size = Vector2i(1920, 1080)
	await get_tree().process_frame
	var view: EndingView = _view()
	view.time_scale = 1.0
	view._root.show()
	view._set_bars(true)
	await get_tree().process_frame
	var full: Vector2 = view._root.size
	var bar: float = roundf(full.y * EndingView.BAR / 1080.0)
	assert_eq(view._band().position.y, bar, "历史滚动时遮幅在")
	view._fade(view, "_bar_open", 0.0, EndingView.FADE_SECONDS * 2.0)
	# 按游戏时间走到补间约 20% 处采样，避免快机器无头 20 帧仅过几毫秒、四舍五入后高度仍等于 bar。
	var mid_budget: GameTimeBudget = GameTimeBudget.new(EndingView.FADE_SECONDS * 0.4)
	while mid_budget.left():
		await get_tree().process_frame
		mid_budget.spend(view)
	assert_between(view._bar_open, 0.01, 0.99, "遮幅在收起途中")
	assert_lt(view._bars[0].size.y, bar, "上遮幅变矮")
	view._finish_tweens()
	assert_eq(view._bars[0].size.y, 0.0, "上遮幅收尽")
	assert_eq(view._band(), Rect2(Vector2.ZERO, full), "插画区铺满整屏")
	view._set_bars(true)
	assert_eq(view._band().position.y, bar, "下一段再开遮幅时恢复全开")


func test_fin_segment_retracts_bars_in_play() -> void:
	# 播放流程里“终”这一段确实收遮幅：源码里 FIN 段调用了收起补间。
	var source: String = (load("res://game/views/common/ending_view.gd") as GDScript).source_code
	var fin: int = source.find("EndingCutscenePlan.SEGMENT_FIN:")
	var credits: int = source.find("EndingCutscenePlan.SEGMENT_CREDITS:", fin)
	assert_gt(fin, 0)
	assert_true('"_bar_open", 0.0' in source.substr(fin, credits - fin), "FIN 段收起遮幅")


func test_logo_line_sits_under_logo() -> void:
	for size: Vector2i in [Vector2i(1920, 1080), Vector2i(1280, 720)]:
		get_window().size = size
		await get_tree().process_frame
		var view: EndingView = _view()
		view._layout()
		var unit: float = view._root.size.y / 1080.0
		var line: Label = view._logo.line
		assert_eq(line.name, &"EndLogoLine")
		var logo: TextureRect = view._logo.logo
		var below: float = logo.position.y + logo.size.y
		assert_almost_eq(line.position.y, below + EndingEndFrame.LINE_GAP * unit, 1.0, str(size))
		assert_lt(line.position.y + line.size.y, view._root.size.y * 0.75, "在回标题提示之上")
		assert_eq(
			line.get_theme_font_size(&"font_size"),
			TextFit.font_size(EndingEndFrame.LINE_SIZE, unit),
			str(size)
		)


func test_credits_point_licenses_to_title_screen() -> void:
	for locale: StringName in [&"zh_Hans", &"zh_Hant"]:
		var text: TextService = TextService.load_from("res://content/text")
		text.set_locale(locale)
		var labels: Callable = func(ref: TextRef) -> String: return text.plain(ref)
		var blocks: Array[Dictionary] = EndingCredits.credit_blocks(labels)
		var licenses: String = text.plain(TextRef.ui("ending.credits.licenses"))
		assert_false(licenses.begins_with("ui:"), "%s 许可一句有文案" % locale)
		var found: bool = false
		for block: Dictionary in blocks:
			var line: String = block.get("text", "")
			assert_false("下一页" in line or "下一頁" in line, "%s 片尾不说下一页：%s" % [locale, line])
			found = found or line == licenses
		assert_true(found, "%s 名单里有许可指向" % locale)
		var last: Dictionary = blocks.back()
		var kind: StringName = last.get("kind", &"")
		assert_eq(kind, &"dedication", "%s 末尾致敬语保留" % locale)
		var logo_line: String = text.plain(TextRef.ui("ending.credits.logo_line"))
		assert_false(logo_line.begins_with("ui:"), "%s 末帧献词有文案" % locale)


func test_full_screen_uses_16_9_picture_not_wide() -> void:
	# 结-09 满屏时换回 16:9 原图：宽幅版（_83）铺满 16:9 会放大约 1.33 倍、裁掉图框。
	var art: ArtResolver = ArtResolver.new()
	var picture: TextureRect = TextureRect.new()
	add_child_autofree(picture)
	var wide: Texture2D = EndingArt.scene(art, &"ending:d_bg", picture)
	var full: Texture2D = EndingArt.scene(art, &"ending:d_bg", picture, false)
	assert_not_null(wide)
	assert_not_null(full)
	if wide == null or full == null:
		return
	assert_gt(wide.get_size().aspect(), 2.5, "有遮幅时用 8:3 宽幅版")
	assert_almost_eq(full.get_size().aspect(), 16.0 / 9.0, 0.01, "满屏用 16:9 原图")


func test_credits_fade_pictures_to_black() -> void:
	# 结-10：名单开始时“终”的 16:9 海图在 FADE_SECONDS 内淡尽，名单全程纯黑底；快进时立即为黑。
	for fast: bool in [false, true]:
		var view: EndingView = _view()
		view.set_label_resolver(func(ref: TextRef) -> String: return String(ref.id))
		view.time_scale = 1.0
		view.fast_forward = fast
		view._root.show()
		view._show_scene(&"", EndingCutscenePlan.CAMERA_HOLD, false)
		view._finish_tweens()
		var shown: TextureRect = view._pictures[view._front]
		assert_eq(shown.modulate.a, 1.0, "“终”的海图在")
		view._play_credits()
		if not fast:
			await get_tree().create_timer(EndingView.FADE_SECONDS + 0.2).timeout
		for picture: TextureRect in view._pictures:
			assert_eq(picture.modulate.a, 0.0, "名单底下插画淡尽：快进=%s" % fast)
		assert_eq(view._shade.color.a, 0.0, "压暗层也撤掉，底是纯黑")
		view.leave()


func test_credits_scroll_terminates_despite_float32_rounding() -> void:
	# RCW-0261 回归：840 * 0.78 = 655.2（减常见名单高度后）在 32 位 Vector2.y 中向上舍入大于 64 位 finish；
	# _scroll 必须用 64 位局部浮点推进，保证自然滚到末尾献词后立即结束而不陷入死循环。
	get_window().size = Vector2i(1920, 1080)
	await get_tree().process_frame
	var view: EndingView = _view()
	view.set_label_resolver(func(ref: TextRef) -> String: return String(ref.id))
	view._set_bars(true)
	view._root.show()
	view.auto_advance = false
	view.fast_forward = false
	view.time_scale = 0.001
	var block: Control = Control.new()
	block.custom_minimum_size = Vector2(100, 1400)
	view._credits.body.add_child(block)
	var finish: float = view._band().size.y * 0.78 - view._credits.content_height()
	assert_gt(Vector2(0, finish).y, finish, "前置：32 位 Vector2.y 向上舍入大于 64 位 finish")
	var finished: Array[bool] = [false]
	var runner: Callable = func() -> void:
		await view._scroll(Callable(), true)
		finished[0] = true
	runner.call()
	for _frame: int in 240:
		if finished[0]:
			break
		await get_tree().process_frame
	assert_true(finished[0], "自然滚动抵达 finish 后正常结束，不因 32/64 位舍入卡死")
	assert_false(view._scrolling, "滚动标志已复位")
	view.leave()
