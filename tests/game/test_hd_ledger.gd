# 验收：无（确认稿 05、06、23、24 的图文分栏、作答与缩放回归）
extends HdReleaseTest

var _ui: GameUi
var _view: HdLedgerView
var _art: ArtResolver
var _answers: Array[Choice] = []
var _previous: StringName


func before_each() -> void:
	await super.before_each()
	_previous = HdKeyHints.last_device
	_art = HdMenuLayout.art
	HdMenuLayout.art = ArtResolver.new()
	_ui = GameUi.new()
	add_child_autofree(_ui)
	_ui.text_service = TextService.load_from("res://content/text")
	_ui.answered.connect(func(reply: Choice) -> void: _answers.append(reply))
	_view = A3Screens.of(_ui).ledger
	_answers.clear()


func after_each() -> void:
	if _ui.active:
		_ui.release_for_quit()
	HdMenuLayout.art = _art
	HdKeyHints.last_device = _previous
	await super.after_each()


func _open(menu: MenuSpec) -> void:
	_ui.choose(menu)
	await wait_process_frames(5)
	assert_true(_view.visible)
	assert_false(_ui._panel.visible)
	var frame: Control = _view.find_child("LedgerPaper", true, false) as Control
	assert_true(get_viewport().get_visible_rect().encloses(frame.get_global_rect()))
	assert_true(get_viewport().get_visible_rect().encloses(_view.back_button().get_global_rect()))


func _press(action: StringName) -> void:
	for down: bool in [true, false]:
		var event: InputEventAction = InputEventAction.new()
		event.action = action
		event.pressed = down
		Input.parse_input_event(event)
		await wait_process_frames(1)


func _pad(button: JoyButton) -> void:
	for down: bool in [true, false]:
		var event: InputEventJoypadButton = InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = down
		Input.parse_input_event(event)
		await wait_process_frames(1)


func _words() -> Array[String]:
	var result: Array[String] = []
	for node: Node in _view.find_children("*", "Label", true, false):
		result.append((node as Label).text)
	return result


func test_discovery_scroll_and_confirm_preserve_visible_id() -> void:
	var menu: LedgerSpec = LedgerSpec.new(LedgerSpec.DISCOVERIES, [])
	for id: int in 10:
		menu.options.append(MenuOption.make(id, TextRef.ui("ledger.discovery")))
	await _open(menu)
	assert_not_null((_view.find_child("Discovery", true, false) as TextureRect).texture)
	assert_null(_view.find_child("Description", true, false))
	for i: int in 8:
		await _press(&"app_down")
	assert_eq(_view.current(), 8)
	UiScale.configure(1.0, 150, Vector2(screen))
	UiScale.announce()
	await wait_process_frames(5)
	var scroll: ScrollContainer = _view.find_child("Choices", true, false) as ScrollContainer
	assert_gt(scroll.scroll_vertical, 0)
	await RealInput.press(self, _view.rows()[8])
	assert_eq(_answers[0].value, 8)
	var panel: InfoPanelSpec = InfoPanelSpec.new()
	panel.id = &"fleet.information.discovery"
	panel.discovery_id = 8
	panel.title = menu.options[8].label
	panel.fields.append(InformationText.row(&"description", TextRef.ui("ledger.quote")))
	menu.attach(panel, 8)
	await _open(panel)
	assert_true(_view.rows().is_empty())
	assert_has(_words(), _ui.label(TextRef.ui("ledger.quote")))
	await RealInput.press(self, _view.back_button())
	assert_true(_answers[1].cancelled)
	await _open(menu)
	await _press(&"app_down")
	await RealInput.press(self, _view.find_child("Read", true, false) as Button)
	assert_eq(_answers[2].value, 1)


func test_goods_card_has_only_confirmed_advice_and_quantity() -> void:
	var goods: TextRef = TextRef.ui("market.header.goods")
	var menu: LedgerSpec = LedgerSpec.new(LedgerSpec.GOODS, [MenuOption.make(18, goods)])
	menu.goods_names[18] = goods
	menu.quantities[18] = 321
	await _open(menu)
	assert_has(_words(), "321")
	assert_null(_view.find_child("Description", true, false))
	await _press(&"app_confirm")
	assert_eq(_answers[0].value, 18)
	var panel: InfoPanelSpec = InfoPanelSpec.new()
	panel.id = &"fleet.information.advice"
	panel.person = Person.new()
	panel.title = TextRef.ui("ledger.goods")
	panel.fields.append(InformationText.row(&"advice", TextRef.ui("ledger.about", [goods])))
	menu.attach(panel, 18)
	await _open(panel)
	assert_has(_words(), "321")
	assert_not_null(_view.find_child("Description", true, false))
	await _press(&"app_confirm")
	assert_eq(_answers[1].value, 0)


func test_market_quote_is_bound_to_confirmed_category_and_pad_selects_next() -> void:
	var menu: LedgerSpec = LedgerSpec.new(
		LedgerSpec.MARKET,
		[
			MenuOption.make(0, TextRef.ui("ledger.market")),
			MenuOption.make(2, TextRef.ui("ledger.goods"))
		]
	)
	menu.initial_focus = 0
	menu.statement = TextRef.ui("ledger.market")
	for i: int in 8:
		menu.quotes.append(
			LedgerSpec.Line.new(TextRef.ui("ledger.goods"), &"goods", i, -1, 100 + i)
		)
	UiScale.configure(1.0, 150, Vector2(screen))
	await _open(menu)
	assert_has(_words(), "—")
	assert_has(_words(), _ui.label(TextRef.ui("ledger.price", [100])))
	await _pad(JOY_BUTTON_RIGHT_SHOULDER)
	var table: ScrollContainer = _view.find_child("Table", true, false) as ScrollContainer
	assert_gt(table.scroll_vertical, 0)
	await _pad(JOY_BUTTON_DPAD_DOWN)
	assert_eq(_view.current(), 1)
	assert_has(_words(), _ui.label(TextRef.ui("ledger.quote")))
	assert_null(_view.find_child("Table", true, false))
	await _pad(JOY_BUTTON_A)
	assert_eq(_answers[0].value, 2)
	var card: InfoCardSpec = InfoCardSpec.card(menu.title)
	menu.attach(card, 0)
	await _open(card)
	assert_true(_view.rows().is_empty())
	await RealInput.press(self, _view.back_button())
	assert_false(_answers[1].cancelled)


func test_cargo_click_uses_ship_uid_then_item_index() -> void:
	var ship: MenuOption = MenuOption.make(540, TextRef.ui("ledger.cargo"))
	var item: MenuOption = MenuOption.make(0, TextRef.ui("supply.food"))
	for id: StringName in [LedgerSpec.SHIPS, LedgerSpec.ITEMS]:
		var menu: LedgerSpec = LedgerSpec.new(id, [])
		menu.ships.append(ship)
		menu.ship_types[ship.value] = 2
		menu.manifests[ship.value] = [LedgerSpec.Line.new(item.label, &"food", -1, 37, 50)]
		if id == LedgerSpec.ITEMS:
			menu.selected_ship = ship.value
			menu.options.append(item)
		else:
			menu.options.append(ship)
		await _open(menu)
		assert_has(_words(), "37")
		assert_has(_words(), "50")
		assert_eq(_view.rows().size(), 1)
		await RealInput.press(self, _view.rows()[0])
		assert_false(_ui.active)
	assert_eq([_answers[0].value, _answers[1].value], [540, 0])


func test_facility_discovery_lists_only_offer_permitted_ids() -> void:
	for id: StringName in [&"pub.waitress.story", &"world.discovery.report"]:
		_answers.clear()
		var options: Array[MenuOption] = [MenuOption.make(5, TextRef.ui("ledger.discovery"))]
		var menu: MenuSpec = MenuSpec.make(id, options)
		assert_true(A3Screens.covers(menu))
		await _open(menu)
		assert_eq(_view.rows().size(), 1)
		var action: Button = _view.find_child("Read", true, false) as Button
		var key: String = "ledger.tell" if id == &"pub.waitress.story" else "world.report"
		assert_eq(action.text, _ui.label(TextRef.ui(key)))
		await RealInput.press(self, action)
		assert_eq(_answers.size(), 1)
		assert_eq(_answers[0].value, 5)


func test_hover_does_not_switch_discovery_and_pad_moves_from_locked_row() -> void:
	var menu: LedgerSpec = LedgerSpec.new(LedgerSpec.DISCOVERIES, [])
	for id: int in 3:
		menu.options.append(MenuOption.make(id, TextRef.ui("ledger.discovery")))
	await _open(menu)
	await RealInput.move(get_tree(), get_viewport(), _view.rows()[1].get_global_rect().get_center())
	assert_eq(_view.current(), 0, "悬停发现物行不切换已锁定项")
	assert_true(_answers.is_empty())
	await _pad(JOY_BUTTON_DPAD_DOWN)
	assert_eq(_view.current(), 1)
	await _pad(JOY_BUTTON_A)
	assert_eq(_answers[0].value, 1)


func test_market_rate_scroll_click_keeps_position_and_hover_keeps_quotes() -> void:
	var options: Array[MenuOption] = []
	for cat: int in 10:
		options.append(MenuOption.make(cat, TextRef.ui("market.category_name", [cat, cat + 1])))
	var first: LedgerSpec = LedgerSpec.new(LedgerSpec.MARKET, options)
	first.initial_focus = 0
	first.statement = TextRef.ui("ledger.market")
	first.quotes.append(LedgerSpec.Line.new(TextRef.ui("ledger.market"), &"goods", 0, 100, 90))
	await _open(first)
	var scroll: ScrollContainer = _view.find_child("Choices", true, false) as ScrollContainer
	assert_not_null(scroll)
	var bar: VScrollBar = scroll.get_v_scroll_bar()
	scroll.scroll_vertical = int(bar.max_value)
	await wait_process_frames(2)
	var scrolled: int = scroll.scroll_vertical
	assert_gt(scrolled, 0, "长类别列表可向下滚动")
	var target: Button = _view.rows()[8]
	await RealInput.move(get_tree(), get_viewport(), target.get_global_rect().get_center())
	await wait_process_frames(1)
	assert_eq(_view.current(), 0, "悬停下方类别不切换当前项")
	assert_eq(scroll.scroll_vertical, scrolled, "悬停下方类别不引起列表跳滚")
	assert_not_null(_view.find_child("Table", true, false), "悬停不清空右侧已确认行情表")
	await RealInput.press(self, target)
	await wait_process_frames(2)
	assert_eq(_answers.size(), 1)
	assert_eq(_answers[0].value, 8, "滚轮下滚后点击命中精确的类别行")
	var second: LedgerSpec = LedgerSpec.new(LedgerSpec.MARKET, options)
	second.initial_focus = 8
	second.statement = TextRef.ui("ledger.market")
	second.quotes.append(LedgerSpec.Line.new(TextRef.ui("ledger.market"), &"goods", 1, 220, 180))
	await _open(second)
	await wait_process_frames(2)
	var after: ScrollContainer = _view.find_child("Choices", true, false) as ScrollContainer
	assert_eq(_view.current(), 8)
	assert_eq(after.scroll_vertical, scrolled, "点击下方类别刷新行情后保持原滚动位置不回弹")
	var rivets: RivetScroll = after.get_node("Rivets") as RivetScroll
	assert_false(rivets.can_on(), "触底状态向下铆扣灰掉")
	# 同倍率 UiScale.announce() 重排不得上跳一行。
	UiScale.announce()
	await wait_process_frames(4)
	var same_scale: ScrollContainer = _view.find_child("Choices", true, false) as ScrollContainer
	assert_eq(same_scale.scroll_vertical, scrolled, "同倍率重排不跳回上一行")
	assert_false((same_scale.get_node("Rivets") as RivetScroll).can_on(), "同倍率重排保持触底")
	# 真正变更缩放倍率（100% -> 125%）后仍保持触底且选中行可见。
	UiScale.configure(1.0, 125, Vector2(screen))
	UiScale.announce()
	await wait_process_frames(4)
	var scaled: ScrollContainer = _view.find_child("Choices", true, false) as ScrollContainer
	assert_false((scaled.get_node("Rivets") as RivetScroll).can_on(), "改倍率后保持触底不跳行")
	var row8: Rect2 = _view.rows()[8].get_global_rect()
	var view_rect: Rect2 = scaled.get_global_rect()
	assert_true(
		row8.position.y >= view_rect.position.y - 1.0 and row8.end.y <= view_rect.end.y + 1.0,
		"改倍率后选中类别仍在可见区"
	)
	_ui.cancel()


func test_discovery_detail_switches_from_left_column() -> void:
	var menu: LedgerSpec = LedgerSpec.new(LedgerSpec.DISCOVERIES, [])
	for id: int in [23, 42]:
		menu.options.append(MenuOption.make(id, TextRef.ui("ledger.discovery")))
	var run: Callable = func() -> void:
		for n: int in 2:
			var answer: Choice = await _ui.choose(menu)
			if answer.cancelled:
				return
			var detail: InfoPanelSpec = InfoPanelSpec.new()
			detail.id = &"fleet.information.discovery"
			detail.title = menu.options[0].label
			detail.discovery_id = answer.value
			menu.attach(detail, answer.value)
			await _ui.choose(detail)
	run.call()
	await wait_process_frames(5)
	await RealInput.press(self, _view.rows()[0])
	await wait_process_frames(4)
	var column: Node = (
		_view.find_child("Choices", true, false).find_children("*", "VBoxContainer", true, false)[0]
	)
	await RealInput.press(self, column.get_child(1) as Button)
	await wait_process_frames(4)
	assert_eq(_answers.size(), 3)
	if _answers.size() == 3:
		assert_true(_answers[1].cancelled)
		assert_eq(_answers[2].value, 42)
	assert_eq(_view.current(), 1)
	_ui.cancel()
