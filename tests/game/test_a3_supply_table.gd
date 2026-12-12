# 验收：无（A3 ⑨ 码-04 补给表一屏，定稿帧 15，界面新增；作答仍是原文字菜单的格号与页签值）
extends HdReleaseTest

var host: GameUi
var art: ArtResolver
var window_size: Vector2i


func before_each() -> void:
	await super.before_each()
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
	await super.after_each()


## 两条船（或 ships 条）× 四项；价格：淡水 0、食物 20、资材 8、炮弹 5；现金 100。
func _spec(dumping: bool = false, ships: int = 2) -> SupplyTableSpec:
	var options: Array[MenuOption] = [
		MenuOption.make(SupplyTableSpec.TOGGLE, TextRef.ui("supply.load"))
	]
	var spec: SupplyTableSpec = SupplyTableSpec.make_table(options)
	spec.dumping = dumping
	var prices: Dictionary[StringName, int] = {
		&"water": 0, &"food": 20, &"materials": 8, &"ammunition": 5
	}
	for uid: int in range(2000, 2000 + ships):
		spec.ships.append({"uid": uid, "ship_type": -1, "used": 85, "capacity": 120})
		for kind: StringName in HarborRules.KINDS:
			spec.options.append(MenuOption.make(spec.cells.size(), TextRef.ui("supply." + kind)))
			spec.cells.append(
				{
					"uid": uid,
					"kind": kind,
					"stock_units": 10 + spec.cells.size(),
					"unit": 1,
					"price": prices[kind],
					"max_count": 30,
					"free_space": 35,
					"crew": 10
				}
			)
	spec.money = 100
	spec.spent = 120
	return spec


func _open(spec: SupplyTableSpec, answer: Array) -> SupplyTableView:
	var ui: GameUi = host
	var ask: Callable = func() -> void: answer.append(await ui.choose(spec))
	ask.call()
	await wait_process_frames(3)
	return A3Screens.of(ui).supply_table


func _key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var key: InputEventKey = InputEventKey.new()
		key.keycode = code
		key.physical_keycode = code
		key.pressed = pressed
		Input.parse_input_event(key)
		await wait_process_frames(2)


func test_table_draws_cells_prices_and_totals() -> void:
	var answer: Array = []
	var view: SupplyTableView = await _open(_spec(), answer)
	assert_true(view.visible, "补给表接管")
	assert_eq(view.cells().size(), 8, "两条船各四格")
	assert_eq(view.cells()[1].text, "11", "格内写现有份数")
	var water: Label = view.find_child("Head_water", true, false).find_child("Price", true, false)
	assert_eq(water.text, host.label(TextRef.ui("harbor.table.free")), "淡水免费")
	var spent: Label = view.find_child("Spent", true, false)
	assert_eq(spent.text, host.label(TextRef.ui("harbor.table.spent", [120])))
	var tabs: HdTabs = view.find_child("Tabs", true, false)
	assert_eq(tabs.current, 0, "装上页")
	var fill: Panel = view.find_child("Ship2000", true, false).find_child("Fill", true, false)
	assert_true(fill.visible, "舱位条有填充")


func test_click_cell_answers_index_and_lingers() -> void:
	var answer: Array = []
	var view: SupplyTableView = await _open(_spec(), answer)
	await RealInput.press(self, view.cells()[5])
	await wait_process_frames(2)
	var choice: Choice = answer[0]
	assert_eq(choice.value, 5, "格号即作答值")
	assert_true(view.visible, "选格后表留着给数量卡垫底")
	assert_gt(SupplyTableView.beside(host).size.x, 0.0, "数量卡贴在表右侧")


func test_cannot_afford_cell_steps_aside_for_the_price_line() -> void:
	var spec: SupplyTableSpec = _spec()
	spec.money = 10
	var answer: Array = []
	var view: SupplyTableView = await _open(spec, answer)
	await RealInput.press(self, view.cells()[1])
	await wait_process_frames(2)
	assert_false(view.visible, "买不起一份：表让开，规则层先说单价")


func test_keys_move_between_cells_and_page_toggles_tab() -> void:
	var answer: Array = []
	var view: SupplyTableView = await _open(_spec(), answer)
	assert_eq(view.current(), 0)
	await _key(KEY_RIGHT)
	assert_eq(view.current(), 1)
	await _key(KEY_DOWN)
	assert_eq(view.current(), 5, "↓ 到下一船同项")
	await _key(KEY_RIGHT)
	await _key(KEY_RIGHT)
	await _key(KEY_RIGHT)
	assert_eq(view.current(), 7, "→ 到行尾不换行")
	await _key(KEY_PAGEDOWN)
	var choice: Choice = answer[0]
	assert_eq(choice.value, SupplyTableSpec.TOGGLE, "翻页键切换装上／卸下")


func test_cancel_hides_table() -> void:
	var answer: Array = []
	var view: SupplyTableView = await _open(_spec(), answer)
	host.cancel()
	await wait_process_frames(2)
	var choice: Choice = answer[0]
	assert_true(choice.cancelled)
	assert_false(view.visible)


func test_dump_tab_has_no_prices() -> void:
	var answer: Array = []
	var view: SupplyTableView = await _open(_spec(true), answer)
	var tabs: HdTabs = view.find_child("Tabs", true, false)
	assert_eq(tabs.current, 1, "卸下页")
	var food: Label = view.find_child("Head_food", true, false).find_child("Price", true, false)
	assert_eq(food.text, "", "卸下不写单价")


func test_checklist_link_answers_link() -> void:
	var spec: ConfirmCardSpec = ConfirmCardSpec.checklist(
		TextRef.ui("harbor.check.title"),
		[ConfirmCardSpec.check(ConfirmCardSpec.MARK_OK, TextRef.ui("harbor.check.crew"))],
		TextRef.ui("confirm.ask")
	)
	spec.link = TextRef.ui("harbor.check.ration")
	var ui: GameUi = host
	var answer: Array = []
	var ask: Callable = func() -> void: answer.append(await ui.choose(spec))
	ask.call()
	await wait_process_frames(2)
	var link: Button = ui.confirm_card.find_child("ChecklistLink", true, false)
	assert_not_null(link, "卡上有“调配给”文字钮")
	assert_eq(link.text, host.label(TextRef.ui("harbor.check.ration")) + " ›")
	var ink: Color = link.get_theme_color(&"font_color")
	assert_eq(ink, ParchmentSkin.INK, "文字链深墨色（主导 11-20）")
	var link_size: int = link.get_theme_font_size(&"font_size")
	assert_eq(link_size, TextFit.font_size(ParchmentSkin.BODY, ui.confirm_card._k()), "正文字号")
	await _key(KEY_UP)
	assert_eq(get_viewport().gui_get_focus_owner(), link, "↑ 移到文字钮")
	await _key(KEY_ENTER)
	var choice: Choice = answer[0]
	assert_eq(choice.value, ConfirmCardSpec.LINK)


func test_preset_buttons_on_load_tab_only() -> void:
	var answer: Array = []
	var view: SupplyTableView = await _open(_spec(), answer)
	var water: Button = view.find_child("Preset3", true, false)
	assert_not_null(water, "淡水补满")
	assert_not_null(view.find_child("Preset4", true, false), "食物补到同天数")
	await RealInput.press(self, water)
	await wait_process_frames(2)
	var choice: Choice = answer[0]
	assert_eq(choice.value, SupplyTableSpec.PRESET_WATER)
	assert_true(view.visible, "预设后表留着，规则层随即重问")
	var dump_answer: Array = []
	var dump: SupplyTableView = await _open(_spec(true), dump_answer)
	assert_null(dump.find_child("Preset3", true, false), "卸下页没有预设钮")


func test_table_stays_under_number_card() -> void:
	var answer: Array = []
	var view: SupplyTableView = await _open(_spec(), answer)
	await RealInput.press(self, view.cells()[1])
	await wait_process_frames(2)
	var ui: GameUi = host
	var count: Array = []
	var ask: Callable = func() -> void:
		count.append(await ui.input_number(TextRef.ui("confirm.ask"), 0, 30))
	ask.call()
	await wait_process_frames(3)
	assert_true(view.visible, "数量卡出来时表还在")
	var bench: Control = view.get_node(^"Bench")
	var right: float = bench.get_global_rect().end.x
	assert_true(ui._panel.position.x >= right, "数量卡在表右侧，不压表")
	var edge: float = get_viewport().get_visible_rect().size.x - ui._panel.get_global_rect().end.x
	assert_true(edge >= HdNumberInput.EDGE - 0.5, "数量卡右缘离屏幕边至少 16 像素：%s" % edge)
	ui.cancel()
	await wait_process_frames(2)
	assert_true(view.visible, "数量卡取消后表照旧留着，等规则层重问")


## 主导 11-20：实际窗口、实拍同样长的标题（船名与项、现有与最多可补）下，数量卡与表留 16 像素间距、不出屏；
## 最长的船型小字（现有最长 6 字，用例用 8 字）不带省略号。
func _check_card_and_table(window: Vector2i) -> void:
	get_window().size = window
	UiScale.configure(1.0, 100, Vector2(window))
	await wait_process_frames(3)
	var spec: SupplyTableSpec = _spec()
	for ship: Dictionary in spec.ships:
		# 借一条 8 字的现成文案当船型名，比现有最长船型名（6 字）还长。
		ship["type_name"] = TextRef.ui("harbor.table.match_food")
	var answer: Array = []
	var view: SupplyTableView = await _open(spec, answer)
	assert_eq(get_viewport().get_visible_rect().size, Vector2(window), "实际窗口 %s" % window)
	await RealInput.press(self, view.cells()[1])
	await wait_process_frames(2)
	var ui: GameUi = host
	HdNumberInput.heading = "圣若昂号　食物"
	HdNumberInput.status = "现有 4,000　最多可补 1,200"
	var count: Array = []
	var ask: Callable = func() -> void:
		count.append(await ui.input_number(TextRef.ui("confirm.ask"), 0, 1200))
	ask.call()
	await wait_process_frames(4)
	var bench: Rect2 = (view.get_node(^"Bench") as Control).get_global_rect()
	var card: Rect2 = ui._panel.get_global_rect()
	assert_true(
		card.position.x - bench.end.x >= 15.5, "%s：卡 %s 与表 %s 间距至少 16" % [window, card, bench]
	)
	var edge: float = get_viewport().get_visible_rect().size.x - card.end.x
	assert_true(edge >= HdNumberInput.EDGE - 0.5, "%s：右缘离屏幕边 %s" % [window, edge])
	for type: Node in view.find_children("Type", "Label", true, false):
		var label: Label = type
		var font: Font = label.get_theme_font(&"font")
		var size: int = label.get_theme_font_size(&"font_size")
		var need: float = font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		assert_true(
			label.size.x + 0.5 >= need, "%s：船型小字写全（宽 %s，需 %s）" % [window, label.size.x, need]
		)
	ui.cancel()
	await wait_process_frames(2)


func test_number_card_keeps_gap_from_table_at_1280() -> void:
	await _check_card_and_table(Vector2i(1280, 720))
	assert_not_null(host._menu_column.get_node_or_null(^"ParchmentStatus"), "窄档标题排成两行")


func test_number_card_keeps_gap_from_table_at_1920() -> void:
	await _check_card_and_table(Vector2i(1920, 1080))


func test_blocked_yes_is_a_grey_button() -> void:
	var spec: ConfirmCardSpec = ConfirmCardSpec.checklist(
		TextRef.ui("harbor.check.title"),
		[ConfirmCardSpec.check(ConfirmCardSpec.MARK_FAIL, TextRef.ui("harbor.check.crew"))],
		TextRef.ui("confirm.ask")
	)
	spec.yes_blocked = true
	spec.default_no = true
	var ui: GameUi = host
	var answer: Array = []
	var ask: Callable = func() -> void: answer.append(await ui.choose(spec))
	ask.call()
	await wait_process_frames(2)
	var yes: Button = ui.confirm_card._yes
	assert_true(yes.disabled, "检查不过：“是”禁用")
	var style: StyleBoxTexture = yes.get_theme_stylebox(&"disabled")
	var grey: StyleBoxTexture = ParchmentSkin.box(HdMenuLayout.art, "primary.disabled")
	assert_eq(style.texture, grey.texture, "禁用的“是”用金钮的灰色禁用切图，不与纸面混成一片")
	ui.cancel()
	await wait_process_frames(2)


## RC-355（UI-15）：船多（最多 10 条）时表不伸出屏幕，行区按整行高、上下铆扣带里挂翻页铆扣，不压格子；
## 船少时照原样不出铆扣。1280、1920 两档都看。
func test_many_ships_page_with_rivets_inside_screen() -> void:
	for window: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		get_window().size = window
		UiScale.configure(1.0, 100, Vector2(window))
		for count: int in [3, 6, 10]:
			var answer: Array = []
			var view: SupplyTableView = await _open(_spec(false, count), answer)
			await wait_process_frames(3)
			var tag: String = "%d 条船 %s" % [count, window]
			var bench: Control = view.get_node("Bench") as Control
			var screen: Rect2 = view.get_viewport_rect()
			assert_true(bench.get_global_rect().end.y <= screen.end.y + 0.5, "%s：面板不伸出屏幕" % tag)
			var scroll: ScrollContainer = view.find_child("ShipScroll", true, false)
			assert_false(scroll.get_v_scroll_bar().visible, "%s：不出竖滚动条" % tag)
			var rivets: RivetScroll = scroll.get_node("Rivets") as RivetScroll
			var paged: bool = rivets.down.visible
			if count <= 3:
				assert_false(paged, "%s：放得下不出铆扣" % tag)
			if count == 10:
				assert_true(paged, "%s：十条船要翻页" % tag)
				# 主导 11-22：两档都至少整行放下 3 条船（定稿 3 行观感），铆扣带压到最小。
				var whole: int = 0
				for cell: Button in view.cells():
					var box: Rect2 = cell.get_global_rect()
					var area: Rect2 = scroll.get_global_rect()
					if box.position.y >= area.position.y - 0.5 and box.end.y <= area.end.y + 0.5:
						whole += 1
				assert_true(whole >= 12, "%s：一页至少 3 条船（%d 格）" % [tag, whole])
			if paged:
				assert_true(rivets.up.disabled, "%s：首页上铆扣禁用" % tag)
				var area: Rect2 = scroll.get_global_rect()
				for cell: Button in view.cells():
					var box: Rect2 = cell.get_global_rect()
					if box.intersection(area).size.y > 0.0:
						assert_true(
							(
								box.position.y >= area.position.y - 0.5
								and box.end.y <= area.end.y + 0.5
							),
							"%s：可视格子完整在行区内" % tag
						)
				for cell: Button in view.cells():
					var shown: Rect2 = cell.get_global_rect().intersection(scroll.get_global_rect())
					if shown.size.y <= 0.0:
						continue
					for hint: FacilityScrollHint in [rivets.up, rivets.down]:
						assert_false(hint.get_global_rect().intersects(shown), "%s：铆扣不压格子" % tag)
				assert_true(await RealInput.click_control(get_tree(), rivets.down))
				await wait_process_frames(2)
				assert_true(rivets.can_back(), "%s：点铆扣翻过去了" % tag)
				assert_eq(answer.size(), 0, "%s：点铆扣不作答" % tag)
			host.cancel()
			await wait_process_frames(2)


## RC-355（主导 11-22）：设施提示条照定稿帧 15 放右下角，不与补给表面板相叠。设施画面整套排版要背景与
## 店员数据，这里只验补给表要求右下角、提示条贴右缘后（FacilityView._align_hints）与面板不相叠。
func test_facility_hints_move_right_and_clear_panel() -> void:
	for window: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		get_window().size = window
		UiScale.configure(1.0, 100, Vector2(window))
		var answer: Array = []
		var view: SupplyTableView = await _open(_spec(false, 10), answer)
		assert_true(view.hints_right(), "补给表要求提示条在右下")
		var facility: FacilityView = host.facility_view
		var hints: HdKeyHints = facility.key_hints
		hints.show_hints({&"mouse": [["mouse_left", "左键", "改数量"], ["mouse_right", "右键", "返回"]]})
		var k: float = UiScale.factor / 1.5
		var safe: Rect2 = DisplayLayout.safe_rect(Vector2(window))
		hints.fit_left(safe, k, safe.position.x + 24.0 * k)
		facility._hints_right = true
		facility._hint_edge = safe.end.x - 24.0 * k
		facility._align_hints()
		await wait_process_frames(2)
		var bench: Control = view.get_node("Bench") as Control
		var tag: String = str(window)
		assert_false(
			hints.get_global_rect().intersects(bench.get_global_rect()), "%s：提示条不压面板" % tag
		)
		assert_almost_eq(hints.get_global_rect().end.x, safe.end.x - 24.0 * k, 1.0, "%s：贴右缘" % tag)
		host.cancel()
		await wait_process_frames(2)


## 门槛专项（只用鼠标通关）：点格、点“卸下”页签、点预设钮都走真实点击。
func _until(answer: Array) -> void:
	for frame: int in 10:
		if not answer.is_empty():
			return
		await get_tree().process_frame


func test_mouse_click_cell_answers_index() -> void:
	var answer: Array = []
	var view: SupplyTableView = await _open(_spec(), answer)
	assert_true(await RealInput.click_control(get_tree(), view.cells()[5]), "点得到格子")
	await _until(answer)
	assert_eq(answer.size(), 1)
	if answer.size() == 1:
		var choice: Choice = answer[0]
		assert_eq(choice.value, 5, "格号即作答值")


func test_mouse_click_dump_tab_toggles() -> void:
	var answer: Array = []
	var view: SupplyTableView = await _open(_spec(), answer)
	var tabs: HdTabs = view.find_child("Tabs", true, false)
	assert_true(await RealInput.click_control(get_tree(), tabs.tabs[1]), "点得到“卸下”页签")
	await _until(answer)
	assert_eq(answer.size(), 1)
	if answer.size() == 1:
		var choice: Choice = answer[0]
		assert_eq(choice.value, SupplyTableSpec.TOGGLE)


func test_mouse_click_preset_answers_preset() -> void:
	var answer: Array = []
	var view: SupplyTableView = await _open(_spec(), answer)
	var water: Button = view.find_child("Preset3", true, false)
	assert_true(await RealInput.click_control(get_tree(), water), "点得到“淡水补满”")
	await _until(answer)
	assert_eq(answer.size(), 1)
	if answer.size() == 1:
		var choice: Choice = answer[0]
		assert_eq(choice.value, SupplyTableSpec.PRESET_WATER)


# RC-420：按下格子与松开之间来了界面倍率通知（倍率也变了），这次点击照样作答。
func test_rc420_cell_click_survives_scale_announce() -> void:
	var answer: Array = []
	var view: SupplyTableView = await _open(_spec(), answer)
	await ScaleClick.press_through_announce(self, view.cells()[5], 125)
	await wait_process_frames(2)
	assert_eq(answer.size(), 1, "按着时来的倍率通知不吞点击")
	if not answer.is_empty():
		var choice: Choice = answer[0]
		assert_eq(choice.value, 5)
