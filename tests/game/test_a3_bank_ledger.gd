# 验收：无（A3 ⑤ 银行，定稿帧 08 银-01／银-03：常驻账本卡加账本卡下的金额输入区）
# 1280×720 与 1920×1080：银行设施里账本卡在命令列右侧，写现金（金块与金币）、欠款（警示红）、可再贷、两种月息；
# 金额输入卡贴在账本卡下方、同宽，整张在画面内且不压对白框；成交后账本数字当帧刷新并闪金边。
# 真实输入：鼠标点“加”和“确认”、手柄 Y 直达上限再按 A，都能答出数额；离开银行账本卡收起。
extends HdReleaseTest

var original_size: Vector2i
var _answer: Choice = null


func before_each() -> void:
	await super.before_each()
	original_size = get_window().size
	_answer = null


func after_each() -> void:
	await super.after_each()
	get_window().size = original_size
	UiScale.configure(1.0, 100, Vector2(original_size))
	await get_tree().process_frame


func _context() -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	return FlowContext.new(
		state,
		data,
		ScriptedInteraction.new([], fail_test),
		events,
		Services.for_state(state, data, events)
	)


func _host(window: Vector2i, ctx: FlowContext, facility: StringName = &"bank") -> GameUi:
	get_window().size = window
	await get_tree().process_frame
	UiScale.configure(1.0, 100, get_viewport().get_visible_rect().size)
	var host: GameUi = GameUi.new()
	host.text_service = TextService.load_from("res://content/text")
	add_child_autofree(host)
	BankLedger.attach(host.facility_view, ctx)
	_present(host, ctx, facility)
	await wait_process_frames(2)
	return host


## 与宿主 present_facility 一样：每次快照变了就重开设施（顶栏资金跟着变）。
func _present(host: GameUi, ctx: FlowContext, facility: StringName) -> void:
	host.facility_view.open_facility(
		ArtResolver.new(), facility, 0, "威尼斯", "银行", "1522年5月17日 10:00", ctx.state.player.money
	)


func _ledger(host: GameUi) -> BankLedger:
	return BankLedger.find(host.facility_view)


func _debt(ctx: FlowContext, money: int, hundreds: int) -> void:
	ctx.state.player.money = money
	ctx.state.player.bank_hundreds = hundreds
	ctx.state.player.bank_remainder = 0


func test_ledger_rows_and_place_at_both_sizes() -> void:
	for window: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		var ctx: FlowContext = _context()
		_debt(ctx, 24580, -30)
		var host: GameUi = await _host(window, ctx)
		var ledger: BankLedger = _ledger(host)
		var why: String = str(window)
		assert_not_null(ledger, why)
		assert_true(ledger.is_visible_in_tree(), "%s 银行里账本卡常驻" % why)
		assert_eq(ledger.value_text(&"cash"), host.label(DisplayFormat.purse(24580)), "现金拆金块金币")
		assert_eq(ledger.name_text(&"balance"), host.label(TextRef.ui("facility.bank.debt")))
		assert_eq(ledger.value_text(&"balance"), host.label(TextRef.ui("money.coins", [3000])))
		assert_eq(ledger.value_color(&"balance"), ConfirmCardView.SHORT_INK, "欠款用警示红")
		var limit: int = ctx.services.economy.bank_ledger()["limits"][BankRules.BORROW]
		assert_eq(
			ledger.value_text(&"credit"), host.label(TextRef.ui("money.coins", [maxi(limit, 0)]))
		)
		var view: FacilityView = host.facility_view
		var k: float = view.layout_scale() / 1.5
		var rect: Rect2 = ledger.get_global_rect()
		var expected: Vector2 = view.design_area().position + BankLedger.RECT.position * k
		assert_almost_eq(rect.position, expected, Vector2.ONE, "%s 位置照定稿帧" % why)
		var screen: Rect2 = Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size)
		assert_true(screen.encloses(rect), "%s 账本卡在画面内" % why)
		assert_false(rect.intersects(view.menu_area(false)), "%s 不压命令列" % why)
		assert_false(rect.intersects(view.dialogue.get_global_rect()), "%s 不压对白框" % why)
		for label: Label in ledger.find_children("*", "Label", true, false):
			assert_false(TextFit.overflows(label), "%s %s 放得下" % [why, label.text])
		host.queue_free()
		await get_tree().process_frame


func test_number_card_sits_under_ledger_with_live_line() -> void:
	for window: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		var ctx: FlowContext = _context()
		_debt(ctx, 5000, 0)
		var host: GameUi = await _host(window, ctx)
		var economy: EconomyService = ctx.services.economy
		var line: Callable = func(amount: int) -> String:
			var plan: Dictionary = economy.bank_preview(BankRules.BORROW, amount)
			var balance: int = plan["balance_after"]
			return "%d" % absi(balance)
		# 测试只装界面文本包，读不到原版菜单名，标题写字面量（与“贷  款”同宽）。
		HdNumberInput.heading = "贷款"
		HdNumberInput.status = host.label(TextRef.ui("facility.say.bank.borrow_ask"))
		HdNumberInput.result_text = line
		_ask(host, 9000)
		await wait_process_frames(4)
		var why: String = str(window)
		var ledger: Rect2 = _ledger(host).get_global_rect()
		var card: Rect2 = host._panel.get_global_rect()
		var k: float = host.facility_view.layout_scale() / 1.5
		assert_almost_eq(card.position.x, ledger.position.x, 1.0, "%s 与账本卡左对齐" % why)
		assert_almost_eq(card.size.x, ledger.size.x, 2.0, "%s 与账本卡同宽" % why)
		assert_almost_eq(card.position.y, ledger.end.y + BankLedger.GAP * k, 1.0, "%s 贴在账本卡下" % why)
		var screen: Rect2 = Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size).grow(0.5)
		assert_true(screen.encloses(card), "%s 金额卡在画面内" % why)
		assert_false(
			card.intersects(host.facility_view.dialogue.get_global_rect()),
			(
				"%s 不压对白框：账本 %s 金额卡 %s 对白框 %s"
				% [why, ledger, card, host.facility_view.dialogue.get_global_rect()]
			)
		)
		var plate: Label = host.facility_view.nameplate
		if plate.visible:
			assert_false(card.intersects(plate.get_global_rect()), "%s 不压名牌 %s" % [why, card])
		assert_false(host._title.visible, "%s 问句在标题行右侧，列表不重复" % why)
		var result: Label = host._list.find_child("Result", true, false) as Label
		assert_not_null(result, "%s 有借后欠款一行" % why)
		host._number.value = 500
		assert_eq(result.text, "500", "随数额即时更新（借 500 后欠 500）")
		host.cancel()
		await _until_answer()
		host.queue_free()
		await get_tree().process_frame


func test_ledger_refreshes_and_flashes_after_transaction() -> void:
	var ctx: FlowContext = _context()
	_debt(ctx, 5000, 0)
	var host: GameUi = await _host(Vector2i(1280, 720), ctx)
	var ledger: BankLedger = _ledger(host)
	assert_eq(ledger.name_text(&"balance"), host.label(TextRef.ui("facility.bank.savings")))
	assert_false(ledger.flashing())
	var deal: Dictionary = ctx.services.economy.bank_transaction(
		BankRules.BORROW, 500, ctx.services.economy.hero_rank()
	)
	var committed: bool = deal["committed"]
	assert_true(committed, "借款成交")
	_present(host, ctx, &"bank")
	assert_eq(ledger.value_text(&"balance"), host.label(TextRef.ui("money.coins", [500])))
	assert_eq(ledger.name_text(&"balance"), host.label(TextRef.ui("facility.bank.debt")))
	assert_eq(ledger.value_text(&"cash"), host.label(DisplayFormat.purse(5500)), "当帧刷新")
	assert_true(ledger.flashing(), "数字变了闪金边")
	_present(host, ctx, &"church")
	await get_tree().process_frame
	assert_false(ledger.is_visible_in_tree(), "别的设施不显示账本卡")
	_present(host, ctx, &"bank")
	assert_true(ledger.visible)
	host.facility_view.close_facility()
	assert_false(ledger.visible, "离开设施收起")


func test_mouse_plus_then_confirm_answers_amount() -> void:
	var ctx: FlowContext = _context()
	_debt(ctx, 5000, 0)
	var host: GameUi = await _host(Vector2i(1280, 720), ctx)
	_ask(host, 9000)
	await wait_process_frames(4)
	var row: Node = host._list.find_child("NumberRow", true, false)
	var plus: Button = row.get_child(row.get_child_count() - 1) as Button
	assert_true(await RealInput.click_control(get_tree(), plus), "点得到“加”")
	assert_eq(int(host._number.value), 1)
	var confirm: Button = _confirm(host)
	assert_true(await RealInput.click_control(get_tree(), confirm), "点得到“确认”")
	assert_true(await _until_answer())
	assert_false(_answer.cancelled)
	assert_eq(_answer.value, 1)


func test_gamepad_max_then_accept_answers_limit() -> void:
	var ctx: FlowContext = _context()
	_debt(ctx, 5000, 0)
	var host: GameUi = await _host(Vector2i(1280, 720), ctx)
	_ask(host, 9000)
	await wait_process_frames(4)
	_press(_event(&"app_stop"))
	await wait_process_frames(2)
	assert_eq(int(host._number.value), 9000, "Y 直达上限")
	_press(_event(&"app_confirm"))
	assert_true(await _until_answer())
	assert_false(_answer.cancelled)
	assert_eq(_answer.value, 9000)


func _ask(host: GameUi, limit: int) -> void:
	_answer = null
	var waiter: Callable = func() -> void:
		_answer = await host.input_number(TextRef.ui("facility.say.bank.borrow_ask"), 0, limit)
	waiter.call()


func _confirm(host: GameUi) -> Button:
	var wanted: String = host.label(TextRef.ui("common.confirm"))
	for button: Button in host._list.find_children("*", "Button", true, false):
		if button.text == wanted:
			return button
	return null


func _until_answer() -> bool:
	for frame: int in 30:
		if _answer != null:
			return true
		await get_tree().process_frame
	return _answer != null


func _event(action: StringName) -> InputEvent:
	var event: InputEventJoypadButton = InputEventJoypadButton.new()
	event.button_index = GameInputActions.BUTTONS[action]
	return event


func _press(source: InputEvent) -> void:
	assert_not_null(source, "动作表里有手柄键")
	if source == null:
		return
	for pressed: bool in [true, false]:
		var event: InputEventJoypadButton = source.duplicate() as InputEventJoypadButton
		event.pressed = pressed
		get_viewport().push_input(event)


## 银-03 左下提示条：账本卡在场的数量输入按设备给数量、一档、最大、确认、返回；别处数量框不给。
## 键盘提示写“0–9 数量”：数字键真能键入（数量框不接上下键，提示不写 ↑↓）。
func test_amount_hints_and_keyboard_step() -> void:
	var ctx: FlowContext = _context()
	_debt(ctx, 5000, 0)
	var host: GameUi = await _host(Vector2i(1280, 720), ctx)
	_ask(host, 9000)
	await wait_process_frames(4)
	var sets: Dictionary = FacilityChrome.hints(host)
	var pad: Array = sets.get(&"controller", [])
	var actions: Array = pad.map(func(group: Array) -> String: return group[2])
	for key: String in ["number.hint.amount", "number.hint.max"]:
		assert_has(actions, host.label(TextRef.ui(key)), "手柄提示有 %s" % key)
	var step: TextRef = TextRef.ui("number.hint.step", [host.number_big_step()])
	assert_has(actions, host.label(step), "肩键写快速增减的步长")
	var mouse: Array = sets.get(&"mouse", [])
	var keys: Array = sets.get(&"keyboard", [])
	assert_eq(mouse.size(), 3)
	assert_eq(keys.size(), 3)
	FacilityChrome.show_hints(host.facility_view, sets)
	await get_tree().process_frame
	assert_true(host.facility_view.key_hints.is_visible_in_tree(), "提示条显示")
	var edit: LineEdit = host._number.get_line_edit()
	edit.grab_focus()
	edit.select_all()
	for pressed: bool in [true, false]:
		var key: InputEventKey = InputEventKey.new()
		key.keycode = KEY_7
		key.physical_keycode = KEY_7
		key.unicode = 55
		key.pressed = pressed
		get_viewport().push_input(key)
		await get_tree().process_frame
	assert_eq(edit.text, "7", "键盘直接键入数额")
	host.cancel()
	await _until_answer()
	_present(host, ctx, &"church")
	host.facility_view.close_facility()
	var plain: GameUi = await _host(Vector2i(1280, 720), ctx, &"church")
	_ask(plain, 50)
	await wait_process_frames(4)
	assert_eq(FacilityChrome.hints(plain), {}, "别处数量框照旧不给提示条")
	plain.cancel()
	await _until_answer()


func test_keyboard_live_preview_and_maximum() -> void:
	var ctx: FlowContext = _context()
	_debt(ctx, 5000, 0)
	var host: GameUi = await _host(Vector2i(1280, 720), ctx)
	HdNumberInput.result_text = func(v: int) -> String: return str(v)
	HdNumberInput.total_text = func(v: int) -> String: return str(2 * v)
	_ask(host, 401)
	await wait_process_frames(4)
	host._number.get_line_edit().release_focus()
	var zero: InputEventKey = InputEventKey.new()
	zero.keycode = KEY_0
	zero.unicode = 48
	zero.pressed = true
	get_viewport().push_input(zero)
	await wait_process_frames(2)
	assert_true(host.active, "数字 0 不触发取消")
	var edit: LineEdit = host._number.get_line_edit()
	edit.text = "123"
	edit.text_changed.emit(edit.text)
	var slider: HSlider = host._list.find_children("*", "HSlider", true, false)[0]
	assert_eq(roundi(slider.value), 123)
	assert_eq((host._list.get_node(^"Total") as Label).text, "246")
	assert_eq((host._list.get_node(^"Result") as Label).text, "123")
	# RCW-0285：失焦后左右键仍可步进，编辑态左右键只移动插入点。
	edit.release_focus()
	var expected: Array[int] = [122, 123, 133, 123, 401, 0]
	for code: Key in [KEY_LEFT, KEY_RIGHT, KEY_PAGEUP, KEY_PAGEDOWN, KEY_END, KEY_HOME]:
		var key: InputEventKey = InputEventKey.new()
		key.keycode = code
		key.pressed = true
		get_viewport().push_input(key)
		var amount: int = expected.pop_front()
		assert_eq(roundi(host._number.value), amount)
	assert_eq(host._number.value, 0.0)
	await wait_process_frames(3)
	assert_true(await RealInput.click_control(get_tree(), edit))
	await wait_process_frames(2)
	await RealInput.type_digits(host._number, "402")
	assert_eq(edit.text, "402")
	assert_true((host._list.get_node(^"OverMax") as Label).visible)
	await RealInput.press(self, host._list.find_child("Maximum", true, false) as Button)
	assert_false((host._list.get_node(^"OverMax") as Label).visible)
	assert_false(host._number.has_meta(&"dirty_text"))
	assert_eq(host._number.value, 401.0)
	host.cancel()
	await _until_answer()
