# 用户 11-26 成交卡铺开（同 RC-401 道具店居中大卡）：交易所、补给、造船厂各成交点的居中大卡。
# 行首图＋文字，停 TRADE_HOLD 秒，点击或任意键收起。柜台还会重开（交易所没卖空、还能买）停柜台正中，
# 否则停整屏正中。连续同货（同向）累计箱数与金额。只拼内容，不改状态。
# 用户 11-26 两行：第一行只写得到什么，第二行只写金币增减；金额为 0 不出第二行。
# 行首一律用金色界面图标（同货物、道具的视觉分量，主导 11-26），先专属图后通用图。
class_name DealSlips
extends RefCounted

## 交易所连买连卖累计的间隔上限（毫秒），同道具店。
const STREAK_MS: int = 2000
## 造船厂各项卡的合并键：连着改造只留最新一张，不排长队。
const MERGE: String = "deal_trade"

## 交易所当前一串：key（货物与方向）、at（毫秒）、count（箱数）、money。
var _streak: Dictionary = {}


## 事件对应的卡片；不是成交事件返回空。
func content(ctx: FlowContext, label: Callable, type: StringName, data: Dictionary) -> Dictionary:
	if type == &"economy.goods_bought" or type == &"economy.goods_sold":
		return _goods(ctx, label, data, type == &"economy.goods_sold")
	var money: int = data.get("money", 0)
	var line: String = ""
	var icons: Array[StringName] = []
	match type:
		&"economy.supplied":
			# 从出航入口返回后，检查卡已写明本次花费，避免居中成交卡遮住新天数。
			if data.get("on_checklist", false):
				return {}
			line = label.call(TextRef.ui("notice.supplied"))
			icons = [&"ui:hd2d.icon.verb.supply"]
		&"shipyard.repaired":
			line = label.call(TextRef.ui("notice.repaired", [_name(label, data)]))
			icons = [&"ui:hd2d.icon.verb.repair"]
		&"shipyard.figurehead_fitted":
			var head: String = _text(label, data, "label")
			line = label.call(TextRef.ui("notice.figurehead_fitted", [_name(label, data), head]))
			var index: int = data.get("figurehead", -1)
			icons = [&"ui:hd2d.icon.verb.figurehead", StringName("modern:figurehead:%d" % index)]
		&"shipyard.cannons_fitted":
			var count: int = data.get("count", 0)
			var gun: String = _text(label, data, "label")
			line = label.call(TextRef.ui("notice.cannons_fitted", [_name(label, data), gun, count]))
			icons = [&"ui:hd2d.icon.verb.cannon", &"ui:hd2d.icon.status.cannon"]
		&"shipyard.cabins_refit":
			line = label.call(TextRef.ui("notice.cabins_refit", [_name(label, data)]))
			icons = [&"ui:hd2d.icon.verb.cabin", &"ui:hd2d.icon.verb.refit"]
		&"shipyard.ship_acquired":
			line = _acquired(label, data)
			var used: bool = data.get("used", false)
			icons = [&"ui:hd2d.icon.verb.buy_used_ship" if used else &"ui:hd2d.icon.verb.buy_ship"]
		&"shipyard.ship_sold":
			line = label.call(TextRef.ui("notice.ship_sold", [_name(label, data)]))
			icons = [&"ui:hd2d.icon.verb.sell_ship"]
			money = -money
	if line.is_empty():
		return {}
	return slip(label, line, icons, -money)


## 交易所：同货同向在上一张还在画面上时累计箱数与金额；柜台关了（卖空、买不了）停整屏正中。
func _goods(ctx: FlowContext, label: Callable, data: Dictionary, sold: bool) -> Dictionary:
	var goods_id: int = data.get("goods_id", -1)
	var definition: GoodsDef = ctx.data.goods(goods_id)
	if definition == null:
		return {}
	var key: String = "%d:%s" % [goods_id, sold]
	var now: int = Time.get_ticks_msec()
	var last_at: int = _streak.get("at", -STREAK_MS * 2)
	var same: bool = _streak.get("key", "") == key and now - last_at <= STREAK_MS
	var amount: int = data.get("amount", 0)
	var money: int = data.get("money", 0)
	if same:
		var before_count: int = _streak.get("count", 0)
		var before_money: int = _streak.get("money", 0)
		amount += before_count
		money += before_money
	_streak = {"key": key, "at": now, "count": amount, "money": money}
	var name: String = label.call(definition.name)
	var line: String = label.call(
		TextRef.ui("notice.goods_sold" if sold else "notice.goods_bought", [name, amount])
	)
	var icons: Array[StringName] = [
		StringName("ui:hd2d.icon.goods." + definition.key.replace(":", "_")),
		StringName("ui:hd2d.icon.goods_category.%d" % definition.category),
	]
	var card: Dictionary = slip(label, line, icons, money if sold else -money)
	card["merge"] = "goods_trade"
	var economy: EconomyService = ctx.services.economy
	var closes: bool = (
		economy.list_cargo().is_empty()
		if sold
		else not economy.purchase_failure().is_empty() or economy.get_money() == 0
	)
	card["desk"] = not closes
	card["screen"] = closes
	return card


## 获得新船：船名与船型不同写“获得 船型「船名」”，相同（没另取名）只写“获得 船名”。
static func _acquired(label: Callable, data: Dictionary) -> String:
	var name: String = _name(label, data)
	var kind: String = _text(label, data, "type")
	if kind.is_empty() or kind == name:
		return label.call(TextRef.ui("notice.item_granted")) + " " + name
	return label.call(TextRef.ui("notice.ship_acquired", [kind, name]))


## 用户 11-26：第二行只写金币增减（“−540 金币”“+140 金币”，金块拆法同顶栏）；为 0 返回空，不出第二行。
## 加号用半角“+”、减号用真减号“−”（U+2212），不用连字符。
static func money_line(label: Callable, delta: int) -> String:
	if delta == 0:
		return ""
	var key: String = "notice.money_in" if delta > 0 else "notice.money_out"
	return label.call(TextRef.ui(key, [DisplayFormat.purse(absi(delta))]))


## 两行居中大卡：第一行 line（得到什么），第二行 delta（金币增减，正为进账）。
static func slip(label: Callable, line: String, icons: Array[StringName], delta: int) -> Dictionary:
	var money: String = money_line(label, delta)
	var card: Dictionary = ItemSlipPainter.make(line, icons)
	card["sub"] = money
	card["gain"] = delta > 0
	card["merge"] = MERGE
	card["hold"] = NoticeFeed.TRADE_HOLD
	card["eager"] = true
	card["center"] = true
	card["desk"] = false
	card["screen"] = true
	card["painter"] = TradeSlipPainter.new(line, money, delta > 0)
	return card


static func _name(label: Callable, data: Dictionary) -> String:
	return _text(label, data, "name")


## 事件里的名字：TextRef 交给 label 取文，字符串（自取的船名）原样。
static func _text(label: Callable, data: Dictionary, field: String) -> String:
	var value: Variant = data.get(field, "")
	if value is TextRef:
		var shown: String = label.call(value)
		return shown
	return str(value) if value != null else ""
