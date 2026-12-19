# 验收：无（#1899 码头一键补给，现代化界面）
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


func _key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var key: InputEventKey = InputEventKey.new()
		key.keycode = code
		key.physical_keycode = code
		key.pressed = pressed
		Input.parse_input_event(key)
		await wait_process_frames(2)


func _quick_spec(ships: int = 1) -> FleetSupplySpec:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	state.player.money = 42640
	state.player_fleet().ships[0].crew = 115
	state.party.water_percent = 100
	state.party.food_percent = 100
	var inv: ShipInventory = ShipRules.inventory(state, 2000)
	inv.water = 1508
	inv.food = 1044
	state.ship(2000).cargo_capacity = 2020
	for index: int in range(1, ships):
		var extra: Ship = Ship.new()
		extra.uid = 9000 + index
		extra.cargo_capacity = 210
		state.ships.append(extra)
		var member: FleetShip = FleetShip.new()
		member.slot = index
		member.ship_link = "ship"
		member.ship_uid = extra.uid
		member.activity = 1
		member.crew = 12
		state.player_fleet().ships.append(member)
		var inventory: ShipInventory = ShipInventory.new()
		inventory.ship_uid = extra.uid
		state.inventories.append(inventory)
	return FleetSupplySpec.create(FleetSupplyPlan.capture(state, 30))


func test_quick_modes_slider_details_and_confirm() -> void:
	var ui: GameUi = host
	var answer: Array[Choice] = []
	var spec: FleetSupplySpec = _quick_spec()
	var ask: Callable = func() -> void: answer.append(await ui.choose(spec))
	ask.call()
	await wait_process_frames(3)
	var view: FleetSupplyView = A3Screens.of(ui).fleet_supply
	assert_true(view.visible)
	var slider: HSlider = view.find_child("DaySlider", true, false)
	assert_eq(slider.value, 30.0)
	assert_false(view._balance.text.contains("-"), "超过 32767 金币仍显示正确余额")
	assert_true(view._balance.text.contains("3 "), "余额按金块和金币显示")
	slider.value = 60
	assert_eq(view._days, 60)
	await RealInput.press(self, view.find_child("Mode1", true, false) as Button)
	await wait_process_frames(2)
	assert_eq(view._mode, 1)
	assert_eq(view._cost.text, ui.label(TextRef.ui("harbor.quick.gold", [0])))
	await RealInput.press(self, view.find_child("Days10", true, false) as Button)
	assert_true(view._ok.disabled)
	await RealInput.press(self, view.find_child("Mode2", true, false) as Button)
	await wait_process_frames(2)
	await RealInput.press(self, view.find_child("Days30", true, false) as Button)
	await RealInput.press(self, view.find_child("Details", true, false) as Button)
	await wait_process_frames(2)
	assert_true(view._detail)
	await _key(KEY_ESCAPE)
	assert_false(view._detail)
	assert_true(ui.active)
	await RealInput.press(self, view._ok)
	await wait_process_frames(2)
	assert_eq(answer.size(), 1)
	if not answer.is_empty():
		assert_eq(answer[0].value, FleetSupplySpec.answer(2, 30))


func test_empty_hold_no_affordable_days_still_allows_water_tab() -> void:
	var ui: GameUi = host
	var answer: Array[Choice] = []
	var spec: FleetSupplySpec = _quick_spec()
	spec.plan.money = 0
	spec.plan.food = 0
	var ask: Callable = func() -> void: answer.append(await ui.choose(spec))
	ask.call()
	await wait_process_frames(3)
	var view: FleetSupplyView = A3Screens.of(ui).fleet_supply
	assert_eq(view._max_days, 0)
	await _key(KEY_0)
	assert_true(answer.is_empty(), "零上限时按 0 不能取消")
	assert_eq(view._note.get_theme_color(&"font_color"), FleetSupplyView.RED)
	assert_true(view._ok.disabled)
	assert_eq(view._cost.text, ui.label(TextRef.ui("harbor.quick.gold", [0])))
	await RealInput.press(self, view.find_child("Mode1", true, false) as Button)
	await wait_process_frames(2)
	assert_eq(view._days, 30)
	assert_false(view._ok.disabled)
	await _key(KEY_ESCAPE)
	assert_eq(answer.size(), 1)
	if not answer.is_empty():
		assert_true(answer[0].cancelled)


func test_ten_ships_page_without_changing_quote() -> void:
	var spec: FleetSupplySpec = _quick_spec(10)
	var ui: GameUi = host
	var ask: Callable = func() -> void: await ui.choose(spec)
	ask.call()
	await wait_process_frames(3)
	var view: FleetSupplyView = A3Screens.of(ui).fleet_supply
	var before: String = view._cost.text
	await RealInput.press(self, view.find_child("Details", true, false) as Button)
	await wait_process_frames(4)
	assert_true(view._pages.down.visible)
	assert_false(view._pages.scroll.get_v_scroll_bar().visible)
	await _key(KEY_DOWN)
	assert_true(view._pages.can_back())
	assert_false(view._pages.can_on())
	assert_eq(view._cost.text, before)
	await _key(KEY_UP)
	assert_false(view._pages.can_back())
	await _key(KEY_ESCAPE)
	await _key(KEY_ESCAPE)


func test_departure_action_on_blocked_checklist() -> void:
	var spec: ConfirmCardSpec = ConfirmCardSpec.checklist(
		TextRef.ui("harbor.check.title"),
		[ConfirmCardSpec.check(ConfirmCardSpec.MARK_OK, TextRef.ui("harbor.check.crew"))],
		TextRef.ui("confirm.ask"),
		true
	)
	spec.link = TextRef.ui("harbor.check.ration")
	spec.action = TextRef.ui("harbor.quick.open")
	var answer: Array[Choice] = []
	var ui: GameUi = host
	var ask: Callable = func() -> void: answer.append(await ui.choose(spec))
	ask.call()
	await wait_process_frames(3)
	var button: Button = ui.confirm_card.find_child("ChecklistSupply", true, false)
	assert_not_null(button)
	assert_true(await RealInput.click_control(get_tree(), button))
	await wait_process_frames(2)
	assert_eq(answer.size(), 1)
	if not answer.is_empty():
		assert_eq(answer[0].value, ConfirmCardSpec.ACTION)


func _type_char(ch: String) -> void:
	var code: int = ch.unicode_at(0)
	for pressed: bool in [true, false]:
		var key: InputEventKey = InputEventKey.new()
		key.keycode = code as Key
		key.physical_keycode = code as Key
		key.unicode = code if pressed else 0
		key.pressed = pressed
		Input.parse_input_event(key)
		await wait_process_frames(2)


func test_typed_days_updates_quote_and_submits_with_enter_or_click() -> void:
	for by_mouse: bool in [false, true]:
		var ui: GameUi = host
		var answer: Array[Choice] = []
		var spec: FleetSupplySpec = _quick_spec()
		var ask: Callable = func() -> void: answer.append(await ui.choose(spec))
		ask.call()
		await wait_process_frames(3)
		var view: FleetSupplyView = A3Screens.of(ui).fleet_supply
		var box: SpinBox = view.find_child("Days", true, false) as SpinBox
		var edit: LineEdit = box.get_line_edit()
		assert_true(await RealInput.click_control(get_tree(), edit))
		await _key(KEY_END)
		await _key(KEY_BACKSPACE)
		await _key(KEY_BACKSPACE)
		await _type_char("1")
		await _type_char("5")
		assert_eq(view._days, 15, "手输 15 天应实时更新目标天数")
		assert_eq(view._cost.text, ui.label(TextRef.ui("harbor.quick.gold", [2460])))
		if by_mouse:
			assert_true(await RealInput.click_control(get_tree(), view._ok))
		else:
			await _key(KEY_ENTER)
		await wait_process_frames(2)
		assert_eq(answer.size(), 1)
		if not answer.is_empty():
			assert_eq(answer[0].value, FleetSupplySpec.answer(0, 15), "确认应提交手输的 15 天")


func test_typed_out_of_range_and_blank_hold_before_submit_and_carry_to_detail() -> void:
	var ui: GameUi = host
	var answer: Array[Choice] = []
	var spec: FleetSupplySpec = _quick_spec()
	var ask: Callable = func() -> void: answer.append(await ui.choose(spec))
	ask.call()
	await wait_process_frames(3)
	var view: FleetSupplyView = A3Screens.of(ui).fleet_supply
	var box: SpinBox = view.find_child("Days", true, false) as SpinBox
	var edit: LineEdit = box.get_line_edit()
	assert_true(await RealInput.click_control(get_tree(), edit))
	await _key(KEY_END)
	await _key(KEY_BACKSPACE)
	await _key(KEY_BACKSPACE)
	await _type_char("9")
	await _type_char("9")
	await _type_char("9")
	await _key(KEY_ENTER)
	await wait_process_frames(2)
	assert_true(answer.is_empty(), "超上限输入应先夹紧并留在界面让玩家确认新报价")
	assert_eq(view._days, view._max_days)
	assert_true(await RealInput.click_control(get_tree(), edit))
	edit.select_all()
	await _key(KEY_BACKSPACE)
	assert_true(await RealInput.click_control(get_tree(), view._ok))
	await wait_process_frames(2)
	assert_true(answer.is_empty(), "清空输入框点击确认不应直接提交")
	assert_false(edit.text.strip_edges().is_empty(), "空输入纠正后应恢复显示")
	assert_true(await RealInput.click_control(get_tree(), edit))
	edit.select_all()
	await _type_char("2")
	await _type_char("0")
	await _key(KEY_PAGEDOWN)
	assert_true(view._detail)
	assert_eq(view._days, 20, "手输后切明细应沿用新天数")
	await _key(KEY_ENTER)
	await wait_process_frames(2)
	assert_eq(answer.size(), 1)
	if not answer.is_empty():
		assert_eq(answer[0].value, FleetSupplySpec.answer(0, 20))


func test_hints_switch_between_summary_and_detail() -> void:
	var ui: GameUi = host
	var spec: FleetSupplySpec = _quick_spec(10)
	var ask: Callable = func() -> void: await ui.choose(spec)
	ask.call()
	await wait_process_frames(3)
	var summary_hints: Dictionary = FacilityChrome.hints(ui)
	var kb_summary: Array = summary_hints.get(&"keyboard", [])
	var kb_summary_keys: Array[String] = []
	for item: Array in kb_summary:
		kb_summary_keys.append(str(item[1]))
	assert_true("←→" in kb_summary_keys)
	assert_true("PgUp/PgDn" in kb_summary_keys)
	await _key(KEY_PAGEDOWN)
	var detail_hints: Dictionary = FacilityChrome.hints(ui)
	var kb_detail: Array = detail_hints.get(&"keyboard", [])
	var kb_detail_keys: Array[String] = []
	var kb_detail_words: Array[String] = []
	for item: Array in kb_detail:
		kb_detail_keys.append(str(item[1]))
		kb_detail_words.append(str(item[2]))
	assert_false("←→" in kb_detail_keys, "明细页不应再提示左右调整")
	assert_true("↑↓" in kb_detail_keys)
	assert_true("PgUp/PgDn" in kb_detail_keys)
	assert_true(ui.label(TextRef.ui("hud.hint.page")) in kb_detail_words)
	assert_true(ui.label(TextRef.ui("harbor.quick.return")) in kb_detail_words)
	await _key(KEY_PAGEUP)
	var back_hints: Dictionary = FacilityChrome.hints(ui)
	var kb_back_keys: Array[String] = []
	for item: Array in back_hints.get(&"keyboard", []):
		kb_back_keys.append(str(item[1]))
	assert_true("←→" in kb_back_keys)
	await _key(KEY_ESCAPE)


func test_overflow_previews_limit_then_requires_second_click() -> void:
	var answers: Array[Choice] = []
	var ask: Callable = func() -> void: answers.append(await host.choose(_quick_spec()))
	ask.call()
	await wait_process_frames(3)
	var view: FleetSupplyView = A3Screens.of(host).fleet_supply
	await _type_char("6")
	await _type_char("0")
	await _type_char("0")
	assert_eq(view._days_box.get_line_edit().text, "600")
	assert_eq(view._days, view._max_days)
	assert_eq(roundi(view._slider.value), view._max_days)
	assert_true(view._days_box.has_meta(&"dirty_text"))
	assert_eq(view._note.get_theme_color(&"font_color"), FleetSupplyView.RED)
	assert_false(view._ok.disabled)
	assert_true(await RealInput.click_control(get_tree(), view._ok))
	assert_true(answers.is_empty())
	assert_eq(view._note.get_theme_color(&"font_color"), FleetSupplyView.INK)
	assert_eq(view._days_box.get_line_edit().get_theme_color(&"font_color"), FleetSupplyView.INK)
	assert_true(await RealInput.click_control(get_tree(), view._ok))
	assert_eq(answers.size(), 1)


func test_grouped_days_enter_keeps_limit_and_quote_until_second_confirm() -> void:
	var answers: Array[Choice] = []
	var ask: Callable = func() -> void: answers.append(await host.choose(_quick_spec()))
	ask.call()
	await wait_process_frames(3)
	var view: FleetSupplyView = A3Screens.of(host).fleet_supply
	var limit: int = view._max_days
	var edit: LineEdit = view._days_box.get_line_edit()
	NameText.focus(edit)
	edit.text = "10,000 " + view._days_box.suffix
	edit.text_changed.emit(edit.text)
	await wait_process_frames(2)
	var cost: String = view._cost.text
	assert_eq(view._days, limit)
	await _key(KEY_KP_ENTER)
	assert_true(answers.is_empty())
	if not answers.is_empty():
		return
	assert_eq(view._days, limit)
	assert_eq(roundi(view._days_box.value), limit)
	assert_eq(roundi(view._slider.value), limit)
	assert_eq(view._cost.text, cost)
	await _key(KEY_KP_ENTER)
	assert_eq(answers.size(), 1)
	if not answers.is_empty():
		assert_eq(answers[0].value, FleetSupplySpec.answer(0, limit))
