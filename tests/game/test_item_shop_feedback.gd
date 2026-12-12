# 验收：无（用户 11-26：道具店买成功没提示、看不出成没成，要弹“获得 ××”；主导定用现成的短讯卡）
# 买成功出“获得 ××”、卖出出“卖出 ××”，第二行写金币增减（用户 11-26 改两行；行首道具小图）；柜台菜单在场也立刻出，
# 用户 11-26 再定：居中压在交易区上、放大、轻微弹入，停 1.8 秒，点击或任意键立即收、不吃输入；
# 连买累计 ×N，柜台左下背包读数变了当帧闪金；柜台在场时左下按键提示条不出。
extends HdReleaseTest

# 辅助函数一律放在用例之前：单独跑本文件时，同样的函数按原顺序（辅助函数夹在用例之间）排，进程退出会报
# Font×3、DummyTexture×2 的 RID 泄漏（远端退出码 1），挪到前面就没有（11-26 二分，原因见 PR 说明）。

var host: GameUi
var _art: ArtResolver


func before_each() -> void:
	await super.before_each()
	GameInputActions.register()
	_art = HdMenuLayout.art
	HdMenuLayout.art = ArtResolver.new()
	host = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")


func after_each() -> void:
	if host.active:
		host.release_for_quit()
	HdMenuLayout.art = _art
	await get_tree().process_frame
	await super.after_each()


func _ctx() -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	return FlowContext.new(
		state, data, FacilityInteraction.new(), events, Services.for_state(state, data, events)
	)


func _event(type: StringName, data: Dictionary) -> GameEvent:
	var event: GameEvent = GameEvent.new()
	event.type = type
	event.data = data
	return event


func _label(ref: TextRef) -> String:
	return host.label(ref)


func _cards() -> NoticeCards:
	var cards: NoticeCards = NoticeCards.new()
	add_child_autofree(cards)
	cards.time_scale = 0.0
	cards.blocked = func() -> bool: return true
	return cards


func _slip(line: String) -> Dictionary:
	var slip: Dictionary = ItemSlipPainter.make(line, [] as Array[StringName])
	slip["merge"] = "item_trade"
	slip["hold"] = 1.5
	slip["eager"] = true
	return slip


func _until(condition: Callable) -> bool:
	for step: int in 240:
		if condition.call():
			return true
		await get_tree().process_frame
	return false


func _shop(used: int) -> TradeDeskSpec:
	var desk: TradeDeskSpec = TradeDeskSpec.start(&"shop_buy")
	desk.money = 5000
	desk.bag_size = 20
	desk.bag_used = used
	var row: TradeDeskRow = TradeDeskRow.new()
	row.key = 0
	row.goods_id = -1
	row.rate = -1
	row.name = TextRef.ui("trade.buy")
	row.price = 500
	desk.rows = [row]
	return desk


func _flashes() -> int:
	return host.trade_desk.find_children("Flash", "", true, false).size()


func test_feed_writes_got_and_sold_slips() -> void:
	var ctx: FlowContext = _ctx()
	var feed: NoticeFeed = NoticeFeed.new()
	var name: String = ItemSlipPainter.plain_name(host.label(TaskUi.item(ctx, 0)))
	var got: Dictionary = feed.content(
		ctx, _label, _event(&"economy.item_bought", {"item_id": 0, "money": 1200})
	)
	assert_true(got.get("painter") is ItemSlipPainter, "单行道具短讯")
	var title: String = got.get("title", "")
	assert_eq(title, host.label(TextRef.ui("notice.item_granted")) + " " + name)
	var icons: Array = got.get("icons", [])
	assert_eq(icons.size(), 2, "行首道具小图：先专属图后共用图")
	var eager: bool = got.get("eager", false)
	assert_true(eager, "柜台在场也立刻出")
	var painter: NoticeCardPainter = got["painter"]
	assert_eq(painter.hold_seconds(got), 1.8, "停 1.8 秒")
	var center: bool = got.get("center", false)
	assert_true(center, "居中压在交易区上")
	assert_true(got.get("painter") is TradeSlipPainter, "居中大卡")
	var sold: Dictionary = feed.content(
		ctx, _label, _event(&"economy.item_sold", {"item_id": 0, "money": 1200})
	)
	var line: String = sold.get("title", "")
	assert_eq(line, host.label(TextRef.ui("notice.item_sold", [name])), "用户 11-26：第一行不带钱")
	var money: String = sold.get("sub", "")
	assert_string_contains(money, "1,200", "第二行所得金额按顶栏写法")
	assert_true(money.begins_with("+"), "进账带加号")
	var paid: String = got.get("sub", "")
	assert_true(paid.begins_with("−") and paid.contains("1,200"), "买入也补第二行，真减号")
	var sold_key: String = sold.get("merge", "")
	var got_key: String = got.get("merge", "")
	assert_eq(sold_key, got_key, "买卖同一合并键")


## 同一件连买（类别 7 起的仪器等可重复持有）累计成 ×N，金额合计；换一件或改卖出就重新计。
func test_same_item_in_a_row_counts_up() -> void:
	var ctx: FlowContext = _ctx()
	var feed: NoticeFeed = NoticeFeed.new()
	var bought: GameEvent = _event(&"economy.item_bought", {"item_id": 0, "money": 1200})
	feed.content(ctx, _label, bought)
	var second: Dictionary = feed.content(ctx, _label, bought)
	var line: String = second.get("title", "")
	assert_true(line.ends_with(" ×2"), "连买第二件写 ×2")
	var third: Dictionary = feed.content(ctx, _label, bought)
	line = third.get("title", "")
	assert_true(line.ends_with(" ×3"), "第三件 ×3")
	var sold: Dictionary = feed.content(
		ctx, _label, _event(&"economy.item_sold", {"item_id": 0, "money": 600})
	)
	line = sold.get("title", "")
	assert_false(line.contains("×"), "改卖出重新计")
	sold = feed.content(ctx, _label, _event(&"economy.item_sold", {"item_id": 0, "money": 600}))
	line = sold.get("title", "")
	assert_string_contains(line, "×2")
	var money: String = sold.get("sub", "")
	assert_string_contains(money, "1,200", "连卖金额合计")


## 主导 11-26：卡宽按内容自适应，左右留不少于一个字宽；最长的句子也不超出上限、字不出卡。
func test_trade_card_width_follows_content() -> void:
	var short: TradeSlipPainter = TradeSlipPainter.new("获得 刺剑")
	var long_line: String = "卖出 葡萄牙私掠许可证，得 99 金块 9,999 金币"
	var long: TradeSlipPainter = TradeSlipPainter.new(long_line)
	assert_lt(short.card_size(1.0).x, long.card_size(1.0).x, "句子长卡就宽")
	assert_gte(short.card_size(1.0).x, TradeSlipPainter.MIN_WIDTH)
	assert_lte(long.card_size(1.0).x, TradeSlipPainter.MAX_WIDTH, "不超出上限")
	assert_almost_eq(short.card_size(1.0).y, TradeSlipPainter.HEIGHT, 0.5, "卡高固定")


func test_eager_slip_shows_over_a_menu_and_replaces_without_queue() -> void:
	var cards: NoticeCards = _cards()
	var note: Dictionary = NoteCardPainter.make("升级", [["说明", false]], "fame")
	note.erase("merge")
	cards.push(note)
	assert_eq(cards.slots.size(), 0, "普通短讯在菜单在场时照旧先等")
	cards._queue.clear()
	cards.push(_slip("获得 甲"))
	assert_eq(cards.slots.size(), 0, "成交当帧先不上屏（柜台正关了又开）")
	await wait_process_frames(1)
	assert_eq(cards.slots.size(), 1, "下一帧在柜台菜单在场时照样出")
	# 过了普通合并窗口（1 秒）再买一件：仍替换同一张，不排队。
	cards.slots[0].content["pushed_at"] = Time.get_ticks_msec() - 5000
	cards.push(_slip("获得 乙"))
	assert_eq(cards.slots.size(), 1)
	assert_eq(cards.pending(), 0, "不排长队")
	var shown: String = cards.slots[0].content.get("title", "")
	assert_eq(shown, "获得 乙", "换成最新一件")


func test_centered_slip_sits_mid_desk_lets_clicks_through_and_any_key_dismisses() -> void:
	var desk: Rect2 = Rect2(40, 160, 1240, 820)
	var rects: Array[Rect2] = [Rect2(), desk]
	var cards: NoticeCards = _cards()
	cards.avoid = func() -> Array[Rect2]: return rects
	var slip: Dictionary = _slip("获得 甲")
	slip["center"] = true
	cards.push(slip)
	await wait_process_frames(1)
	assert_eq(cards.slots.size(), 1)
	var card: Control = cards.slots[0].card
	var middle: Vector2 = card.get_global_rect().get_center()
	assert_almost_eq(middle.x, desk.get_center().x, 1.0, "水平居中于交易区")
	assert_almost_eq(middle.y, desk.get_center().y, 1.0, "垂直在交易区中部")
	assert_eq(card.mouse_filter, Control.MOUSE_FILTER_IGNORE, "不吃鼠标：下一次购买直接生效")
	var key: InputEventKey = InputEventKey.new()
	key.keycode = KEY_DOWN
	key.pressed = true
	get_viewport().push_input(key)
	await wait_process_frames(1)
	assert_eq(cards.slots.size(), 0, "任意键立即收起")


func test_streak_slips_stay_mid_desk_every_frame() -> void:
	# 主导 11-26：连买第 2、3 次时卡片中心 x 与第 1 次相同，逐帧（含合并后首帧）；成交那一刻柜台关了又开、量不到。
	var desk: Rect2 = Rect2(40, 160, 1240, 820)
	var rects: Array[Rect2] = [Rect2(), desk]
	var cards: NoticeCards = _cards()
	cards.time_scale = 1.0
	cards.blocked = func() -> bool: return false
	cards.avoid = func() -> Array[Rect2]: return rects
	await wait_process_frames(1)
	var xs: Array[float] = []
	for count: int in 3:
		rects[1] = Rect2()
		# 内容一次比一次宽（同真实的 ×2、×3），卡宽随之变：中心仍逐帧不动。
		var slip: Dictionary = _slip("获得 甲" + ("" if count == 0 else " ×%d" % (count + 1)))
		var line: String = slip["title"]
		slip["painter"] = TradeSlipPainter.new(line)
		slip["center"] = true
		slip["desk"] = true
		cards.push(slip)
		for frame: int in 3:
			await wait_process_frames(1)
			if frame == 1:
				rects[1] = desk
			assert_eq(cards.slots.size(), 1)
			xs.append(cards.slots[0].card.get_global_rect().get_center().x)
	for x: float in xs:
		assert_almost_eq(x, desk.get_center().x, 1.0, "每一帧都在柜台正中：%s" % [xs])


func test_last_sale_card_shows_with_desk_closed_and_keeper_line_waits() -> void:
	# 主导 11-26：卖掉最后一件柜台关了，卖出卡照样在屏幕中间出；店主“好像什么也没带呀”排在卡后。
	var cards: NoticeCards = _cards()
	cards.blocked = func() -> bool: return false
	cards.avoid = func() -> Array[Rect2]: return [Rect2(), Rect2(), Rect2()]
	var box: GameTextBox = GameTextBox.new()
	add_child_autofree(box)
	box.speed = 0
	var talk: GameInteraction = GameInteraction.new(host, box)
	talk.hold_text = cards.centered_busy
	var slip: Dictionary = _slip("卖出 甲，得 1 金币")
	slip["center"] = true
	cards.push(slip)
	var said: Array[bool] = [false]
	var speak: Callable = func() -> void:
		await talk.show_text(TextRef.ui("common.confirm"))
		said[0] = true
	speak.call()
	await wait_process_frames(2)
	assert_eq(cards.slots.size(), 1, "柜台关了卡照样出")
	var middle: Vector2 = cards.slots[0].card.get_global_rect().get_center()
	var screen: Vector2 = cards._safe().get_center()
	assert_almost_eq(middle.x, screen.x, 1.0, "不依附柜台，停在屏幕中间")
	assert_false(box.active, "卡还在时店主那句先等")
	cards._dismiss(cards.slots[0])
	assert_true(await _until(func() -> bool: return box.active), "卡收起后店主那句再出")
	box.dismiss()
	assert_true(await _until(func() -> bool: return said[0]))


func test_bag_reading_flashes_when_it_changes() -> void:
	var desk: TradeDeskSpec = _shop(3)
	var answers: Array[Choice] = []
	var ask: Callable = func() -> void: answers.append(await host.choose(desk))
	ask.call()
	await wait_process_frames(2)
	assert_eq(_flashes(), 0, "刚打开不闪")
	assert_eq(FacilityChrome.hints(host), {}, "柜台自带操作说明，左下提示条不出")
	assert_true(await click_control(host.trade_desk._deal), "点得到“购买”")
	assert_eq(answers.size(), 1)
	desk.bag_used = 4
	ask.call()
	await wait_process_frames(2)
	assert_eq(_flashes(), 1, "买成后背包读数闪金")
	# 闪金进行中（开始时刻取当下，不受服务器帧耗时影响）柜台再重建一次。
	host.trade_desk._bag_seen[2] = Time.get_ticks_msec()
	host.trade_desk._rebuild()
	assert_eq(_flashes(), 1, "闪金中柜台重建：接着闪，不随旧板删掉")
	await wait_seconds(0.5)
	assert_true(await click_control(host.trade_desk._deal), "再点“购买”")
	ask.call()
	await wait_process_frames(2)
	assert_eq(_flashes(), 0, "读数没变不再闪")
