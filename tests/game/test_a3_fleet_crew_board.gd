# 验收：无（A3 ⑩ 舰队人事·水手编组一屏，定稿帧 18，界面新增；作答仍是船 uid 与人数）
extends GutTest

var host: GameUi
var art: ArtResolver
var window_size: Vector2i


func before_each() -> void:
	GameInputActions.register()
	window_size = get_window().size
	get_window().size = Vector2i(1280, 720)
	UiScale.configure(1.0, 100, Vector2(1280, 720))
	art = HdMenuLayout.art
	HdMenuLayout.art = ArtResolver.new()
	host = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")


func after_each() -> void:
	if host.active:
		host.release_for_quit()
	HdMenuLayout.art = art
	get_window().size = window_size
	await get_tree().process_frame


func _ships() -> FleetPanelSpec:
	var options: Array[MenuOption] = []
	var rows: Array[Dictionary] = []
	var crews: Array[Array] = [[42, 60], [45, 52], [18, 30]]
	for index: int in crews.size():
		var uid: int = 2000 + index
		var label: TextRef = TextRef.ui(
			"fleet.crew.ship_count",
			[TextRef.ui("fleet.ship", ["船%d" % uid]), crews[index][0], crews[index][1]]
		)
		options.append(MenuOption.make(uid, label))
		rows.append({"ship_type": 1, "crew": crews[index][0], "capacity": crews[index][1]})
	var spec: FleetPanelSpec = FleetPanelSpec.make_panel(
		&"fleet.crew.ship", options, FleetPanelSpec.CREW, rows
	)
	spec.title = TextRef.ui("fleet.crew.pool", [24])
	spec.pool = 24
	return spec


func _board() -> FleetCrewBoard:
	return A3Screens.of(host).fleet_crew


func test_pick_ship_then_adjust_in_place_and_done_commits_then_leaves() -> void:
	var answers: Array[Choice] = []
	var ask: Callable = func(menu: MenuSpec) -> void: answers.append(await host.choose(menu))
	ask.call(_ships())
	await wait_process_frames(2)
	var board: FleetCrewBoard = _board()
	assert_true(board.visible, "水手编组一屏接管选船")
	assert_true(FleetPanelShell.open, "面板在场：港内压暗街景、收起门牌提示（同确认卡）")
	assert_eq(board.cards().size(), 3)
	var note: Label = board.shell.find_child("Note", true, false) as Label
	assert_string_contains(note.text, "24", "页脚写待分配人数")
	board._pick(1)
	await wait_process_frames(2)
	assert_eq(answers.size(), 1)
	assert_eq(answers[0].value, 2001, "选船作答是船 uid")
	assert_true(board.visible, "选了船留在画面上等人数")
	assert_true(board.wants_number())
	var number: FleetNumberSpec = A3Screens.of(host).number_spec(
		TextRef.ui("fleet.crew.count"), 0, 52
	)
	assert_not_null(number, "人数题改由本屏就地作答")
	ask.call(number)
	await wait_process_frames(2)
	var zero: InputEventKey = InputEventKey.new()
	zero.keycode = KEY_0
	zero.unicode = 48
	zero.pressed = true
	get_viewport().push_input(zero)
	await wait_process_frames(2)
	assert_true(host.active, "数字 0 不触发取消")
	assert_eq(board.value(), 45, "滑条从这条船现有人数起")
	board._step(1)
	assert_eq(board.value(), 46)
	assert_eq(board.pool_now(), 23, "待分配按滑条预算")
	board._step(10)
	assert_eq(board.value(), 52, "不超过上限")
	board._done()
	await wait_process_frames(2)
	assert_eq(answers.size(), 2)
	assert_eq(answers[1].value, 52, "点“完成”先交人数")
	ask.call(_ships())
	await wait_process_frames(3)
	assert_eq(answers.size(), 3)
	assert_true(answers[2].cancelled, "交完人数接着退出（取消选船，规则层照旧问解散）")
	assert_false(FleetPanelShell.open, "面板收起")


func test_stepping_on_ship_list_picks_focused_ship_and_carries_value() -> void:
	var answers: Array[Choice] = []
	var ask: Callable = func(menu: MenuSpec) -> void: answers.append(await host.choose(menu))
	ask.call(_ships())
	await wait_process_frames(2)
	var board: FleetCrewBoard = _board()
	board._set_focus(2)
	board._step(-1)
	await wait_process_frames(2)
	assert_eq(answers[0].value, 2002, "在选船题上点圆钮先选焦点这条船")
	ask.call(A3Screens.of(host).number_spec(TextRef.ui("fleet.crew.count"), 0, 30))
	await wait_process_frames(2)
	assert_eq(board.value(), 17, "人数题来了用调过的数")


func test_body_text_not_below_19px_at_1280() -> void:
	var ask: Callable = func(menu: MenuSpec) -> void: await host.choose(menu)
	ask.call(_ships())
	await wait_process_frames(2)
	var board: FleetCrewBoard = _board()
	for label: Label in board.find_children("*", "Label", true, false):
		if label.text.is_empty():
			continue
		assert_gte(label.get_theme_font_size(&"font_size"), 19, "1280 档正文不小于 19 号：%s" % label.text)


func test_selected_card_is_gold_without_triangle() -> void:
	var ask: Callable = func(menu: MenuSpec) -> void: await host.choose(menu)
	ask.call(_ships())
	await wait_process_frames(2)
	var board: FleetCrewBoard = _board()
	board._set_focus(1)
	var picked: StyleBox = board.cards()[1].get_theme_stylebox(&"normal")
	var plain: StyleBox = board.cards()[0].get_theme_stylebox(&"normal")
	assert_true(picked is StyleBoxFlat, "选中只用金底（不用带三角的列表行切图）")
	assert_eq((picked as StyleBoxFlat).bg_color, FleetPanelShell.PICKED_FILL)
	assert_eq((plain as StyleBoxFlat).bg_color, FleetPanelShell.CARD_FILL)


func test_slider_is_light_groove_and_pool_note_has_crew_icon() -> void:
	var ask: Callable = func(menu: MenuSpec) -> void: await host.choose(menu)
	ask.call(_ships())
	await wait_process_frames(2)
	var board: FleetCrewBoard = _board()
	board._set_focus(1)
	await wait_process_frames(1)
	var sliders: Array[Node] = board.shell.find_children("*", "HSlider", true, false)
	assert_eq(sliders.size(), 1, "右栏一条滑条")
	if sliders.is_empty():
		return
	var slider: HSlider = sliders[0] as HSlider
	var groove: StyleBox = slider.get_theme_stylebox(&"slider")
	assert_true(groove is StyleBoxFlat, "定稿帧 18：浅纸色细槽，不用数量框 A 的深木槽切图")
	assert_eq((groove as StyleBoxFlat).bg_color, FleetPanelShell.BAR_BACK)
	var icon: TextureRect = board.shell.find_child("NoteIcon", true, false) as TextureRect
	assert_not_null(icon)
	if HdWidgets.has_cut(HdMenuLayout.art, "icon.status.crew"):
		assert_true(icon.visible, "水手池前有水手图标")
		var note: Label = board.shell.find_child("Note", true, false) as Label
		assert_gt(note.position.x, icon.position.x + icon.size.x - 1.0, "文字让出图标位")


func test_shell_has_frame_divider_inset_and_riveted_done() -> void:
	var ask: Callable = func(menu: MenuSpec) -> void: await host.choose(menu)
	ask.call(_ships())
	await wait_process_frames(2)
	var board: FleetCrewBoard = _board()
	var panel: PanelContainer = board.shell.find_child("FleetPanel", true, false) as PanelContainer
	var cut: bool = FleetPanelShell.has_panel_cut(HdMenuLayout.art)
	if cut or HdWidgets.has_cut(HdMenuLayout.art, "parchment.panel"):
		assert_true(
			panel.get_theme_stylebox(&"panel") is StyleBoxTexture,
			"面板用切图（fleet.panel.title_footer，缺图退回 parchment.panel）"
		)
	assert_eq(board.shell.find_child("TitleRule", true, false) == null, cut, "切图自带标题线时不画第二遍")
	assert_eq(board.shell.find_child("FootRule", true, false) == null, cut, "切图自带页脚线时不画第二遍")
	var heading: Label = board.shell.find_child("Heading", true, false) as Label
	var thin: FontVariation = heading.get_theme_font(&"font") as FontVariation
	assert_not_null(thin, "正文改细一档")
	assert_lt(thin.variation_embolden, 0.0)
	assert_not_null(board.shell.find_child("Divider", true, false), "两栏之间有竖分隔线")
	var detail: PanelContainer = board.shell.find_child("Detail", true, false) as PanelContainer
	var inset: StyleBoxFlat = detail.get_theme_stylebox(&"panel") as StyleBoxFlat
	assert_eq(inset.bg_color, FleetPanelShell.INSET_FILL, "右栏是有细边的浅色内栏")
	assert_gt(inset.border_width_left, 0)
	if HdWidgets.has_cut(HdMenuLayout.art, "fleet.primary.normal"):
		var plate: StyleBox = board.shell.done_button().get_theme_stylebox(&"normal")
		assert_true(plate is StyleBoxTexture, "“完成”用亮金铆钉牌切图（主导 11-20 定 B）")
		var texture: StyleBoxTexture = plate as StyleBoxTexture
		assert_eq(
			texture.axis_stretch_horizontal,
			StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH,
			"整张拉伸，不平铺成几块"
		)
	var panel_rect: Rect2 = panel.get_global_rect()
	var done_rect: Rect2 = board.shell.done_button().get_global_rect()
	assert_true(panel_rect.encloses(done_rect), "“完成”收在面板内，不压下边缘")


func test_detail_uses_full_lineart_and_cards_use_small() -> void:
	ShipArt.overrides[1] = PlaceholderTexture2D.new()
	ShipArt.small_overrides[1] = PlaceholderTexture2D.new()
	var ask: Callable = func(menu: MenuSpec) -> void: await host.choose(menu)
	ask.call(_ships())
	await wait_process_frames(2)
	var board: FleetCrewBoard = _board()
	board._set_focus(1)
	await wait_process_frames(1)
	var big: TextureRect = board.shell.find_child("BigShip", true, false) as TextureRect
	assert_eq(big.texture, ShipArt.overrides[1], "右栏大图用 :lineart")
	assert_true(big.flip_h, "定稿帧船头朝右，线稿船头朝左，翻转")
	var small: TextureRect = board.cards()[0].find_child("Ship", true, false) as TextureRect
	assert_eq(small.texture, ShipArt.small_overrides[1], "船卡用 :lineart_small")
	ShipArt.overrides.clear()
	ShipArt.small_overrides.clear()


# RC-420：按下船卡与松开之间来了界面倍率通知（倍率也变了），这次点击照样作答。
func test_rc420_ship_card_click_survives_scale_announce() -> void:
	var answers: Array[Choice] = []
	var ask: Callable = func(menu: MenuSpec) -> void: answers.append(await host.choose(menu))
	ask.call(_ships())
	await wait_process_frames(2)
	await ScaleClick.press_through_announce(self, _board().cards()[1], 125)
	await wait_process_frames(2)
	assert_eq(answers.size(), 1, "按着时来的倍率通知不吞点击")
	if not answers.is_empty():
		assert_eq(answers[0].value, 2001)
