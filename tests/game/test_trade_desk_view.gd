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


func test_hover_does_not_switch_locked_goods_and_click_locks() -> void:
	var desk: TradeDeskSpec = _desk()
	var answers: Array[Choice] = await _open(desk)
	var row0: Button = host.trade_desk.find_child("TradeRow0", true, false) as Button
	var row1: Button = host.trade_desk.find_child("TradeRow1", true, false) as Button
	await RealInput.move(get_tree(), get_viewport(), row1.get_global_rect().get_center())
	assert_eq(desk.selected, 0, "鼠标悬停其他商品不抢切当前锁定项")
	assert_true(answers.is_empty())
	assert_true(await RealInput.click_control(get_tree(), row1))
	await wait_process_frames(2)
	assert_eq(desk.selected, 1, "点击商品锁定为当前项")
	assert_eq(desk.quantity, 3)
	# 移向右侧按钮途经另一商品行时不得切走已锁定项。
	row0 = host.trade_desk.find_child("TradeRow0", true, false) as Button
	await RealInput.move(get_tree(), get_viewport(), row0.get_global_rect().get_center())
	assert_eq(desk.selected, 1, "鼠标移向成交卡途经其他商品仍保持锁定")
	assert_true(answers.is_empty())


func test_clerk_dialog_is_fixed_large_font_parchment_across_stages_and_sizes() -> void:
	for viewport: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		get_window().size = viewport
		for percent: int in [100, 125, 150]:
			UiScale.configure(1.0, percent, viewport)
			var desk: TradeDeskSpec = _desk()
			desk.say = TextRef.ui("trade.clerk_buy")
			await _open(desk)
			var view: TradeDeskView = host.trade_desk
			var box: Control = view.find_child("ClerkDialogue", true, false) as Control
			var plate_bg: Control = view.find_child("ClerkNameplateBg", true, false) as Control
			var plate: Label = view.find_child("ClerkNameplate", true, false) as Label
			var scroll: ScrollContainer = (
				view.find_child("TradeSayScroll", true, false) as ScrollContainer
			)
			var say: Label = view.find_child("TradeSay", true, false) as Label
			assert_not_null(box, "右侧独立羊皮纸对白框存在")
			assert_not_null(plate_bg, "名牌底板存在")
			assert_not_null(plate, "对白框名牌存在")
			assert_not_null(scroll, "正文滚动容器存在")
			assert_not_null(say, "固定大字号对白标签存在")
			var box_rect: Rect2 = box.get_global_rect()
			var view_rect: Rect2 = view.get_viewport_rect()
			assert_true(
				view_rect.encloses(box_rect), "%s %d%% 对白框不出视口：%s" % [viewport, percent, box_rect]
			)
			assert_lt(
				plate_bg.get_global_rect().end.y,
				scroll.get_global_rect().position.y - 1.0,
				"%s %d%% 名牌底边严格在正文上沿之上，绝不压入首行" % [viewport, percent]
			)
			assert_lt(
				plate.get_global_rect().end.y,
				scroll.get_global_rect().position.y - 1.0,
				"%s %d%% 名牌文字不侵入正文" % [viewport, percent]
			)
			var card_right: float = (
				(
					view._board.get_global_transform()
					* (Vector2(TradeDeskView.CARD.end.x, 0) * view._k)
				)
				. x
			)
			assert_gt(box_rect.position.x, card_right - 0.5, "对白框在成交卡右侧、不重叠")
			assert_eq(say.autowrap_mode, TextServer.AUTOWRAP_WORD_SMART, "对白正文自动换行")
			assert_eq(
				say.get_theme_font_size(&"font_size"),
				ceili(TradeDeskDialog.SPEECH_SIZE * view._k),
				"正文固定 30 号设计大字"
			)
			assert_gte(say.get_theme_font_size(&"font_size"), 20, "720p 下也清晰可读")
			# 市场买卖有对白时，剩余空舱标签仍保留，不被对白覆盖。
			assert_not_null(view._after)
			var expected_after: String = host.label(
				TextRef.ui("trade.free_after_buy", [desk.ships[0].free - desk.quantity])
			)
			assert_eq(view._after.text, expected_after, "剩余空舱不被对白覆盖")
			# 拒因高亮红色、且对白框位置完全不动。
			desk.rows[0].enabled = false
			desk.rows[0].reason = TextRef.ui("trade.buy")
			view._rebuild()
			await wait_process_frames(1)
			var reason_box: Control = view.find_child("ClerkDialogue", true, false) as Control
			var reason_say: Label = view.find_child("TradeSay", true, false) as Label
			assert_eq(reason_box.get_global_rect(), box_rect, "拒因态对白框不跳位")
			assert_eq(reason_say.get_theme_color(&"font_color"), TradeDeskView.BAD, "拒因红色高亮")
			var blocked_after: String = host.label(
				TextRef.ui("trade.free_after_buy", [desk.ships[0].free])
			)
			assert_eq(view._after.text, blocked_after, "拒因态也不盖住剩余空舱")
			# 讨价还价阶段：对白框仍在原位。
			desk.rows[0].enabled = true
			desk.rows[0].reason = null
			desk.stage = &"haggle"
			desk.asked = 40
			desk.say = TextRef.ui("trade.clerk_buy")
			view._rebuild()
			await wait_process_frames(1)
			var haggle_box: Control = view.find_child("ClerkDialogue", true, false) as Control
			assert_eq(haggle_box.get_global_rect(), box_rect, "讲价态对白框不跳位")
			host.release_for_quit()
			await wait_process_frames(1)
			# 道具店：商品说明与店员对白同时存在，互不覆盖且框位一致。
			var shop: TradeDeskSpec = TradeDeskSpec.start(&"shop_buy")
			shop.money = 5000
			shop.bag_size = 20
			shop.say = TextRef.ui("trade.clerk_shop_buy")
			var item: TradeDeskRow = _row(0, 500)
			item.goods_id = -1
			item.rate = -1
			item.desc_key = "item.desc.original:item:24"
			shop.rows = [item]
			await _open(shop)
			var shop_box: Control = (
				host.trade_desk.find_child("ClerkDialogue", true, false) as Control
			)
			var shop_say: Label = host.trade_desk.find_child("TradeSay", true, false) as Label
			assert_eq(shop_box.get_global_rect(), box_rect, "道具店对白框与交易所同位")
			assert_eq(shop_say.text, host.label(shop.say))
			var desc_text: String = host.label(TextRef.ui(item.desc_key))
			var labels: Array[Node] = host.trade_desk.find_children("*", "Label", true, false)
			assert_true(
				labels.any(func(node: Node) -> bool: return (node as Label).text == desc_text),
				"道具说明与店员对白并存，不被顶掉"
			)
			host.release_for_quit()
			await wait_process_frames(1)
	UiScale.configure(1.0, 100, Vector2(1920, 1080))


func test_shop_sell_buttons_clear_multiline_desc_and_long_dialog_scrolls() -> void:
	# 1) 道具卖出：两行说明同时存在“嫌价低”与“去换装备”时均不得与按钮相交。
	for equipped: bool in [false, true]:
		var shop: TradeDeskSpec = TradeDeskSpec.start(&"shop_sell")
		shop.money = 5000
		shop.say = TextRef.ui("trade.clerk_shop_sell")
		var item: TradeDeskRow = _row(0, 500)
		item.goods_id = -1
		item.rate = -1
		item.desc_key = "item.desc.original:item:24"
		item.can_haggle = not equipped
		item.tag_good = equipped
		item.enabled = not equipped
		if equipped:
			item.reason = TextRef.ui("trade.not_for_sale")
		shop.rows = [item]
		await _open(shop)
		var desc_text: String = host.label(TextRef.ui(item.desc_key))
		var body: Label = null
		for label: Label in host.trade_desk.find_children("*", "Label", true, false):
			if label.text == desc_text:
				body = label
		assert_not_null(body, "卖出页显示完整说明")
		var side_name: String = "TradeEquip" if equipped else "TradeHaggle"
		var side_btn: Button = host.trade_desk.find_child(side_name, true, false) as Button
		assert_not_null(side_btn, "次操作钮 %s 存在" % side_name)
		if body != null and side_btn != null:
			assert_false(
				body.get_global_rect().intersects(side_btn.get_global_rect()), "次操作钮不覆盖多行道具说明"
			)
		host.release_for_quit()
		await wait_process_frames(1)
	# 2) 超长 48 字店员名与 12 行对白：名牌不低于 16 px 且留悬停提示，讲价姓名不出成交卡，长文可滚不越界。
	var stress_name: String = "里斯本大交易所资深首席珠宝绸缎香料拍卖掌柜先生".repeat(2)
	var long_key: String = "ui:test.long_clerk_say"
	var zh_pack: Dictionary = host.text_service._packages["zh_Hans"]
	zh_pack[long_key] = {
		"text": "这批货物来路不凡，请听我细细说明其中缘由。\n".repeat(12),
		"controls": [],
	}
	host.facility_view.nameplate.text = stress_name
	var desk: TradeDeskSpec = _desk()
	desk.stage = &"haggle"
	desk.asked = 40
	desk.say = TextRef.of(StringName(long_key))
	await _open(desk)
	var box: Control = host.trade_desk.find_child("ClerkDialogue", true, false) as Control
	var plate_bg: Control = host.trade_desk.find_child("ClerkNameplateBg", true, false) as Control
	var plate: Label = host.trade_desk.find_child("ClerkNameplate", true, false) as Label
	var scroll: ScrollContainer = (
		host.trade_desk.find_child("TradeSayScroll", true, false) as ScrollContainer
	)
	var haggle_name: Label = host.trade_desk.find_child("HaggleSpeakerName", true, false) as Label
	assert_true(plate_bg.get_global_rect().encloses(plate.get_global_rect()), "压测长名严守名牌底框，不向外撑宽")
	assert_gte(plate.get_theme_font_size(&"font_size"), 16, "压测长名缩字不低于 16 px")
	assert_eq(plate.mouse_filter, Control.MOUSE_FILTER_PASS, "长名可悬停看全文")
	assert_eq(plate.tooltip_text, stress_name)
	var card_right: float = (
		(
			host.trade_desk._board.get_global_transform()
			* (Vector2(TradeDeskView.CARD.end.x, 0) * host.trade_desk._k)
		)
		. x
	)
	assert_lte(haggle_name.get_global_rect().end.x, card_right + 0.5, "讲价长姓名不出成交卡")
	assert_true(box.get_global_rect().encloses(scroll.get_global_rect()), "长文滚动框不出羊皮纸")
	var bar: VScrollBar = scroll.get_v_scroll_bar()
	assert_gt(bar.max_value, bar.page, "12 行长文触发滚动条")
	var stick: InputEventJoypadMotion = InputEventJoypadMotion.new()
	stick.axis = JOY_AXIS_RIGHT_Y
	stick.axis_value = 0.8
	assert_true(host.trade_desk.handle_input(stick), "手柄右摇杆可滚动长对白")
	assert_gt(scroll.scroll_vertical, 0)
	scroll.scroll_vertical = 0
	var drag: InputEventScreenDrag = InputEventScreenDrag.new()
	drag.position = scroll.get_global_rect().get_center()
	drag.relative = Vector2(0, -60)
	get_viewport().push_input(drag, true)
	await wait_process_frames(2)
	assert_gt(scroll.scroll_vertical, 0, "触屏上拖可滚动超长对白")
	host.facility_view.nameplate.text = ""
	zh_pack.erase(long_key)


## UX-016 + UX-004：数量框可编辑且支持直接键入数字、按 0 不取消整页；刚成交后暂不以红字余额不足盖过成功卡，再点原行才亮红。
func test_trade_number_accepts_digits_blocks_zero_cancel_and_just_dealt_defers_red_reason() -> void:
	var desk: TradeDeskSpec = _desk()
	desk.ship = 2
	var answers: Array[Choice] = await _open(desk)
	var view: TradeDeskView = host.trade_desk
	assert_true(view._number.visible and view._number.editable, "数量 SpinBox 可见且可编辑")
	var press_key := func(code: Key) -> InputEventKey:
		var ev: InputEventKey = InputEventKey.new()
		ev.keycode = code
		ev.physical_keycode = code
		ev.pressed = true
		return ev
	# 1) 未聚焦直接按 0：不取消整页，改为聚焦写入 0。
	var key_zero: InputEventKey = press_key.call(KEY_0)
	assert_true(view.handle_input(key_zero), "裸按 0 被数量框吸收，不穿透为取消")
	assert_true(view.visible)
	assert_true(answers.is_empty(), "按 0 不触发取消回答")
	# 2) 数量框与加减号、滑条热区在 720p/1080p × 100%/125%/150% 下严格互斥，点击框右缘内侧不误触加号。
	for viewport: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		get_window().size = viewport
		for percent: int in [100, 125, 150]:
			UiScale.configure(1.0, percent, viewport)
			var probe_desk: TradeDeskSpec = _desk()
			probe_desk.ship = 2
			await _open(probe_desk)
			var pv: TradeDeskView = host.trade_desk
			var steps: Array[BaseButton] = []
			for child: Node in pv._board.get_children():
				if child is BaseButton and child != pv._deal and child != pv._haggle:
					var btn: BaseButton = child as BaseButton
					if absf(btn.position.y - pv._number.position.y) < 30.0 * pv._k:
						steps.append(btn)
			steps.sort_custom(
				func(a: Control, b: Control) -> bool: return a.position.x < b.position.x
			)
			assert_eq(steps.size(), 2, "%s %d%% 有左右两个步进钮" % [viewport, percent])
			if steps.size() == 2:
				var r_minus: Rect2 = steps[0].get_global_rect()
				var r_box: Rect2 = pv._number.get_global_rect()
				var r_plus: Rect2 = steps[1].get_global_rect()
				var r_slider: Rect2 = pv._slider.get_global_rect()
				assert_lt(r_minus.end.x, r_box.position.x, "%s %d%% 减号与框互斥" % [viewport, percent])
				assert_lt(r_box.end.x, r_plus.position.x, "%s %d%% 框与加号互斥" % [viewport, percent])
				assert_lt(
					r_plus.end.x, r_slider.position.x, "%s %d%% 加号与滑条互斥" % [viewport, percent]
				)
				var before_v: int = roundi(pv._number.value)
				await RealInput.click(
					get_tree(), get_viewport(), Vector2(r_box.end.x - 4.0, r_box.get_center().y)
				)
				assert_eq(
					roundi(pv._number.value), before_v, "%s %d%% 点框右缘不误触加号" % [viewport, percent]
				)
	get_window().size = Vector2i(1280, 720)
	UiScale.configure(1.0, 100, Vector2i(1280, 720))
	# 3) 空值或越界输入后直接鼠标点击成交/议价：首击仅显示校正值并留在页面，再次点击才提交。
	var guard_desk: TradeDeskSpec = _desk()
	guard_desk.ship = 2
	var guard_answers: Array[Choice] = await _open(guard_desk)
	var gv: TradeDeskView = host.trade_desk
	var gedit: LineEdit = gv._number.get_line_edit()
	NameText.focus(gedit, false)
	gedit.text = ""
	gedit.text_changed.emit("")
	await RealInput.click_control(get_tree(), gv._deal)
	await wait_process_frames(2)
	assert_true(guard_answers.is_empty(), "清空数量后首击成交仅恢复数值，不直接按旧值成交")
	assert_eq(gedit.text, str(guard_desk.quantity))
	NameText.focus(gedit, false)
	gedit.text = "9999"
	gedit.text_changed.emit("9999")
	await RealInput.click_control(get_tree(), gv._haggle)
	await wait_process_frames(2)
	assert_true(guard_answers.is_empty(), "超上限输入后首击议价仅夹回上限，不直接提交")
	assert_eq(gedit.text, str(roundi(gv._number.max_value)))
	await RealInput.click_control(get_tree(), gv._deal)
	await wait_process_frames(1)
	assert_eq(guard_answers.size(), 1, "玩家看到校正结果后第二次点击成交正常提交")
	assert_eq(guard_answers[0].value, TradeDeskSpec.DEAL)
	# 4) 直接编辑合法值 15 后按确认提交成交，提交精确为 15。
	var valid_desk: TradeDeskSpec = _desk()
	valid_desk.ship = 2
	var valid_answers: Array[Choice] = await _open(valid_desk)
	var vv: TradeDeskView = host.trade_desk
	var edit: LineEdit = vv._number.get_line_edit()
	edit.text = "15"
	edit.text_changed.emit("15")
	assert_eq(valid_desk.quantity, 15, "键入 15 实时同步数量")
	assert_true(vv.handle_input(_key(&"app_confirm")))
	await wait_process_frames(1)
	assert_eq(valid_answers.size(), 1)
	assert_eq(valid_answers[0].value, TradeDeskSpec.DEAL)
	assert_eq(valid_desk.quantity, 15)
	# 5) UX-004：刚成交且同货余额不足时，首帧不亮红字拒因；玩家再点该行后亮红。
	var post: TradeDeskSpec = _desk()
	post.rows[0].enabled = false
	post.rows[0].reason = TextRef.ui("market.insufficient_price")
	post.just_dealt = true
	await _open(post)
	var say: Label = host.trade_desk.find_child("TradeSay", true, false) as Label
	assert_ne(say.get_theme_color(&"font_color"), TradeDeskView.BAD, "刚成交首帧不亮红字拒购")
	host.trade_desk._pick(0)
	say = host.trade_desk.find_child("TradeSay", true, false) as Label
	assert_eq(say.get_theme_color(&"font_color"), TradeDeskView.BAD, "再次点击买不起的货才亮红字提示")


func test_trade_overflow_reprices_before_first_click() -> void:
	var desk: TradeDeskSpec = _desk()
	var answers: Array[Choice] = await _open(desk)
	var view: TradeDeskView = host.trade_desk
	var edit: LineEdit = view._number.get_line_edit()
	NameText.focus(edit)
	for raw: String in ["2", "20"]:
		edit.text = raw
		edit.text_changed.emit(raw)
	assert_eq(desk.quantity, 6)
	assert_eq(roundi(view._slider.value), 6)
	await RealInput.press(self, view._deal)
	assert_true(answers.is_empty())
	await RealInput.press(self, view._deal)
	assert_eq(answers.size(), 1)


## UX-051：原版长武器名、护甲及非装备，在两档窗口、两套文字和买卖两页均不撑破标签。
func test_shop_equipment_labels_fit_real_names_and_grades() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		pending("需要原版道具名称与品级文本")
		return
	var data: GameData = GameData.load_from(directory)
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	var ctx: FlowContext = FlowContext.new(
		state, data, FacilityInteraction.new(), events, Services.for_state(state, data, events)
	)
	host.text_service = TextService.load_from(directory.path_join("text"))
	host.text_service._load_directory("res://content/text/ui", true)
	state.party.item_ids.fill(-1)
	var ids: Array[int] = [7, 17, 21, 11, 19]
	for index: int in ids.size():
		var id: int = data.id_of(StringName("original:item:%d" % ids[index]))
		state.party.item_ids[index] = id
		ItemUseRules.item_state(state, id).equipped = index >= 3
	state.calendar.tick = 0
	state.port(0).shop_item_ids = state.party.item_ids.slice(0, 3)
	for viewport: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		await use_size(viewport)
		for locale: StringName in [&"zh_Hans", &"zh_Hant"]:
			host.text_service.set_locale(locale)
			for mode: StringName in [&"shop_buy", &"shop_sell"]:
				var desk: TradeDeskSpec = TradeDeskSpec.start(mode)
				if desk.buying():
					TradeDeskRows.shop_buy(ctx, 0, desk)
				else:
					TradeDeskRows.shop_sell(ctx, desk)
				await _open(desk)
				var view: TradeDeskView = host.trade_desk
				for index: int in desk.rows.size():
					view._pick(index)
					await wait_process_frames(2)
					var row: TradeDeskRow = desk.row()
					var shelf: Label = (
						view.find_child("TradeRow%d" % index, true, false).get_node_or_null(
							^"ShelfGrade"
						)
						as Label
					)
					var detail: Label = view._board.get_node(^"ItemKind")
					var compare: Label = view._board.get_node_or_null(^"GearCompare") as Label
					if index == 2:
						assert_null(shelf)
						assert_null(compare)
						assert_eq(detail.text, host.label(row.category))
						continue
					if index >= 3:
						assert_eq(row.tag.id, &"ui:trade.equipped")
						assert_null(compare)
						assert_eq(shelf.text, detail.text)
						assert_string_contains(shelf.text, host.label(row.grade))
						assert_false(TextFit.overflows(shelf))
						continue
					var worn: ItemDef = data.item(state.party.item_ids[index + 3])
					assert_string_contains(compare.text, host.label(worn.name))
					assert_string_contains(compare.text, host.label(TextRef.ui("trade.weaker")))
					for line: Label in [shelf, detail]:
						assert_string_contains(line.text, host.label(row.category))
						assert_string_contains(line.text, host.label(row.grade))
						assert_false(line.text.contains("dos-zh:"))
					for line: Label in [shelf, detail, compare]:
						assert_false(line.text.contains("ui:"))
						assert_false(TextFit.overflows(line), line.text)
						var room: float = 258.0 if line == shelf else 328.0
						assert_lte(line.size.x, room * view._k + 1.0, line.text)
				host.release_for_quit()
				await wait_process_frames(1)
