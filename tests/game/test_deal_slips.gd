# 验收：无（用户 11-26 成交卡铺开：交易所、补给、造船厂成交出同道具店那张居中大卡）
# 主导 11-26 补充：交易所连续同货累计箱数与金额，全卖同一键；金额为 0 不写“付”；卖出写“得”；
# 船卡排在命名、搬货、任命之后（核心层在流程末尾才发，见 test_deal_slip_events）；船名与船型相同只写一次。
extends HdReleaseTest

# 辅助函数放在用例之前（同 test_item_shop_feedback：避免单跑时的 RID 泄漏）。

var host: GameUi
var _art: ArtResolver


func before_each() -> void:
	await super.before_each()
	_art = HdMenuLayout.art
	HdMenuLayout.art = ArtResolver.new()
	host = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")


func after_each() -> void:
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


func _title(card: Dictionary) -> String:
	var title: String = card.get("title", "")
	return title


func _sub(card: Dictionary) -> String:
	var sub: String = card.get("sub", "")
	return sub


## 第二行期望文字：进账“+N 金币”，支出“−N 金币”（真减号）。
func _delta(value: int) -> String:
	var key: String = "notice.money_in" if value > 0 else "notice.money_out"
	return host.label(TextRef.ui(key, [DisplayFormat.purse(absi(value))]))


func test_goods_slips_count_up_boxes_and_money_on_two_lines() -> void:
	var ctx: FlowContext = _ctx()
	var feed: NoticeFeed = NoticeFeed.new()
	var goods: String = host.label(ctx.data.goods(0).name)
	var bought: GameEvent = _event(
		&"economy.goods_bought", {"goods_id": 0, "amount": 10, "money": 1200}
	)
	var first: Dictionary = feed.content(ctx, _label, bought)
	var line: String = host.label(TextRef.ui("notice.goods_bought", [goods, 10]))
	assert_eq(_title(first), line, "第一行只写得到什么，不带钱")
	assert_eq(_sub(first), _delta(-1200), "第二行只写金币增减")
	assert_true(_sub(first).begins_with("−"), "真减号，不是连字符")
	var gain: bool = first.get("gain", true)
	assert_false(gain, "花钱用深褐")
	assert_true(first.get("painter") is TradeSlipPainter, "同道具店居中大卡")
	var center: bool = first.get("center", false)
	var eager: bool = first.get("eager", false)
	assert_true(center and eager, "居中、柜台在场也立刻出")
	var second: Dictionary = feed.content(ctx, _label, bought)
	assert_string_contains(_title(second), " 20 ", "连续同货累计箱数")
	assert_eq(_sub(second), _delta(-2400), "金额合计")
	var sold: Dictionary = feed.content(
		ctx, _label, _event(&"economy.goods_sold", {"goods_id": 0, "amount": 4, "money": 400})
	)
	assert_string_contains(_title(sold), " 4 ", "改卖出重新计")
	assert_eq(_sub(sold), _delta(400), "卖出第二行写进账")
	var sold_gain: bool = sold.get("gain", false)
	assert_true(sold_gain, "进账用绿")
	assert_false(_title(sold).contains("，"), "第一行不带逗号")
	var sold_key: String = sold.get("merge", "")
	var bought_key: String = first.get("merge", "")
	assert_eq(sold_key, bought_key, "买卖同一合并键，只留最新一张")


func test_zero_money_drops_the_second_line() -> void:
	var ctx: FlowContext = _ctx()
	var feed: NoticeFeed = NoticeFeed.new()
	var free: Dictionary = feed.content(ctx, _label, _event(&"economy.supplied", {"money": 0}))
	assert_eq(_title(free), host.label(TextRef.ui("notice.supplied")))
	assert_eq(_sub(free), "", "金额为 0 不出第二行")
	var single: TradeSlipPainter = free["painter"]
	var two: TradeSlipPainter = TradeSlipPainter.new("补给完成", "−340 金币")
	assert_lt(single.aspect * single.width, two.aspect * two.width, "单行卡比两行矮")
	var paid: Dictionary = feed.content(ctx, _label, _event(&"economy.supplied", {"money": 340}))
	assert_eq(_sub(paid), _delta(-340))
	var inline: Dictionary = feed.content(
		ctx, _label, _event(&"economy.supplied", {"money": 340, "on_checklist": true})
	)
	assert_true(inline.is_empty(), "出航检查卡已显示本次花费，居中大卡不遮住续航")
	var desk: bool = paid.get("desk", true)
	assert_false(desk, "补给表关了才出，停整屏正中")
	var screen: bool = paid.get("screen", false)
	assert_true(screen, "不跟菜单，停整屏正中")


func test_shipyard_slips_name_the_ship_and_what_was_done() -> void:
	var ctx: FlowContext = _ctx()
	var feed: NoticeFeed = NoticeFeed.new()
	var repaired: Dictionary = feed.content(
		ctx, _label, _event(&"shipyard.repaired", {"name": "海燕", "money": 60})
	)
	assert_string_contains(_title(repaired), "海燕")
	assert_eq(_sub(repaired), _delta(-60))
	var guns: Dictionary = feed.content(
		ctx,
		_label,
		_event(
			&"shipyard.cannons_fitted",
			{"name": "海燕", "label": TextRef.ui("fleet.cannon_count"), "count": 2, "money": 720}
		)
	)
	assert_string_contains(_title(guns), " 2 ", "写本次门数")
	var cabins: Dictionary = feed.content(
		ctx, _label, _event(&"shipyard.cabins_refit", {"name": "海燕", "money": 0})
	)
	assert_eq(_title(cabins), host.label(TextRef.ui("notice.cabins_refit", ["海燕"])))


func test_ship_cards_write_type_once_when_unnamed_and_sale_adds_money() -> void:
	var ctx: FlowContext = _ctx()
	var feed: NoticeFeed = NoticeFeed.new()
	var type_ref: TextRef = TextRef.of(StringName(ctx.data.ship_type(0).name_text_id))
	var type_name: String = host.label(type_ref)
	var same: Dictionary = feed.content(
		ctx,
		_label,
		_event(
			&"shipyard.ship_acquired",
			{"name": type_ref, "type": type_ref, "type_id": 0, "money": 1400}
		)
	)
	var got: String = host.label(TextRef.ui("notice.item_granted")) + " " + type_name
	assert_eq(_title(same), got)
	assert_eq(_sub(same), _delta(-1400))
	var named: Dictionary = feed.content(
		ctx,
		_label,
		_event(
			&"shipyard.ship_acquired", {"name": "海燕", "type": type_ref, "type_id": 0, "money": 0}
		)
	)
	assert_eq(_title(named), host.label(TextRef.ui("notice.ship_acquired", [type_name, "海燕"])))
	var icons: Array = named.get("icons", [])
	var first_icon: StringName = icons[0]
	assert_eq(first_icon, &"ui:hd2d.icon.verb.buy_ship", "领新船用造新船金色图标")
	var sold: Dictionary = feed.content(
		ctx, _label, _event(&"shipyard.ship_sold", {"name": "海燕", "type_id": 0, "money": 5005})
	)
	assert_eq(_sub(sold), _delta(5005), "卖船第二行写进账")
