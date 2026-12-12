# 验收：无（RC-165 用户选方案 B：对白框左上挂黄铜像章，只放当前说话人的脸；右下小立绘去掉）
# 真实内容、HD 皮肤（规格 docs/art/ui-hd2d.md §6.1.1）：酒馆里随机脸、主角、店员轮流说话，像章里的脸与
# 名牌始终是同一个人；设施外文字框（参谋、海上对白）同样挂像章加名牌，地区图仍画在右下框；
# 随机脸是路人酒客（DEC-MODERNIZE），名牌写“酒客”，不退回店员称呼“老板”。
extends UiWalkTest


func test_random_face_speaker_is_named_patron() -> void:
	if not ready_to_walk():
		return
	var patron: String = main.ui.label(TextRef.ui("dialog.random_patron"))
	assert_false(patron.is_empty())
	assert_false(patron.begins_with("ui:"), "经语言包显示，不露键名")
	var face: int = DialogPortrait.random_face(GameRng.new(), &"test.rc165")
	assert_eq(main._dialog_speaker_name(DialogPortrait.Kind.RANDOM, face), patron)
	main.interaction.show_portrait(
		DialogPortrait.Kind.RANDOM, face, DialogPortrait.Slot.LOWER_RIGHT
	)
	var portraits: DialogPortraits = main.interaction.portraits
	assert_eq(portraits.speaker_name(), patron, "说话人是右下的酒客")
	main.interaction.show_portrait(DialogPortrait.Kind.HERO, 0, DialogPortrait.Slot.LOWER_RIGHT)
	assert_eq(portraits.speaker_name(), main._dialog_speaker_name(DialogPortrait.Kind.HERO, 0))
	assert_ne(portraits.speaker_name(), patron)
	portraits.clear()


func test_pub_medallion_follows_speaker() -> void:
	if not ready_to_walk():
		return
	var walker: UiWalker = UiWalker.new(main, get_tree(), &"mouse")
	var port: int = data.id_of(&"original:port:0")
	session.ctx.state.world.current_port_id = port
	var seen: Array[Dictionary] = []
	var policy: Callable = func(_w: UiWalker) -> Dictionary:
		if seen.is_empty():
			seen.append(_speakers())
		return {"op": UiWalker.CANCEL}
	var task: Callable = func() -> void: await FacilityMenuFlow.run(session.ctx, &"pub", port)
	await walker.run(task, policy)
	assert_eq(seen.size(), 1, "进到酒馆根菜单")
	if seen.is_empty():
		return
	var heard: Dictionary = seen[0]
	gut.p("RC-165 像章：%s" % heard)
	var patron: String = main.ui.label(TextRef.ui("dialog.random_patron"))
	var patron_state: Array = heard["patron"]
	var hero: Array = heard["hero"]
	var clerk: Array = heard["clerk"]
	var layout: Array = heard["layout"]
	var hero_name: String = main._dialog_speaker_name(DialogPortrait.Kind.HERO, 0)
	assert_eq(patron_state, [patron, true, false, true], "酒客：名牌酒客、像章是他、不画右下框")
	assert_eq(hero, [hero_name, true, false, true], "主角说话：名牌、像章都是主角，不画右下框")
	var clerk_name: String = clerk[0]
	var clerk_face: bool = clerk[1]
	assert_true(clerk_face, "没有立绘说话人时像章是店员")
	assert_ne(clerk_name, patron)
	var plate: bool = heard["plate"]
	assert_true(plate, "对白框在场时名牌在")
	assert_eq(layout, [true, true, true], "像章压对白框上沿、名牌接在右边、正文让到像章右侧")


func _speakers() -> Dictionary:
	var view: FacilityView = main.ui.facility_view
	var portraits: DialogPortraits = main.interaction.portraits
	var art: ArtResolver = ArtResolver.new(main.content_directory)
	var result: Dictionary = {}
	# 设施里随机脸、主角说话时都印着台词，对白框在场（没台词时名牌与像章跟着框收起）。
	var theme: Theme = Theme.new()
	theme.set_stylebox(&"panel", &"PanelContainer", view.dialogue.get_theme_stylebox(&"panel"))
	view.show_line("……", theme, Color.WHITE)
	view.dialogue.show()
	result["plate"] = view.nameplate.visible
	var face: int = DialogPortrait.random_face(GameRng.new(), &"test.rc165")
	var lower: DialogPortrait.Slot = DialogPortrait.Slot.LOWER_RIGHT
	main.interaction.show_portrait(DialogPortrait.Kind.RANDOM, face, lower)
	result["patron"] = _state(view, portraits, art)
	main.interaction.show_portrait(DialogPortrait.Kind.HERO, 0, lower)
	result["hero"] = _state(view, portraits, art)
	var ring: Rect2 = view.medallion.get_global_rect()
	var box: Rect2 = view.dialogue.get_global_rect()
	var plate: Rect2 = view.nameplate.get_global_rect()
	var margin: float = view.line.get_theme_stylebox(&"normal").get_margin(SIDE_LEFT)
	result["layout"] = [
		ring.position.y < box.position.y and ring.end.y > box.position.y,
		plate.position.x > ring.get_center().x and plate.position.x < ring.end.x,
		is_equal_approx(margin, DialogMedallion.TEXT_LEFT * view._hd_k),
	]
	main.interaction.show_portrait(DialogPortrait.Kind.NONE, -1, lower)
	result["clerk"] = _state(view, portraits, art)
	return result


## [名牌, 像章的脸是不是当前说话人, 右下框画没画, 像章在不在]
func _state(view: FacilityView, portraits: DialogPortraits, art: ArtResolver) -> Array:
	var expected: StringName = view.medallion_portrait()
	var texture: Texture2D = view.medallion.face.texture
	var own: Texture2D = DialogMedallion.face_for(art, expected)
	var same: bool = (
		texture != null
		and own != null
		and texture.get_size() == own.get_size()
		and (expected == portraits.speaker_id() or portraits.speaker_slot() < 0)
	)
	return [
		view.nameplate.text,
		same,
		portraits.is_showing(DialogPortrait.Slot.LOWER_RIGHT),
		view.medallion.visible,
	]


## 设施外文字框：主角说话挂像章与名牌、正文让开像章、不画右下框；地区图仍画右下框、不挂像章。
func test_text_box_medallion_outside_facility() -> void:
	if not ready_to_walk():
		return
	var portraits: DialogPortraits = main.interaction.portraits
	var box: GameTextBox = main.text_box
	box.append(main.ui.format_text(TextRef.ui("dialog.random_patron")))
	var lower: DialogPortrait.Slot = DialogPortrait.Slot.LOWER_RIGHT
	main.interaction.show_portrait(DialogPortrait.Kind.HERO, 0, lower)
	for frame: int in 3:
		await get_tree().process_frame
	assert_true(box.is_panel_visible(), "文字框在场")
	var hero_name: String = main._dialog_speaker_name(DialogPortrait.Kind.HERO, 0)
	assert_true(portraits._medal.visible, "主角说话挂像章")
	var art: ArtResolver = ArtResolver.new(main.content_directory)
	var own: Texture2D = DialogMedallion.face_for(art, portraits.speaker_id())
	assert_not_null(own, "主角有 face_156")
	assert_not_null(portraits._medal.face.texture)
	assert_true(portraits._nameplate.visible, "设施外新加名牌")
	assert_eq(portraits._nameplate.text, hero_name)
	assert_false(portraits.is_showing(lower), "不画右下框")
	var k: float = DialogPortraits.medal_scale(get_viewport().get_visible_rect().size)
	assert_almost_eq(box.left_clear, DialogMedallion.TEXT_LEFT * k, 0.01, "正文让到像章右侧")
	var panel: Rect2 = box.panel_rect()
	var ring: Rect2 = portraits._medal.get_global_rect()
	assert_true(ring.position.y < panel.position.y and ring.end.y > panel.position.y, "压在框上沿")
	main.interaction.show_portrait(DialogPortrait.Kind.REGION, 0, lower)
	await get_tree().process_frame
	assert_false(portraits._medal.visible, "地区图不是人，不挂像章")
	assert_false(portraits._nameplate.visible)
	assert_eq(box.left_clear, 0.0, "正文回到原位")
	portraits.clear()


## 主导 11-02：旁白与结算提示不挂名牌、不出像章（RC-168 截图里“请对方喝了一杯”挂着查理）；下一句开口时回来。
func test_narration_hides_nameplate_and_medallion() -> void:
	if not ready_to_walk():
		return
	var walker: UiWalker = UiWalker.new(main, get_tree(), &"mouse")
	var port: int = data.id_of(&"original:port:0")
	session.ctx.state.world.current_port_id = port
	var seen: Array[Array] = []
	var cleared: Array[float] = []
	var policy: Callable = func(_w: UiWalker) -> Dictionary:
		if seen.is_empty():
			var view: FacilityView = main.ui.facility_view
			var theme: Theme = Theme.new()
			theme.set_stylebox(
				&"panel", &"PanelContainer", view.dialogue.get_theme_stylebox(&"panel")
			)
			view.show_line("……", theme, Color.WHITE)
			view.dialogue.show()
			main.interaction.show_portrait(
				DialogPortrait.Kind.HERO, 0, DialogPortrait.Slot.LOWER_RIGHT
			)
			seen.append([view.nameplate.visible, view.medallion.visible])
			main.interaction._narrate(TextRef.ui("pub.treat_short", [3]))
			seen.append([view.nameplate.visible, view.medallion.visible])
			cleared.append(main.text_box.left_clear)
			main.interaction._narrate(TextRef.ui("dialog.random_patron"))
			seen.append([view.nameplate.visible, view.medallion.visible])
		return {"op": UiWalker.CANCEL}
	var task: Callable = func() -> void: await FacilityMenuFlow.run(session.ctx, &"pub", port)
	await walker.run(task, policy)
	assert_eq(seen, [[true, true], [false, false], [true, true]], "开口挂、旁白收、再开口回来")
	assert_eq(cleared, [0.0], "旁白时文字框正文不再让出像章的位置")
	main.interaction.portraits.clear()


func test_narration_keys_match_variants() -> void:
	assert_true(DialogNarration.is_narration(TextRef.ui("pub.treat_short", [3])))
	assert_false(DialogNarration.is_narration(TextRef.ui("dialog.random_patron")))
	assert_true(DialogNarration.is_narration(TextRef.ui("pub.message", [121, 5])), "募集了N名水手")
	assert_false(DialogNarration.is_narration(TextRef.ui("pub.message", [123])), "船长，一个水手也没募集到")
	assert_true(DialogNarration.is_narration(TextRef.ui("world.message", [431, "x"])), "发现某地")
	var cut: TextRef = TextRef.of(&"dos-zh:MESSAGE.DAT:byte:000031A3")
	assert_true(DialogNarration.is_narration(TextRef.ui("world.join2", ["x", cut])), "航路中断是形势读数")
	var none: TextRef = TextRef.of(&"dos-zh:MESSAGE.DAT:byte:00003192")
	assert_false(DialogNarration.is_narration(TextRef.ui("world.join2", ["x", none])), "国王说没有港口")
	assert_false(DialogNarration.is_narration(null))


## 用户 11-02：设施外文字框按行数收高度、贴住下沿；左侧有 HUD 栏时从栏右侧开始（海上曾压住状态栏）。
func test_text_box_fits_rows_and_clears_left_bar() -> void:
	if not ready_to_walk():
		return
	var box: GameTextBox = main.text_box
	var viewport: Vector2 = get_viewport().get_visible_rect().size
	var bar: Rect2 = Rect2(
		Vector2(12, 0) * viewport.x / 1920.0, Vector2(266, 1080) * viewport.x / 1920.0
	)
	var keep: Callable = box.reserved_rects
	box.reserved_rects = func() -> Array[Rect2]: return [bar]
	box.dismiss()
	box.append(main.ui.format_text(TextRef.ui("dialog.random_patron")))
	await get_tree().process_frame
	var short: Rect2 = box.panel_rect()
	assert_almost_eq(short.end.y, viewport.y - UiScale.px(16), 1.0, "贴住原来的下沿")
	assert_lt(short.size.y, viewport.y * 0.25, "一行字不再撑满原来的大框")
	assert_gt(short.position.x, bar.end.x, "从左侧栏右边开始")
	box.dismiss()
	var page: FormattedText = FormattedText.new()
	page.text = "一\n二\n三\n四\n五"
	box.append(page)
	await get_tree().process_frame
	var tall: Rect2 = box.panel_rect()
	assert_gt(tall.size.y, short.size.y, "五行比一行高")
	assert_almost_eq(tall.end.y, short.end.y, 1.0)
	box.reserved_rects = func() -> Array[Rect2]: return []
	box.dismiss()
	box.append(main.ui.format_text(TextRef.ui("dialog.random_patron")))
	await get_tree().process_frame
	assert_almost_eq(box.panel_rect().position.x, UiScale.px(16), 1.0, "没有左侧栏时回到原位")
	box.reserved_rects = keep
	box.dismiss()


func test_fit_rows_counts_lines_and_wraps() -> void:
	var font: Font = ThemeDB.fallback_font
	var page: FormattedText = FormattedText.new()
	page.text = "a"
	assert_eq(TextBoxFit.rows(page, font, 16, 400.0), TextBoxFit.MIN_ROWS, "至少两行")
	page.text = "a\nb\nc\nd"
	assert_eq(TextBoxFit.rows(page, font, 16, 400.0), 4)
	page.text = "x".repeat(200)
	assert_gt(TextBoxFit.rows(page, font, 16, 100.0), 4, "长行按宽度折行")
	var position: TextControl = TextControl.new()
	position.kind = TextControl.Kind.POSITION
	page.controls.append(position)
	assert_eq(TextBoxFit.rows(page, font, 16, 400.0), -1, "按行列定位时不收")
