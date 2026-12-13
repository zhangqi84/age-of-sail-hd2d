# 验收：无（A4 新-01 定稿帧：标题菜单换羊皮纸竖排小面板；只换表现）
# HD 皮肤、真实切图下打开标题菜单：纸面板、深墨字、“回想”在“结束”之前、“设置”行收起。
extends UiWalkTest

var _anchor: Rect2
var _row: float
var _grow: bool
var _back: bool
var _bottom: bool
## 确认框的应答（只为接住 await 的返回值）。
var _confirmed: Choice


func before_each() -> void:
	await super.before_each()
	_anchor = HdMenuLayout.anchor
	_row = HdMenuLayout.row_height
	_grow = HdMenuLayout.grow_up
	_back = HdMenuLayout.hide_back
	_bottom = HdMenuLayout.bottom_align


func after_each() -> void:
	HdMenuLayout.anchor = _anchor
	HdMenuLayout.row_height = _row
	HdMenuLayout.grow_up = _grow
	HdMenuLayout.hide_back = _back
	HdMenuLayout.bottom_align = _bottom
	await super.after_each()


func _title_menu() -> MenuSpec:
	var menu: MenuSpec = MenuSpec.make(&"app.title")
	menu.cancellable = false
	var keys: Array[String] = ["title.load", "title.new", "title.options", "title.quit"]
	for index: int in keys.size():
		menu.options.append(MenuOption.make(index, TextRef.ui(keys[index])))
	return menu


func test_title_menu_is_parchment_column() -> void:
	if not ready_to_walk():
		return
	# 同协调器在标题阶段设的摆位参数。
	HdMenuLayout.anchor = Rect2(752, 642, 416, 362)
	HdMenuLayout.row_height = 52.0
	HdMenuLayout.grow_up = true
	HdMenuLayout.hide_back = false
	HdMenuLayout.bottom_align = false
	var ui: GameUi = main.ui
	var open: Callable = func() -> void: await ui.choose(_title_menu())
	open.call()
	for frame: int in 4:
		await get_tree().process_frame
	assert_true(TitleMenu.wants(ui))
	assert_true(ui._panel.get_theme_stylebox(&"panel") is StyleBoxTexture, "纸面板")
	var shown: Array[String] = []
	for child: Node in ui._list.get_children():
		var row: Button = child as Button
		if row != null and row.visible:
			shown.append(row.text)
			assert_eq(row.get_theme_color(&"font_color"), ParchmentSkin.INK, "纸上深墨字")
			assert_eq(row.alignment, HORIZONTAL_ALIGNMENT_LEFT, "行靠左")
			assert_not_null(row.icon, "行首有图标")
	assert_eq(shown.size(), 5, "五行：%s" % [shown])
	assert_eq(shown[3], ui.label(TextRef.ui("gallery.menu_entry")), "“回想”在“结束”之前")
	# RC-344（RCW-0202）：换装随排版重跑（改窗口、回标题）；再排几次，“回想”仍在“结束”之前，点哪行进哪行。
	for again: int in 3:
		TitleMenu.dress(ui, HdMenuLayout.art, UiScale.factor / 1.5)
	await RealInput.move(
		get_tree(), get_viewport(), ui._gallery_button.get_global_rect().get_center()
	)
	assert_true(ui._gallery_button.has_focus(), "重排后鼠标悬停选中回想")
	var gallery_at: int = ui._gallery_button.get_index()
	assert_eq(gallery_at, ui._buttons[TitleMenu.QUIT].get_index() - 1, "重排后“回想”仍紧在“结束”之前")
	assert_false(ui._settings_button.visible, "“设置”行收起（右上齿轮）")
	var k: float = UiScale.factor / 1.5
	var rect: Rect2 = ui._panel.get_global_rect()
	var screen: Rect2 = Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size)
	assert_true(screen.encloses(rect), "面板在屏内")
	assert_almost_eq(rect.get_center().x, screen.get_center().x, 4.0 * k, "横向居中")
	assert_gt(rect.position.y, 500.0 * k, "在牌匾下方，不挡画面主体")
	ui.submit(Choice.answer(1))
	await get_tree().process_frame


func _ending_save_menu() -> SaveMenuSpec:
	var spec: SaveMenuSpec = SaveMenuSpec.new()
	spec.id = &"app.save"
	spec.saving = true
	spec.cancellable = true
	spec.title = TextRef.ui("ending.save.title")
	spec.note = TextRef.ui("ending.save.note")
	for index: int in 4:
		spec.options.append(MenuOption.make(index, TextRef.ui("common.yes")))
		spec.slots.append(SaveSlotStatus.new())
	return spec


func _title_anchor() -> void:
	HdMenuLayout.anchor = Rect2(752, 642, 416, 362)
	HdMenuLayout.row_height = 52.0
	HdMenuLayout.grow_up = true
	HdMenuLayout.hide_back = false
	HdMenuLayout.bottom_align = false


## 走过结局前保存面板（带说明行）再回标题：模拟“不保存，继续”之后的路径。
func _through_ending_save(ui: GameUi) -> void:
	HdMenuLayout.anchor = Rect2()
	var save: Callable = func() -> void: await ui.choose(_ending_save_menu())
	save.call()
	for frame: int in 4:
		await get_tree().process_frame
	var note: Control = ui._menu_column.get_node_or_null(^"HdSaveNote") as Control
	assert_true(note != null and note.visible, "结局前保存面板有说明行")
	ui.cancel()
	for frame: int in 2:
		await get_tree().process_frame


func _visible_note(ui: GameUi) -> bool:
	var note: Control = ui._menu_column.get_node_or_null(^"HdSaveNote") as Control
	return note != null and note.is_visible_in_tree()


## RC-349（RCW-0208）：结局回标题，五行都在面板里，不用翻页（说明行曾残留在菜单列里，把列表挤成四行）。
func test_title_after_ending_save_shows_all_five_rows() -> void:
	if not ready_to_walk():
		return
	var ui: GameUi = main.ui
	await _through_ending_save(ui)
	_title_anchor()
	var open: Callable = func() -> void: await ui.choose(_title_menu())
	open.call()
	for frame: int in 4:
		await get_tree().process_frame
	assert_false(_visible_note(ui), "结局保存的说明行不进标题菜单")
	var shown: int = 0
	var view: Rect2 = ui._scroll.get_global_rect().grow(0.5)
	for child: Node in ui._list.get_children():
		var row: Button = child as Button
		if row != null and row.visible:
			shown += 1
			assert_true(view.encloses(row.get_global_rect()), "“%s”整行在可见区内" % row.text)
	assert_eq(shown, 5, "五行")
	var bar: VScrollBar = ui._scroll.get_v_scroll_bar()
	assert_lte(bar.max_value - bar.page, 0.5, "不用翻页")
	ui.submit(Choice.answer(1))
	await get_tree().process_frame


## RC-348（RCW-0207）：结局回标题后点“结束游戏”，问句下不再多出结局保存的说明。
func test_confirm_after_ending_save_has_no_save_note() -> void:
	if not ready_to_walk():
		return
	var ui: GameUi = main.ui
	await _through_ending_save(ui)
	_title_anchor()
	var ask: Callable = func() -> void: _confirmed = await ui.confirm(TextRef.ui("title.quit"))
	ask.call()
	for frame: int in 4:
		await get_tree().process_frame
	assert_true(ui.active, "确认框已打开")
	assert_false(_visible_note(ui), "问句下没有结局保存的说明")
	ui.cancel()
	for frame: int in 2:
		await get_tree().process_frame


## RC-349：标题菜单真放不下时（这里多塞两行），只用鼠标点向下箭头也能翻到底。
func test_overflowing_title_menu_scrolls_by_clicking_down_arrow() -> void:
	if not ready_to_walk():
		return
	_title_anchor()
	var menu: MenuSpec = _title_menu()
	for extra: int in 2:
		menu.options.append(MenuOption.make(10 + extra, TextRef.ui("common.yes")))
	var ui: GameUi = main.ui
	var open: Callable = func() -> void: await ui.choose(menu)
	open.call()
	for frame: int in 6:
		await get_tree().process_frame
	var bar: VScrollBar = ui._scroll.get_v_scroll_bar()
	assert_gt(bar.max_value - bar.page, 0.5, "七行放不下，需要翻页")
	assert_true(ui._rivet_down.is_visible_in_tree(), "向下箭头在")
	var before: int = ui._scroll.scroll_vertical
	assert_true(await RealInput.click_control(get_tree(), ui._rivet_down), "点得到向下箭头")
	for frame: int in 4:
		await get_tree().process_frame
	assert_gt(ui._scroll.scroll_vertical, before, "点向下箭头后列表下翻")
	ui.submit(Choice.answer(1))
	await get_tree().process_frame
