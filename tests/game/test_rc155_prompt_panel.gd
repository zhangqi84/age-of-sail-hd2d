# 验收：无（RC-155/156：招募分配水手、买船造船要先画原版船只面板，再输入人数或问确认）
# 附带面板是独立小窗：attach 时立即画出，中间念介绍（文字框）时也留着；紧接着的确认或数量输入作答后收起。
# 数量输入带面板时不画问句，确认照常画问句；面板不可聚焦；先来别的菜单时面板作废。
extends GutTest

var _hosts: Array[GameUi] = []


func after_each() -> void:
	PromptPanel.close()
	for host: GameUi in _hosts:
		if is_instance_valid(host):
			host.free()
	_hosts.clear()


func _host() -> GameUi:
	var host: GameUi = GameUi.new()
	_hosts.append(host)
	add_child(host)
	var local_theme: Theme = Theme.new()
	local_theme.default_font = FontResolver.new().resolve(&"zh_Hans")
	UiSkin.apply(local_theme, ArtResolver.new())
	host._root.theme = local_theme
	host.text_service = TextService.load_from("res://content/text")
	return host


func _spec() -> InfoPanelSpec:
	var spec: InfoPanelSpec = InfoPanelSpec.new()
	spec.id = &"pub.crew.panel"
	spec.fields.append({"value": TextRef.ui("common.confirm")})
	spec.fields.append(
		InformationText.labeled(&"crew", TextRef.ui("common.yes"), TextRef.ui("common.no"))
	)
	return spec


func _shown() -> bool:
	return is_instance_valid(PromptPanel.current) and PromptPanel.current.is_visible_in_tree()


func test_panel_shows_at_once_and_closes_after_number_answer() -> void:
	# 无头默认视口只有 64×64，放不下输入窗与面板；按桌面整屏摆放检查不重叠。
	var saved_size: Vector2i = get_tree().root.size
	get_tree().root.size = Vector2i(1920, 1080)
	var host: GameUi = _host()
	PromptPanel.open(host, _spec())
	await wait_process_frames(2)
	assert_true(_shown(), "attach 时立即画出（念介绍时也看得到）")
	var panel: PromptPanel = PromptPanel.current
	var rows: VBoxContainer = panel.rows()
	assert_eq(rows.get_child_count(), 2, "行数按字段")
	assert_eq((rows.get_child(0) as Label).text, host.label(TextRef.ui("common.confirm")))
	var row: HBoxContainer = rows.get_child(1) as HBoxContainer
	assert_eq((row.get_child(0) as Label).text, host.label(TextRef.ui("common.yes")))
	assert_eq((row.get_child(1) as Label).text, host.label(TextRef.ui("common.no")))
	for node: Node in panel.find_children("*", "Control", true, false):
		assert_eq((node as Control).focus_mode, Control.FOCUS_NONE, "面板不可聚焦")
	host.input_number(TextRef.ui("common.back"), 0, 12)
	await wait_process_frames(2)
	assert_true(_shown(), "数量输入时面板还在")
	var box: Rect2 = host._panel.get_global_rect()
	assert_false(PromptPanel.current.get_global_rect().intersects(box), "面板贴在输入窗上下，不压住输入框")
	assert_eq(host._title.text, "", "数量输入带面板时不画问句")
	host.submit(Choice.answer(3))
	await wait_process_frames(2)
	assert_false(is_instance_valid(PromptPanel.current), "作答后收起")
	get_tree().root.size = saved_size


func test_confirm_keeps_question_and_draws_picture() -> void:
	var host: GameUi = _host()
	var saved: ArtResolver = HdMenuLayout.art
	HdMenuLayout.art = ArtResolver.new()
	var spec: InfoPanelSpec = _spec()
	spec.picture = &"ui:hd2d.icon.status.gold"
	PromptPanel.open(host, spec)
	HdMenuLayout.art = saved
	host.confirm(TextRef.ui("common.back"))
	await wait_process_frames(2)
	assert_true(_shown(), "确认时面板还在")
	assert_eq(host._title.text, host.label(TextRef.ui("common.back")), "确认照常画问句")
	var rows: VBoxContainer = PromptPanel.current.rows()
	var picture: TextureRect = rows.get_node_or_null(^"Picture") as TextureRect
	assert_not_null(picture, "给了图就画在最上方")
	if picture != null:
		assert_eq(picture.get_index(), 0)
	assert_eq(rows.get_child_count(), 3, "图＋两行")
	host.submit(Choice.answer(1))
	await wait_process_frames(2)
	assert_false(is_instance_valid(PromptPanel.current), "确认作答后收起")


## RC-155 跟进（用户 10-31）：图还没交付也留出图位画空卡，交图后自动显示。
func test_missing_picture_keeps_empty_card() -> void:
	var host: GameUi = _host()
	var spec: InfoPanelSpec = _spec()
	spec.picture = &"original:ship_type:999:card"
	PromptPanel.open(host, spec)
	await wait_process_frames(1)
	var card: TextureRect = PromptPanel.current.rows().get_node_or_null(^"Picture") as TextureRect
	assert_not_null(card, "图还没交付也留出图位")
	if card != null:
		assert_null(card.texture, "未交图画空卡")
		assert_eq(card.get_index(), 0, "图位在最上方")


func test_menu_before_prompt_drops_panel() -> void:
	var host: GameUi = _host()
	PromptPanel.open(host, _spec())
	var spec: MenuSpec = MenuSpec.make(&"facility.market")
	spec.options.append(MenuOption.make(0, TextRef.ui("common.confirm")))
	host.choose(spec)
	await wait_process_frames(2)
	assert_false(is_instance_valid(PromptPanel.current), "先来菜单就作废")
	host.submit(Choice.cancel())
	host.input_number(TextRef.ui("common.back"), 0, 12)
	await wait_process_frames(2)
	assert_eq(host._title.text, host.label(TextRef.ui("common.back")), "后面的数量输入照常画问句")
	host.submit(Choice.cancel())


## RC-155：船名用标题字号居中画在字段上方；相邻分栏行合成一张表，两行三列居中对齐。
func test_title_and_columns_align() -> void:
	var host: GameUi = _host()
	var spec: InfoPanelSpec = _spec()
	spec.title = TextRef.ui("common.back")
	spec.fields.append(
		{
			"columns":
			[
				TextRef.ui("pub.crew.panel.drive"),
				TextRef.ui("pub.crew.panel.lookout"),
				TextRef.ui("pub.crew.panel.deck")
			]
		}
	)
	spec.fields.append(
		{
			"columns":
			[
				TextRef.ui("pub.crew.panel.count", [5]),
				TextRef.ui("pub.crew.panel.count", [2]),
				TextRef.ui("pub.crew.panel.count", [3])
			]
		}
	)
	PromptPanel.open(host, spec)
	await wait_process_frames(2)
	var rows: VBoxContainer = PromptPanel.current.rows()
	var title: Label = rows.get_node_or_null(^"Title") as Label
	assert_not_null(title, "标题画出来")
	assert_eq(title.text, host.label(TextRef.ui("common.back")))
	assert_eq(title.get_index(), 0, "无图时标题在最上方、字段之前")
	assert_eq(
		title.get_theme_font_size(&"font_size"), ceili(UiSkinHd.TITLE_SIZE * UiScale.factor), "标题字号"
	)
	var grids: Array[Node] = rows.find_children("Columns", "GridContainer", false, false)
	assert_eq(grids.size(), 1, "相邻分栏行合进一张表")
	var grid: GridContainer = grids[0] as GridContainer
	assert_eq(grid.columns, 3)
	assert_eq(grid.get_child_count(), 6, "两行三列")
	assert_eq(
		(grid.get_child(3) as Label).text, host.label(TextRef.ui("pub.crew.panel.count", [5]))
	)
	for cell: Node in grid.get_children():
		assert_eq((cell as Label).horizontal_alignment, HORIZONTAL_ALIGNMENT_CENTER)
