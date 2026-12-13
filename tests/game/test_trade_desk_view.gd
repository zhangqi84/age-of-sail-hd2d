# 验收：无（单货柜台，用户 2026-11-05 选买卖方向 B，界面新增）
extends HdReleaseTest

var host: GameUi
var art: ArtResolver
var window_size: Vector2i


func before_each() -> void:
	await super.before_each()
	GameInputActions.register()
	# 真实点击按视口拾取：窗口要和界面倍率同为 1920×1080，否则右半边的控件点不到。
	window_size = get_window().size
	get_window().size = Vector2i(1920, 1080)
	UiScale.configure(1.0, 100, Vector2(1920, 1080))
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


func _ship(uid: int, free: int) -> TradeDeskShip:
	var ship: TradeDeskShip = TradeDeskShip.new()
	ship.uid = uid
	ship.name = TextRef.ui("trade.buy")
	ship.capacity = 100
	ship.free = free
	ship.slots = 5
	return ship


func _row(key: int, price: int) -> TradeDeskRow:
	var row: TradeDeskRow = TradeDeskRow.new()
	row.key = key
	row.goods_id = key
	row.name = TextRef.ui("trade.buy")
	row.price = price
	row.rate = 38
	row.base_price = price
	return row


func _desk() -> TradeDeskSpec:
	var desk: TradeDeskSpec = TradeDeskSpec.start(&"market_buy")
	desk.money = 1000
	desk.rows = [_row(0, 40), _row(1, 300)]
	desk.ships = [_ship(1, 6), _ship(2, 20)]
	desk.ship = 1
	return desk


func _open(desk: TradeDeskSpec) -> Array[Choice]:
	var answers: Array[Choice] = []
	var ask: Callable = func() -> void: answers.append(await host.choose(desk))
	ask.call()
	await wait_process_frames(2)
	return answers


func _key(action: StringName) -> InputEventAction:
	var event: InputEventAction = InputEventAction.new()
	event.action = action
	event.pressed = true
	return event


func test_default_quantity_is_the_most_the_ship_and_purse_allow() -> void:
	var desk: TradeDeskSpec = _desk()
	await _open(desk)
	assert_true(host.trade_desk.visible)
	assert_eq(desk.quantity, 6, "舱位先到顶")
	host.trade_desk._pick_ship(2)
	assert_eq(desk.quantity, 20)
	host.trade_desk._pick(1)
	assert_eq(desk.quantity, 3, "现金先到顶")


func test_keys_move_goods_and_amount_and_confirm_answers_deal() -> void:
	var desk: TradeDeskSpec = _desk()
	var answers: Array[Choice] = await _open(desk)
	var view: TradeDeskView = host.trade_desk
	assert_true(view.handle_input(_key(&"app_left")))
	assert_eq(desk.quantity, 5)
	assert_true(view.handle_input(_key(&"app_down")))
	assert_eq(desk.selected, 1)
	assert_true(view.handle_input(_key(&"app_up")))
	view.handle_input(_key(&"app_confirm"))
	await wait_process_frames(1)
	assert_eq(answers.size(), 1)
	assert_eq(answers[0].value, TradeDeskSpec.DEAL)
	assert_false(view.visible)


func test_deal_is_off_for_blocked_row_and_full_ship() -> void:
	var desk: TradeDeskSpec = _desk()
	desk.rows[0].enabled = false
	desk.rows[0].reason = TextRef.ui("trade.buy")
	await _open(desk)
	assert_true(host.trade_desk._deal.disabled)
	assert_true(host.trade_desk._haggle.disabled)
	host.trade_desk._pick(1)
	assert_false(host.trade_desk._deal.disabled)


func test_haggle_stage_locks_goods_and_writes_the_offer() -> void:
	var desk: TradeDeskSpec = _desk()
	desk.stage = &"haggle"
	desk.asked = 40
	desk.say = TextRef.ui("trade.buy")
	var answers: Array[Choice] = await _open(desk)
	var view: TradeDeskView = host.trade_desk
	assert_eq(desk.offer, 34, "开价的八五折起")
	view.handle_input(_key(&"app_down"))
	assert_eq(desk.selected, 0, "讲价时不切货")
	view.handle_input(_key(&"app_page_up"))
	assert_eq(desk.offer, 24)
	await RealInput.press(self, view._deal)
	await wait_process_frames(1)
	assert_eq(answers[0].value, TradeDeskSpec.DEAL)


func test_original_item_text_is_joined_and_halfwidth() -> void:
	var desk: TradeDeskSpec = _desk()
	await _open(desk)
	var row: TradeDeskRow = _row(0, 1)
	row.desc_key = "item.desc.none"
	row.desc = TextRef.ui("trade.buy")
	assert_eq(host.trade_desk._item_desc(row), host.label(row.desc))
	row.desc = null
	assert_eq(host.trade_desk._item_desc(row), "")


func test_item_desc_prefers_the_written_override() -> void:
	var desk: TradeDeskSpec = _desk()
	await _open(desk)
	var row: TradeDeskRow = _row(0, 1)
	row.desc_key = "item.desc.original:item:23"
	row.desc = TextRef.ui("trade.buy")
	var written: String = host.label(TextRef.ui(row.desc_key))
	assert_ne(written, "ui:" + row.desc_key)
	assert_eq(host.trade_desk._item_desc(row), written)


func test_shop_desc_only_shows_when_the_text_exists() -> void:
	var desk: TradeDeskSpec = TradeDeskSpec.start(&"shop_buy")
	desk.bag_size = 20
	var row: TradeDeskRow = _row(0, 500)
	row.goods_id = -1
	row.rate = -1
	row.desc_key = "item.desc.none"
	desk.rows = [row]
	await _open(desk)
	for label: Label in host.trade_desk.find_children("*", "Label", true, false):
		assert_false(label.text.contains("item."), "没定稿的键不显示")


## RC-269：长说明要按纸面宽度换行；标签先按不换行的整行宽度撑开再开换行时，首行会越出纸面压到店员立绘上。
func test_long_shop_desc_wraps_inside_the_paper() -> void:
	var window: Vector2i = get_window().size
	get_window().size = Vector2i(1280, 720)
	UiScale.configure(1.0, 100, Vector2(1280, 720))
	var desk: TradeDeskSpec = TradeDeskSpec.start(&"shop_buy")
	desk.bag_size = 20
	var row: TradeDeskRow = _row(0, 500)
	row.goods_id = -1
	row.rate = -1
	row.desc_key = "item.desc.original:item:24"
	desk.rows = [row]
	await _open(desk)
	var written: String = host.label(TextRef.ui(row.desc_key))
	var body: Label = null
	for label: Label in host.trade_desk.find_children("*", "Label", true, false):
		if label.text == written:
			body = label
	assert_not_null(body, "说明正文在柜台上")
	if body == null:
		get_window().size = window
		return
	var k: float = host.trade_desk._k
	assert_true(body.size.x <= 628.0 * k + 1.0, "说明宽度不超过纸面栏宽：%s" % body.size)
	assert_true(body.get_line_count() >= 2, "长说明折成多行")
	get_window().size = window


## 门槛专项（只用鼠标通关）：点板面坐标，走视口分发的真实点击。
func _board_point(view: TradeDeskView, x: float, y: float) -> Vector2:
	return view._board.get_global_transform() * (Vector2(x, y) * view._k)


func test_mouse_picks_goods_steps_amount_and_deals() -> void:
	var desk: TradeDeskSpec = _desk()
	var answers: Array[Choice] = await _open(desk)
	var view: TradeDeskView = host.trade_desk
	var row: Control = view.find_child("TradeRow1", true, false) as Control
	assert_true(await RealInput.click_control(get_tree(), row), "点得到第二行货")
	assert_eq(desk.selected, 1, "点行换货")
	assert_eq(desk.quantity, 3)
	await RealInput.click(get_tree(), get_viewport(), _board_point(view, 661, 604))
	assert_eq(roundi(view._number.value), 2, "点“−”减一")
	await RealInput.click(get_tree(), get_viewport(), _board_point(view, 923, 604))
	assert_eq(roundi(view._number.value), 3, "点“＋”加一")
	assert_true(await RealInput.click_control(get_tree(), view._deal), "点得到“成交”")
	assert_eq(answers.size(), 1)
	if answers.size() == 1:
		assert_eq(answers[0].value, TradeDeskSpec.DEAL)


func test_mouse_buys_in_item_shop() -> void:
	var desk: TradeDeskSpec = TradeDeskSpec.start(&"shop_buy")
	desk.money = 5000
	desk.bag_size = 20
	var rows: Array[TradeDeskRow] = []
	for key: int in [0, 1]:
		var row: TradeDeskRow = _row(key, 500)
		row.goods_id = -1
		row.rate = -1
		rows.append(row)
	desk.rows = rows
	var answers: Array[Choice] = await _open(desk)
	var view: TradeDeskView = host.trade_desk
	var second: Control = view.find_child("TradeRow1", true, false) as Control
	assert_true(await RealInput.click_control(get_tree(), second), "点得到第二件道具")
	assert_eq(desk.selected, 1)
	assert_true(await RealInput.click_control(get_tree(), view._deal), "点得到“购买”")
	assert_eq(answers.size(), 1)
	if answers.size() == 1:
		assert_eq(answers[0].value, TradeDeskSpec.DEAL)


func test_mouse_back_gives_up() -> void:
	var desk: TradeDeskSpec = TradeDeskSpec.start(&"shop_buy")
	desk.money = 5000
	desk.bag_size = 20
	var row: TradeDeskRow = _row(0, 500)
	row.goods_id = -1
	row.rate = -1
	desk.rows = [row]
	var answers: Array[Choice] = await _open(desk)
	var back: Button = null
	for button: Button in host.trade_desk.find_children("*", "Button", true, false):
		if button.text == host.label(TextRef.ui("trade.back")):
			back = button
	assert_not_null(back, "有可见“返回”钮")
	assert_true(await RealInput.click_control(get_tree(), back))
	assert_eq(answers.size(), 1)
	if answers.size() == 1:
		assert_true(answers[0].cancelled, "点返回即放弃")


# RC-420：按下“成交”与松开之间来了界面倍率通知（倍率也变了），这次点击照样作答。
func test_rc420_deal_click_survives_scale_announce() -> void:
	var desk: TradeDeskSpec = _desk()
	var answers: Array[Choice] = await _open(desk)
	await ScaleClick.press_through_announce(self, host.trade_desk._deal, 125)
	await wait_process_frames(1)
	assert_eq(answers.size(), 1, "按着时来的倍率通知不吞点击")
	if not answers.is_empty():
		assert_eq(answers[0].value, TradeDeskSpec.DEAL)


func test_hover_changes_goods_without_dealing() -> void:
	var desk: TradeDeskSpec = _desk()
	var answers: Array[Choice] = await _open(desk)
	var row: Control = host.trade_desk.find_child("TradeRow1", true, false) as Control
	await RealInput.move(get_tree(), get_viewport(), row.get_global_rect().get_center())
	assert_eq(desk.selected, 1)
	assert_eq(desk.quantity, 3)
	assert_true(answers.is_empty())
