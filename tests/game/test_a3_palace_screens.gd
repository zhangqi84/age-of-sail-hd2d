# 验收：无（A3 ⑥ 王-03 晋见国王推近王座、王-05 一屏势力板：地域港数、表下收益、确认键不再进逐页表）
extends GutTest

var host: GameUi
var art: ArtResolver
var window_size: Vector2i


func before_each() -> void:
	GameInputActions.register()
	window_size = get_window().size
	get_window().size = Vector2i(1920, 1080)
	UiScale.configure(1.0, 100, Vector2(1920, 1080))
	art = HdMenuLayout.art
	# 设施画面显示时会按美术目录查索引：给一个空目录，免得空引用。
	HdMenuLayout.art = ArtResolver.new("user://a3_palace_none", "user://none")
	host = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")


func after_each() -> void:
	if host.active:
		host.release_for_quit()
	HdMenuLayout.art = art
	get_window().size = window_size
	await get_tree().process_frame


func _ask(menu: MenuSpec, answers: Array) -> void:
	var ui: GameUi = host
	var ask: Callable = func() -> void: answers.append(await ui.choose(menu))
	ask.call()
	await wait_process_frames(2)


func test_audience_zooms_in_and_back_out() -> void:
	var view: FacilityView = host.facility_view
	view.facility = &"palace"
	# 没走 open_facility：设施画面排菜单时要用的美术解析器直接给上。
	view._art = HdMenuLayout.art
	view.show()
	var answers: Array = []
	var options: Array[MenuOption] = [MenuOption.make(0, TextRef.ui("palace.dismiss"))]
	await _ask(MenuSpec.make(PalaceAudience.AUDIENCE, options), answers)
	await get_tree().create_timer(PalaceAudience.SECONDS + 0.1).timeout
	assert_almost_eq(view.background.scale.x, PalaceAudience.ZOOM, 0.01, "背景推近")
	assert_almost_eq(view.clerk.scale.x, PalaceAudience.ZOOM, 0.01, "君主放大")
	assert_true(A3Screens.of(host).palace_audience.zoomed)
	host.submit(Choice.cancel())
	await _ask(MenuSpec.make(PalaceAudience.ROOT, options), answers)
	await get_tree().create_timer(PalaceAudience.SECONDS + 0.1).timeout
	assert_almost_eq(view.background.scale.x, 1.0, 0.01, "回根菜单拉回")
	assert_false(A3Screens.of(host).palace_audience.zoomed)
	host.submit(Choice.cancel())


## RC-362（RCW-0216）：晋见首句 453 由君主在晋见菜单之前开口；名牌、像章已随说话人换成君主，
## 大立绘也要同一句起换成君主并推近，不能等点三角出菜单才换。别人开口不推近。
func test_monarch_first_line_swaps_bust_and_zooms() -> void:
	var view: FacilityView = host.facility_view
	view.facility = &"palace"
	view._art = HdMenuLayout.art
	view.monarch_id = &"original:kao:7"
	view.show()
	view.set_dialog_speaker(true, "大臣", &"original:kao:3")
	await wait_process_frames(2)
	assert_false(view.palace_audience, "大臣开口不换国王")
	assert_false(A3Screens.of(host).palace_audience.zoomed, "大臣开口不推近")
	view.set_dialog_speaker(true, "曼努埃尔一世", view.monarch_id)
	assert_true(view.palace_audience, "君主开口当句就换君主立绘")
	assert_eq(view.clerk_id, view.monarch_id, "大立绘取君主")
	assert_eq(view.nameplate.text, "曼努埃尔一世", "名牌同时换")
	await wait_process_frames(2)
	assert_true(A3Screens.of(host).palace_audience.zoomed, "首句起推近")
	await get_tree().create_timer(PalaceAudience.SECONDS + 0.1).timeout
	assert_almost_eq(view.clerk.scale.x, PalaceAudience.ZOOM, 0.01, "君主放大")
	# 之后出晋见菜单：已推近，保持放大。
	var answers: Array = []
	var options: Array[MenuOption] = [MenuOption.make(0, TextRef.ui("palace.dismiss"))]
	await _ask(MenuSpec.make(PalaceAudience.AUDIENCE, options), answers)
	assert_almost_eq(view.clerk.scale.x, PalaceAudience.ZOOM, 0.01, "出菜单不重推")
	host.submit(Choice.cancel())
	view.set_dialog_speaker(false, "")
	await _ask(MenuSpec.make(PalaceAudience.ROOT, options), answers)
	await get_tree().create_timer(PalaceAudience.SECONDS + 0.1).timeout
	assert_false(A3Screens.of(host).palace_audience.zoomed, "回根菜单拉回")
	assert_false(view.palace_audience, "拉回换回大臣")
	host.submit(Choice.cancel())


## 主导 11-17（立绘下沿必须遮住）：王宫君主胸像不在对白框后，各窗口尺寸下不透明下沿都要压过视口底边；
## 推近 1.25 倍以下沿为轴，透明留白随之放大，同样不得露边。胸像 512 方图底下透明 4 像素。
func test_monarch_bust_bottom_reaches_viewport_bottom() -> void:
	var view: FacilityView = host.facility_view
	view.facility = &"palace"
	view._art = HdMenuLayout.art
	var image: Image = Image.create(8, 8, false, Image.FORMAT_RGBA8)
	view.background.texture = ImageTexture.create_from_image(image)
	view.clerk.texture = ImageTexture.create_from_image(image)
	view.show()
	for size: Vector2i in [
		Vector2i(1280, 720), Vector2i(1366, 768), Vector2i(1920, 1080), Vector2i(2560, 1440)
	]:
		get_window().size = size
		UiScale.configure(1.0, 100, Vector2(size))
		await wait_process_frames(2)
		view.fit_area()
		var bottom: float = view.get_viewport().get_visible_rect().size.y
		var rect: Rect2 = Rect2(view.clerk.position, view.clerk.size)
		for zoom: float in [1.0, PalaceAudience.ZOOM]:
			var clear: float = rect.size.y * zoom * 4.0 / 512.0
			assert_true(
				rect.end.y - clear >= bottom - 0.5,
				"%s 倍率 %.2f：胸像不透明下沿 %.1f 未到底边 %.1f" % [size, zoom, rect.end.y - clear, bottom]
			)


## 主导 11-16：晋见层照根菜单画（命令列位置、行距、左对齐、末行“退下”是普通行），与根菜单同一排法。
## 无头环境没有美术切图，命令列按骨架排；1280 档四行同屏由实拍核对。
func test_audience_menu_is_laid_out_like_root() -> void:
	get_window().size = Vector2i(1280, 720)
	UiScale.configure(1.0, 100, Vector2(1280, 720))
	await get_tree().process_frame
	var view: FacilityView = host.facility_view
	view.facility = &"palace"
	view._art = HdMenuLayout.art
	view.show()
	var answers: Array = []
	var options: Array[MenuOption] = []
	for index: int in 3:
		options.append(MenuOption.make(index, TextRef.ui("palace.power.total", [index])))
	await _ask(MenuSpec.make(PalaceAudience.ROOT, options), answers)
	await wait_process_frames(3)
	var root_panel: Rect2 = host._panel.get_global_rect()
	var root_pitch: float = host._buttons[1].position.y - host._buttons[0].position.y
	host.submit(Choice.cancel())
	await _ask(MenuSpec.make(PalaceAudience.AUDIENCE, options), answers)
	await wait_process_frames(3)
	assert_true(FacilityChrome.is_root(host), "晋见层按根菜单处理")
	assert_true(FacilityChrome.leave_row(host), "末行是根菜单式的普通行")
	assert_eq(FacilityChrome.leave_key(host), "palace.dismiss", "末行写“退下”")
	assert_false(view.submenu, "命令列在根菜单位置，不压暗")
	assert_eq(host._panel.get_global_rect().position, root_panel.position, "与根菜单同一位置")
	var pitch: float = host._buttons[1].position.y - host._buttons[0].position.y
	assert_almost_eq(pitch, root_pitch, 0.5, "与根菜单同一行距")
	for button: Button in host._buttons:
		assert_eq(button.alignment, HORIZONTAL_ALIGNMENT_LEFT, "行左对齐")
	var hints: Dictionary = FacilityChrome.hints(host)
	var keys: Array = hints.get(&"keyboard", [])
	var last: Array = keys[keys.size() - 1] if not keys.is_empty() else ["", "", ""]
	var word: String = last[2]
	assert_eq(word, host.label(TextRef.ui("palace.dismiss")), "提示条返回词也写“退下”")
	host.submit(Choice.cancel())


func test_audience_resets_when_facility_closes() -> void:
	var view: FacilityView = host.facility_view
	view.facility = &"palace"
	# 没走 open_facility：设施画面排菜单时要用的美术解析器直接给上。
	view._art = HdMenuLayout.art
	view.show()
	var answers: Array = []
	var options: Array[MenuOption] = [MenuOption.make(0, TextRef.ui("palace.dismiss"))]
	await _ask(MenuSpec.make(PalaceAudience.AUDIENCE, options), answers)
	host.submit(Choice.cancel())
	view.hide()
	await wait_process_frames(2)
	assert_almost_eq(view.background.scale.x, 1.0, 0.01, "离开设施立即还原")


func _board() -> PowerBoardSpec:
	var spec: PowerBoardSpec = PowerBoardSpec.new()
	spec.id = &"palace.power"
	spec.title = TextRef.ui("palace.power.none")
	spec.summary = TextRef.ui("palace.power.total", [3])
	spec.header = TextRef.ui("palace.power.none")
	for region: int in 3:
		var label: TextRef = TextRef.ui("palace.power.count", [region])
		spec.options.append(MenuOption.make(region, label))
		spec.cells.append([label])
	spec.regions = [[["罗安达", 78, 320, 410], ["圣乔治", 64, 210, 380]], [], [["果阿", 50, 100, 200]]]
	spec.incomes = [12400, PowerBoardSpec.NO_PORTS, -1]
	return spec


func test_power_board_counts_income_and_confirm_stays() -> void:
	var answers: Array = []
	await _ask(_board(), answers)
	var dossier: InfoDossierView = host.info_dossier
	var count: Label = dossier.find_child("RegionCount0", true, false)
	assert_not_null(count, "地域行尾港数")
	if count != null:
		assert_string_contains(count.text, "2")
		# 港数在地域行内，不压到右边港口表（11-16 实拍时港数压在港名上）。
		var table: Control = dossier._table
		var count_right: float = count.get_global_rect().end.x
		var table_left: float = table.get_global_rect().position.x
		assert_true(count_right <= table_left, "港数 %.0f 不越过表格左缘 %.0f" % [count_right, table_left])
	for button: Button in dossier._regions:
		assert_eq(button.alignment, HORIZONTAL_ALIGNMENT_LEFT, "地域名靠左（选中、未选中都一样）")
	var income: Label = dossier.find_child("PowerIncome", true, false)
	assert_not_null(income, "表下收益")
	if income != null:
		assert_string_contains(income.text, "12,400")
	var press: InputEventAction = InputEventAction.new()
	press.action = &"app_confirm"
	press.pressed = true
	assert_true(dossier.handle_input(press))
	await wait_process_frames(2)
	assert_eq(answers.size(), 0, "确认键不再交回地域（一屏，收益已在表下）")
	dossier.handle_input(_down())
	await wait_process_frames(1)
	income = dossier.find_child("PowerIncome", true, false)
	assert_eq(income.text, host.label(TextRef.ui("palace.power.none")), "没有本国港")
	host.cancel()
	await wait_process_frames(2)
	assert_eq(answers.size(), 1)


func _down() -> InputEventAction:
	var event: InputEventAction = InputEventAction.new()
	event.action = &"app_down"
	event.pressed = true
	return event


## 主导 11-16 王-05：看势力板时藏起对白框、板内不放“返回”、提示条写“收起”；收起后对白框还原。
func test_power_board_hides_dialogue_and_has_no_back_button() -> void:
	var view: FacilityView = host.facility_view
	view.facility = &"palace"
	view._art = HdMenuLayout.art
	view.show()
	view.dialogue.modulate.a = 1.0
	var answers: Array = []
	await _ask(_board(), answers)
	var dossier: InfoDossierView = host.info_dossier
	assert_true(dossier.showing_power())
	assert_almost_eq(view.dialogue.modulate.a, 0.0, 0.001, "对白框藏起")
	var back_word: String = host.label(TextRef.ui("common.back"))
	for node: Node in dossier.find_children("*", "Button", true, false):
		var button: Button = node
		assert_ne(button.text, back_word, "板内不放“返回”钮")
	var hints: Dictionary = FacilityChrome.hints(host)
	var keys: Array = hints.get(&"controller", [])
	var last: Array = keys[keys.size() - 1] if not keys.is_empty() else ["", "", ""]
	var word: String = last[2]
	assert_eq(word, host.label(TextRef.ui("hud.hint.close")), "B 收起")
	host.cancel()
	await wait_process_frames(2)
	assert_almost_eq(view.dialogue.modulate.a, 1.0, 0.001, "收起后对白框还原")


## 主导 11-16 王-05、会-07：根菜单（含晋见菜单）的快照陪着势力板与子面板区信息卡，其他菜单照旧撤掉。
func test_root_menu_ghost_stays_for_board_and_panel_cards() -> void:
	var view: FacilityView = host.facility_view
	view.facility = &"palace"
	view.show()
	var cases: Array = [
		[_board(), true],
		[InfoCardSpec.card(TextRef.ui("palace.dismiss")), true],
		[InfoCardSpec.card(TextRef.ui("palace.dismiss"), &"", InfoCardSpec.PLACE_CENTER), false],
		[MenuSpec.make(&"palace.grant", [] as Array[MenuOption]), false],
		[MenuSpec.make(&"guild.country", [] as Array[MenuOption]), true],
	]
	for item: Array in cases:
		var ghost: TextureRect = TextureRect.new()
		ghost.name = HdNumberGhost.NAME
		ghost.set_meta(&"root_like", true)
		view.add_child(ghost)
		var menu: MenuSpec = item[0]
		var kept: bool = item[1]
		host.menu_requested.emit(menu)
		HdNumberGhost.keep_for(host, &"menu")
		var still: bool = view.get_node_or_null(HdNumberGhost.NAME) != null
		assert_eq(still, kept, "%s 快照%s" % [menu.get_class(), "留着" if kept else "撤掉"])
		HdNumberGhost.release(host)


## 门槛专项（只用鼠标通关）：晋见菜单点行作答；势力板点地域换表、右键收起。
func test_mouse_click_audience_row_answers() -> void:
	var view: FacilityView = host.facility_view
	view.facility = &"palace"
	view._art = HdMenuLayout.art
	view.show()
	var answers: Array = []
	var options: Array[MenuOption] = []
	for index: int in 3:
		options.append(MenuOption.make(index, TextRef.ui("palace.power.total", [index])))
	await _ask(MenuSpec.make(PalaceAudience.AUDIENCE, options), answers)
	await wait_process_frames(3)
	assert_true(await RealInput.click_control(get_tree(), host._buttons[1]), "点得到第二行")
	for frame: int in 10:
		if not answers.is_empty():
			break
		await get_tree().process_frame
	assert_eq(answers.size(), 1)
	if answers.size() == 1:
		var choice: Choice = answers[0]
		assert_false(choice.cancelled)
		assert_eq(choice.value, 1)


func test_mouse_click_region_then_right_click_closes_board() -> void:
	var answers: Array = []
	await _ask(_board(), answers)
	var dossier: InfoDossierView = host.info_dossier
	assert_true(await RealInput.click_control(get_tree(), dossier._regions[1]), "点得到第二地域")
	await wait_process_frames(1)
	var income: Label = dossier.find_child("PowerIncome", true, false)
	assert_not_null(income)
	if income != null:
		assert_eq(income.text, host.label(TextRef.ui("palace.power.none")), "点地域换表")
	assert_eq(answers.size(), 0, "点地域不交回")
	var center: Vector2 = get_viewport().get_visible_rect().get_center()
	await RealInput.click(get_tree(), get_viewport(), center, MOUSE_BUTTON_RIGHT)
	await wait_process_frames(2)
	assert_eq(answers.size(), 1, "右键收起")
	if answers.size() == 1:
		var choice: Choice = answers[0]
		assert_true(choice.cancelled)


## 玩家反馈 #12：王宫设施内触发觐见剧情（story.event_started）时，正文框必须恢复带深底面板的基础主题，
## 不能残留设施透明主题（StyleBoxEmpty）导致浅白字直接浮在明亮王宫背景上；剧情结束后切回深墨羊皮纸。
func test_palace_story_restores_opaque_dialog_theme_and_high_contrast_ink() -> void:
	var packed: PackedScene = load("res://game/main.tscn")
	var main: GameMain = packed.instantiate() as GameMain
	main.injected_data = GameData.load_from(SyntheticData.write_package())
	main.injected_interaction = ScriptedInteraction.new(
		[
			{"expect": "app.title", "choose": 3},
			{"expect": "confirm:ui:title.quit_confirm", "choose": 1}
		],
		fail_test
	)
	add_child_autofree(main)
	await wait_process_frames(4)
	assert_true(main.session.adopt(GameState.from_dict(SyntheticData.state_dict())))
	var ctx: FlowContext = main.session.ctx
	var box: GameTextBox = main.text_box
	var ui: GameUi = main.ui
	assert_not_null(ctx.services.economy.begin_facility(&"palace", 0), "进入王宫设施会话")
	var greet: FormattedText = FormattedText.new()
	greet.text = "大臣：欢迎来到王宫。"
	box._start(greet)
	await wait_process_frames(2)
	assert_true(ui.facility_view.visible, "进入王宫后设施画面可见")
	assert_ne(box._panel.theme, ui._root.theme, "设施内正文框改用透明底设施主题")
	assert_eq(box.normal_ink, ParchmentSkin.INK, "设施对白用深墨字")
	# 模拟王宫内晋见国王触发剧情／任务演出。
	ctx.events.emit(&"story.event_started", {"entry": "test:palace_audience", "building_id": 5})
	var line: FormattedText = FormattedText.new()
	line.text = "国王：朕交给你一项任务。"
	main.story.append_text(TextRef.ui("common.back"), line)
	await wait_process_frames(2)
	assert_false(ui.facility_view.visible, "剧情接管时设施层收起")
	assert_eq(box._panel.theme, ui._root.theme, "正文框恢复根主题，不残留设施透明主题")
	var style: StyleBox = box._panel.get_theme_stylebox(&"panel")
	assert_false(style is StyleBoxEmpty, "剧情正文框必须保留深色不透明底框，不得透明")
	assert_eq(box.normal_ink, UiSkinHd.CREAM, "深底剧情框配浅奶油墨色")
	assert_eq(box._ink, UiSkinHd.CREAM, "正文当前画笔同步为浅奶油墨色")
	assert_almost_eq(box.top_clear, 0.0, 0.01, "切进剧情时清掉设施名牌上留白")
	assert_almost_eq(box.left_clear, 0.0, 0.01, "切进剧情时清掉设施像章左留白")
	# 剧情结束切回王宫对白（例如国王 453 开场白）。
	box.dismiss()
	ctx.events.emit(&"story.event_finished", {"entry": "test:palace_audience", "kind": 0})
	var king_line: FormattedText = FormattedText.new()
	king_line.text = "有什么要求尽管提吧。"
	box._start(king_line)
	await wait_process_frames(2)
	assert_eq(box.normal_ink, ParchmentSkin.INK, "回到王宫设施后恢复深墨字")
	assert_eq(box._ink, ParchmentSkin.INK, "回到王宫后当前画笔同步恢复深墨字")
	box.dismiss()
	ctx.services.economy.end_facility()
	await wait_process_frames(1)
