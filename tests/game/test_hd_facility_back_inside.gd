# 验收：无（界面清查二期：带框按钮按字号倍数定高后，设施根菜单的“返回”曾整块画在面板外看不见）
# HD 皮肤下设施根菜单的“返回”可见、完整落在面板内。A3 通-02 起根菜单的它画成末行“离开”：
# 与命令行同行高、同左缘、门图标、深墨字，紧接上一行；子菜单仍是带框“返回”。
extends GutTest

var original_size: Vector2i


func before_each() -> void:
	original_size = get_window().size
	get_window().size = Vector2i(1920, 1080)


func after_each() -> void:
	get_window().size = original_size


func _build() -> GameUiCoordinator:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		directory = "res://data"
	if not PackFiles.exists(directory.path_join("manifest.json")):
		pending("需要真实生成内容；没有数据不计通过")
		return null
	var host: GameUi = GameUi.new()
	var box: GameTextBox = GameTextBox.new()
	var coordinator: GameUiCoordinator = GameUiCoordinator.new()
	add_child_autofree(host)
	add_child_autofree(box)
	add_child_autofree(coordinator)
	coordinator.set_process(false)
	var store: AppSettings = AppSettings.new(MemorySaveBackend.new())
	coordinator.configure(host, box, store, store.load_settings(), directory, ArtResolver.new())
	var data: GameData = GameData.load_from(directory)
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	# 数据没读全（例如复验中途默认数据目录被重建切换）时只留这一条失败，不再往下报空引用。
	if not session.reset_title():
		fail_test("标题会话没建起来：%s" % directory)
		return null
	coordinator.attach_session(session)
	return coordinator


func test_market_root_back_is_inside_panel() -> void:
	await _check(true)


func test_market_root_back_when_menu_comes_first() -> void:
	await _check(false)


func _check(facility_first: bool) -> void:
	var coordinator: GameUiCoordinator = _build()
	if coordinator == null:
		return
	var ui: GameUi = coordinator.ui
	var current: FacilitySession = FacilitySession.new(
		&"market", coordinator.session.data.id_of(&"original:port:1")
	)
	if facility_first:
		coordinator.present_facility(current)
	var options: Array[MenuOption] = []
	for index: int in 4:
		options.append(MenuOption.make(index, TextRef.ui("common.yes")))
	ui.choose(MenuSpec.make(&"facility.market", options))
	for frame: int in 4:
		await get_tree().process_frame
	coordinator.present_facility(current)
	for frame: int in 6:
		await get_tree().process_frame
	var back: Button = ui._facility_back
	assert_true(is_instance_valid(back), "有返回")
	if not is_instance_valid(back):
		return
	var panel: Rect2 = ui._panel.get_global_rect()
	var rect: Rect2 = back.get_global_rect()
	gut.p(
		(
			"facility=%s panel=%s back=%s min=%s parent=%s alpha=%s"
			% [
				ui.facility_view.visible,
				panel,
				rect,
				back.get_combined_minimum_size(),
				back.get_parent().name,
				back.modulate.a
			]
		)
	)
	assert_true(ui.facility_view.visible, "走设施画面的布局")
	assert_true(back.is_visible_in_tree(), "返回可见")
	assert_eq(back.modulate.a, 1.0, "返回不被整行显隐设成透明")
	assert_true(panel.grow(1.0).encloses(rect), "返回完整落在面板内：%s ⊄ %s" % [rect, panel])
	var row: Button = ui._buttons[-1]
	var last: Rect2 = row.get_global_rect()
	gut.p(
		(
			"leave margin=%s row margin=%s leave icon=%s row icon=%s"
			% [
				back.get_theme_stylebox(&"normal").get_content_margin(SIDE_LEFT),
				row.get_theme_stylebox(&"normal").get_content_margin(SIDE_LEFT),
				back.icon.get_size() if back.icon != null else Vector2.ZERO,
				row.icon.get_size() if row.icon != null else Vector2.ZERO
			]
		)
	)
	assert_eq(back.text, ui.label(TextRef.ui("facility.leave")), "根菜单末行写“离开”")
	assert_true(back.icon != null, "门图标")
	assert_ne(back.theme_type_variation, &"HdFramedButton", "不是带框按钮")
	assert_almost_eq(rect.size.y, last.size.y, 1.0, "与命令行同行高")
	assert_almost_eq(rect.position.x, last.position.x, 1.0, "与命令行同左缘")
	assert_almost_eq(rect.position.y, last.end.y, 1.0, "紧接上一行")
	assert_eq(
		back.get_theme_stylebox(&"normal").get_content_margin(SIDE_LEFT),
		row.get_theme_stylebox(&"normal").get_content_margin(SIDE_LEFT),
		"文字与图标同一左距"
	)
	assert_eq(back.get_theme_color(&"font_color"), ParchmentSkin.INK, "纸面深墨字")
	ui.cancel()


func test_submenu_back_stays_framed() -> void:
	var coordinator: GameUiCoordinator = _build()
	if coordinator == null:
		return
	var ui: GameUi = coordinator.ui
	coordinator.present_facility(
		FacilitySession.new(&"market", coordinator.session.data.id_of(&"original:port:1"))
	)
	var options: Array[MenuOption] = []
	for index: int in 3:
		options.append(MenuOption.make(index, TextRef.ui("common.yes")))
	ui.choose(MenuSpec.make(&"market.rate", options))
	for frame: int in 6:
		await get_tree().process_frame
	assert_true(is_instance_valid(ui._facility_back), "有返回")
	if not is_instance_valid(ui._facility_back):
		return
	assert_eq(ui._facility_back.text, ui.label(TextRef.ui("common.back")))
	assert_eq(ui._facility_back.theme_type_variation, &"HdFramedButton", "子菜单仍是带框返回")
	ui.cancel()


## 本机截图：首次进交易所时“返回”还在列表里就被整行显隐判成框外（modulate.a=0、屏蔽鼠标），
## 迁成页脚后一直透明。定样式时要还原。
func test_style_back_restores_whole_row_hidden_state() -> void:
	var back: Button = Button.new()
	add_child_autofree(back)
	back.set_meta(&"whole_row_color", Color.WHITE)
	back.set_meta(&"whole_row_mouse", Control.MOUSE_FILTER_STOP)
	back.set_meta(&"frame_button_mouse", Control.MOUSE_FILTER_STOP)
	back.modulate = Color(1, 1, 1, 0)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiSkinHd.style_back(back, 1.5)
	assert_eq(back.modulate.a, 1.0, "还原不透明")
	assert_eq(back.mouse_filter, Control.MOUSE_FILTER_STOP, "还原鼠标")
	assert_eq(back.custom_minimum_size.y, UiSkinHd.button_height(1.5))
