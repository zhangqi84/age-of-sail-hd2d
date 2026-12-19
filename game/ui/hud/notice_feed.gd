# 乙级短讯卡的取数（用户 2026-11-03 定做通知卡片；事件清单 docs/architecture/notice-events.md）。
# 把核心层事件拼成 NoteCardPainter 的卡片内容：升级、名声、战利品、同盟港、报告报酬、手动存档、补给耗尽。
# 战利品按场汇总：掠夺的 combat.loot 先到，combat.ended 时合成一张；海战胜利时战利品和战斗名声
# 都写进甲级战报（MajorFeed），这里不再出卡。只读状态，不改状态、不取随机。
# 原版这些结果只在对话框里写一行或不提示，这里另出卡片，对话照旧（现代化改动）。
class_name NoticeFeed
extends RefCounted

## 名声种类标签（原版情报“交易 / 海盗 / 冒险”，MENU.DAT 0x616/0x61B/0x620）。
const FAME_LABELS: Dictionary = {&"trade": 0x616, &"piracy": 0x61B, &"adventure": 0x620}
## 升级卡最多列几项能力。
const MAX_ABILITIES: int = 2
## 战利品卡最多列几件物品，再多写“等 N 件”（规格 notice_card/README.md 一节“文案”）。
const MAX_ITEMS: int = 3
## 道具店买卖短讯停留秒数（主导 11-26：约 1.8 秒自动收起，点击或任意键立即收）。
const TRADE_HOLD: float = 1.8
## 连买连卖累计 ×N 的间隔上限（毫秒）：短讯停留加滑入滑出之内再来算同一串。
const TRADE_STREAK_MS: int = 2000

var _loot_money: int = 0
var _loot_items: Array[int] = []
var _battle_fame: Array[Dictionary] = []
## 道具店连买连卖的当前一串：item、sold、at（毫秒）、count、money。
var _streak: Dictionary = {}
## 交易所、补给、造船厂成交大卡（用户 11-26 铺开）。
var _deals: DealSlips = DealSlips.new()


## 事件对应的卡片内容；不出卡时为空。label 为 GameUi.label。
func content(ctx: FlowContext, label: Callable, event: GameEvent) -> Dictionary:
	var data: Dictionary = event.data
	var card: Dictionary = {}
	match event.type:
		&"fleet.level_up":
			card = _level(ctx, label, data)
		&"world.fame_changed":
			if str(data.get("source", "")) == "combat":
				_battle_fame.append(data)
			else:
				card = _fame(label, data)
		&"combat.loot":
			var money: int = data.get("money", 0)
			var item: int = data.get("item_id", -1)
			_loot_money += maxi(0, money)
			if item >= 0:
				_loot_items.append(item)
		&"combat.ended":
			card = _battle(ctx, label, str(data.get("outcome", "")) == "victory")
		&"world.port_owner_changed":
			card = _port(ctx, label, data)
		&"economy.item_granted":
			card = _granted(ctx, label, data)
		&"economy.item_bought", &"economy.item_sold":
			card = _traded(ctx, label, data, event.type == &"economy.item_sold")
		&"economy.goods_bought", &"economy.goods_sold", &"economy.supplied":
			card = _deals.content(ctx, label, event.type, data)
		&"shipyard.repaired", &"shipyard.figurehead_fitted", &"shipyard.cannons_fitted":
			card = _deals.content(ctx, label, event.type, data)
		&"shipyard.cabins_refit", &"shipyard.ship_acquired", &"shipyard.ship_sold":
			card = _deals.content(ctx, label, event.type, data)
		&"economy.fee_paid":
			card = _fee(label, data)
		&"world.report_rewarded":
			card = _report(ctx, label, data)
		&"world.lookout_notice":
			card = _lookout(ctx, label, data)
		&"persist.saved":
			card = _saved(ctx, label, data)
		&"fleet.supplies_low":
			card = _supply(label, data)
		&"fleet.ship_scrapped":
			var ship: Variant = data.get("name", "")
			var named: String = label.call(ship) if ship is TextRef else str(ship)
			var gone: String = label.call(TextRef.ui("notice.scrapped"))
			card = NoteCardPainter.make(gone, [[named, true]], "scrap")
		&"fleet.person_left":
			# A3 码-01：伙伴留港离队（挽留任一步答否）出短讯“{名} 离开了船队”。
			var id: int = data.get("id", -1)
			var person: Person = ctx.state.person(id)
			if person != null:
				var who: String = label.call(InformationText.person_name(person))
				var left: String = label.call(TextRef.ui("notice.person_left"))
				card = NoteCardPainter.make(left, [[who, true]], "report")
		&"fleet.wage_changed":
			# A3 舰-06（分镜）：酬金成交后说一句，再出短讯“酬金已调整 / {名}　月薪 N 金币”。
			card = _wage(ctx, label, data)
		&"economy.gamble_settled":
			card = _gamble(label, data)
		&"fleet.ship_moored":
			card = _moored(label, data)
		&"story.building_blocked":
			# RC-357：剧情把设施拦下又没说话时的通用短讯（不给方向提示）。
			var blocked: String = label.call(TextRef.ui("notice.story_blocked"))
			var detail_line: String = label.call(TextRef.ui("notice.story_blocked.detail"))
			card = NoteCardPainter.make(blocked, [[detail_line, false]], "report")
		&"fleet.rations_set":
			var water: int = data.get("water", 100)
			var food: int = data.get("food", 100)
			var detail: String = label.call(TextRef.ui("notice.rations.detail", [water, food]))
			var heading: String = label.call(TextRef.ui("notice.rations"))
			card = NoteCardPainter.make(heading, [[detail, false]], "food")
	return card


func _wage(ctx: FlowContext, label: Callable, data: Dictionary) -> Dictionary:
	var id: int = data.get("person_id", -1)
	var slot: int = data.get("slot", -1)
	var person: Person = ctx.state.person(id)
	if person == null or slot < 0 or slot >= ctx.state.party.wages_tens.size():
		return {}
	var who: String = label.call(InformationText.person_name(person))
	var wage: int = WageSetFlow.current_wage(ctx.state, slot)
	var detail: String = label.call(TextRef.ui("notice.wage.detail", [wage]))
	var title: String = label.call(TextRef.ui("notice.wage"))
	return NoteCardPainter.make(title, [[who + "　", true], [detail, false]], "report")


## A3 酒-14 离桌短讯：“离开赌桌”，下一行“赢了 ×× 金币”或“输了 ×× 金币”（金额按钱包格式）。
func _gamble(label: Callable, data: Dictionary) -> Dictionary:
	var net: int = data.get("net", 0)
	if net == 0:
		return {}
	var title: String = label.call(TextRef.ui("notice.gamble.title"))
	var key: String = "notice.gamble.won" if net > 0 else "notice.gamble.lost"
	var line: String = label.call(TextRef.ui(key, [DisplayFormat.purse(absi(net))]))
	return NoteCardPainter.make(title, [[line, true]], "loot" if net > 0 else "report")


## A3 码-05 船坞短讯：寄存、取回写一行船名；交换写“寄存 X”“取回 Y”两行。
func _moored(label: Callable, data: Dictionary) -> Dictionary:
	var action: int = data.get("action", -1)
	if action < 0 or action > 2:
		return {}
	var kinds: Array[String] = ["store", "restore", "exchange"]
	var title: String = label.call(TextRef.ui("notice.moor." + kinds[action]))
	var first: String = _named(label, data.get("name", ""))
	if action != 2:
		return NoteCardPainter.make(title, [[first, true]], "report")
	var second: String = _named(label, data.get("other", ""))
	var rows: Array = [
		[label.call(TextRef.ui("notice.moor.stored_row", [first])), true],
		[label.call(TextRef.ui("notice.moor.taken_row", [second])), true],
	]
	return NoteCardPainter.make(title, rows, "report")


static func _named(label: Callable, value: Variant) -> String:
	return label.call(value) if value is TextRef else str(value)


## 自动存档小卡：“已自动存档 / 里斯本 · 1522年5月22日”。
static func autosaved(ctx: FlowContext, label: Callable) -> Dictionary:
	var title: String = label.call(TextRef.ui("save.autosaved"))
	return NoteCardPainter.make(title, [[_where(ctx, label), false]], "save", false, true)


func _level(ctx: FlowContext, label: Callable, data: Dictionary) -> Dictionary:
	var battle: bool = data.get("kind", &"navigation") == &"battle"
	var kind: String = "battle" if battle else "navigation"
	var title: String = label.call(TextRef.ui("notice.level.%s" % kind))
	var detail: Array = []
	var id: int = data.get("id", -1)
	var person: Person = ctx.state.person(id)
	if person != null and id != ctx.state.player.hero_id:
		var name: String = label.call(InformationText.person_name(person))
		detail.append([name + " ", false])
	var level: int = data.get("level", 0)
	detail.append([_s(label, TextRef.ui("notice.level.%s_lv" % kind)) + " ", false])
	detail.append([str(level), true])
	var abilities: Dictionary = data.get("abilities", {})
	var shown: int = 0
	for index: int in InformationProjection.ABILITIES.size():
		var key: StringName = InformationProjection.ABILITIES[index]
		var gain: int = abilities.get(key, abilities.get(String(key), 0))
		if gain <= 0 or shown >= MAX_ABILITIES:
			continue
		shown += 1
		var name: String = label.call(TextRef.of(InformationProjection.ABILITY_LABELS[index]))
		detail.append([" · %s " % name, false])
		detail.append(["+%d" % gain, true])
	return NoteCardPainter.make(title, detail, "level_" + kind)


func _fame(label: Callable, data: Dictionary) -> Dictionary:
	var delta: int = data.get("delta", 0)
	var kind: StringName = StringName(str(data.get("kind", "")))
	if delta == 0 or not FAME_LABELS.has(kind):
		return {}
	var title: String = label.call(TextRef.ui("notice.fame.%s" % ("up" if delta > 0 else "down")))
	var offset: int = FAME_LABELS[kind]
	var name: TextRef = InformationText.menu(offset)
	var value: int = data.get("value", 0)
	var head: String = label.call(TextRef.ui("notice.fame.kind", [name]))
	var sign: String = "+" if delta > 0 else "-"
	var total: String = label.call(TextRef.ui("notice.fame.total", [DisplayFormat.money(value)]))
	var detail: Array = [[head + " ", false], [sign + DisplayFormat.money(absi(delta)), true]]
	detail.append([total, false])
	return NoteCardPainter.make(title, detail, "fame")


## 海战结束：胜利时让给战报，只清缓冲；其他结果照旧出战利品卡，没有战利品再出战斗名声卡。
func _battle(ctx: FlowContext, label: Callable, victory: bool) -> Dictionary:
	var fame: Array[Dictionary] = _battle_fame.duplicate()
	_battle_fame.clear()
	if victory:
		_loot_money = 0
		_loot_items.clear()
		return {}
	var card: Dictionary = _loot(ctx, label)
	for change: Dictionary in fame:
		if card.is_empty():
			card = _fame(label, change)
	return card


func _loot(ctx: FlowContext, label: Callable) -> Dictionary:
	var money: int = _loot_money
	var items: Array[int] = _loot_items.duplicate()
	_loot_money = 0
	_loot_items.clear()
	if money <= 0 and items.is_empty():
		return {}
	var detail: Array = []
	if money > 0:
		var purse: String = label.call(DisplayFormat.purse(money))
		detail.append([purse, true])
	var comma: String = label.call(TextRef.ui("notice.list_sep"))
	for item: int in items.slice(0, MAX_ITEMS):
		var name: String = label.call(TaskUi.item(ctx, item))
		detail.append([(comma if not detail.is_empty() else "") + name, false])
	if items.size() > MAX_ITEMS:
		detail.append([_s(label, TextRef.ui("notice.loot_more", [items.size()])), false])
	var title: String = label.call(TextRef.ui("notice.loot" if money > 0 else "notice.loot_items"))
	return NoteCardPainter.make(title, detail, "loot")


## 同盟港增加：新控制国是主角所属国；从本国手里丢掉的港口写“港口易主”。别国之间易手不出卡。
func _port(ctx: FlowContext, label: Callable, data: Dictionary) -> Dictionary:
	var ally: bool = data.get("ally", false)
	var previous: int = data.get("previous", -1)
	if not ally and previous != NationDomain.hero_nation(ctx.state):
		return {}
	var port_id: int = data.get("port", -1)
	var port: String = _s(label, TaskUi.port(ctx, port_id))
	var nation_id: int = data.get("nation", -1)
	var nation: String = ""
	if nation_id >= 0 and nation_id < CombatText.NATION_OFFSETS.size():
		nation = _s(label, InvestigationText.nation(nation_id))
	var key: String = "ally" if ally else "lost"
	var title: String = label.call(TextRef.ui("notice.port.%s" % key))
	var detail: Array = [[port + " " + _s(label, TextRef.ui("notice.port.became")), false]]
	detail.append([nation, true])
	detail.append([_s(label, TextRef.ui("notice.port.%s_tail" % key)), false])
	return NoteCardPainter.make(title, detail, "ally")


func _lookout(ctx: FlowContext, label: Callable, data: Dictionary) -> Dictionary:
	var is_port: bool = data.get("port", false)
	if is_port:
		var port_id: int = data.get("id", -1)
		var port_name: String = _s(label, TaskUi.port(ctx, port_id)) if port_id >= 0 else ""
		var title: String = label.call(TextRef.ui("notice.lookout.port"))
		var detail: Array = (
			[[_s(label, TextRef.ui("notice.lookout.port_detail")) + " ", false], [port_name, true]]
			if not port_name.is_empty()
			else [[_s(label, TextRef.ui("notice.lookout.port_fallback")), false]]
		)
		var made: Dictionary = NoteCardPainter.make(title, detail, "report")
		made["merge"] = "lookout_port"
		return made
	var village_title: String = label.call(TextRef.ui("notice.lookout.village"))
	var village_detail: Array = [[_s(label, TextRef.ui("notice.lookout.village_detail")), false]]
	var village_card: Dictionary = NoteCardPainter.make(village_title, village_detail, "report")
	village_card["merge"] = "lookout_village"
	return village_card


func _report(ctx: FlowContext, label: Callable, data: Dictionary) -> Dictionary:
	var chart: bool = data.get("kind", &"discovery") == &"chart"
	var kind: String = "chart" if chart else "discovery"
	var title: String = label.call(TextRef.ui("notice.report.%s" % kind))
	var detail: Array = []
	var site: int = data.get("site_id", -1)
	if not chart and site >= 0:
		detail.append([_s(label, WorldText.discovery(ctx, site)) + " · ", false])
	detail.append([_s(label, TextRef.ui("notice.report.%s_paid" % kind)) + " ", false])
	var money: int = data.get("money", 0)
	detail.append([label.call(DisplayFormat.purse(maxi(0, money))), true])
	return NoteCardPainter.make(title, detail, "report")


## A3 ⑥ 王-08／王-10：王宫发的许可证进背包，右下“获得 ××”。
func _granted(ctx: FlowContext, label: Callable, data: Dictionary) -> Dictionary:
	var item: int = data.get("item_id", -1)
	if item < 0:
		return {}
	# A3 ⑥ 王-10（定稿帧 04，主导 11-16）：一行“获得 ××”、行首道具小图、深墨字，设施里停右下；名字不带国别标记。
	var title: String = label.call(TextRef.ui("notice.item_granted"))
	return ItemSlipPainter.make(title + " " + _item_name(ctx, label, item), _item_icons(ctx, item))


## 用户 11-26：道具店买成功“获得 ××”、卖出“卖出 ××，得 N 金币”，行首道具小图（同王宫“获得”短讯）。
## 柜台菜单在场也立刻出（eager），居中压在交易区上（center，TradeSlipPainter 大卡），停 TRADE_HOLD 秒；
## 连买连卖同一合并键，只留最新一张，不排长队。
func _traded(ctx: FlowContext, label: Callable, data: Dictionary, sold: bool) -> Dictionary:
	var item: int = data.get("item_id", -1)
	if item < 0:
		return {}
	var money: int = data.get("money", 0)
	# 同一件连买（连卖）、上一张还在画面上时累计成 ×N，金额也合计（主导 11-26：叠加为 ×N）。
	var now: int = Time.get_ticks_msec()
	var last_item: int = _streak.get("item", -1)
	var last_sold: bool = _streak.get("sold", false)
	var last_at: int = _streak.get("at", -TRADE_STREAK_MS * 2)
	var last_count: int = _streak.get("count", 0)
	var last_money: int = _streak.get("money", 0)
	var same: bool = last_item == item and last_sold == sold and now - last_at <= TRADE_STREAK_MS
	var count: int = last_count + 1 if same else 1
	money += last_money if same else 0
	_streak = {"item": item, "sold": sold, "at": now, "count": count, "money": money}
	var name: String = _item_name(ctx, label, item)
	if count > 1:
		name += " ×%d" % count
	# 用户 11-26：两行，第一行只写得到什么，第二行写金币增减（买入 −、卖出 +，连买累计）。
	var line: String = (
		label.call(TextRef.ui("notice.item_sold", [name]))
		if sold
		else label.call(TextRef.ui("notice.item_granted")) + " " + name
	)
	var delta: int = maxi(0, money) if sold else -maxi(0, money)
	var slip: Dictionary = DealSlips.slip(label, line, _item_icons(ctx, item), delta)
	slip["merge"] = "item_trade"
	# 柜台还会重开（没卖空、没买满、钱没花光）：卡停柜台正中；否则柜台关了，停整屏正中（主导 11-26）。
	var economy: EconomyService = ctx.services.economy
	var closes: bool = (
		economy.bag_items().is_empty()
		if sold
		else not ctx.state.party.item_ids.has(-1) or economy.get_money() == 0
	)
	slip["desk"] = not closes
	slip["screen"] = false
	return slip


static func _item_name(ctx: FlowContext, label: Callable, item: int) -> String:
	var full: String = label.call(TaskUi.item(ctx, item))
	return ItemSlipPainter.plain_name(full)


## 道具小图候选：先专属图，后 image_selector 共用图。
static func _item_icons(ctx: FlowContext, item: int) -> Array[StringName]:
	var icons: Array[StringName] = [StringName("ui:hd2d.item.id_%d:small" % item)]
	var definition: ItemDef = ctx.data.item(item)
	if definition != null:
		icons.append(StringName("ui:hd2d.item.sel_%d:small" % definition.image_selector))
	return icons


## 手动存档：“已存档 / 存档 3 · 里斯本 · 1522年5月22日”。自动存档走 autosaved 小卡，结局、暂停存档不出卡。
## A3 酒-10（主导 11-18）：设施收的小额费用（女侍进门费）一行短讯“进门费 10 金币”，金额按顶栏写法，
## 行首金币图，停左下（同其他短讯）；不与“获得 ××”合并。
func _fee(label: Callable, data: Dictionary) -> Dictionary:
	var money: int = data.get("money", 0)
	var what: String = str(data.get("what", ""))
	if money <= 0 or what.is_empty():
		return {}
	var args: Array = [DisplayFormat.purse(money)]
	if what == "person_treat":
		var guest: Variant = data.get("name")
		args.append(guest if guest is TextRef else TextRef.ui("notice.treat_guest"))
	var line: String = label.call(TextRef.ui("notice.fee." + what, args))
	var icons: Array[StringName] = [&"ui:hd2d.icon.status.gold"]
	var slip: Dictionary = ItemSlipPainter.make(line, icons, what == "person_treat")
	slip["merge"] = "fee"
	return slip


func _saved(ctx: FlowContext, label: Callable, data: Dictionary) -> Dictionary:
	if data.get("auto", false) or str(data.get("kind", "")) != "manual":
		return {}
	var number: int = SaveStore.SLOTS.find(str(data.get("slot", ""))) + 1
	var slot: String = label.call(TextRef.ui("save.slot", [maxi(1, number)]))
	var title: String = label.call(TextRef.ui("notice.saved"))
	return NoteCardPainter.make(title, [[slot + " · " + _where(ctx, label), false]], "save")


## 补给告急：红边短讯。剩余天数跌到门槛以下出一张“淡水只够 3 天 / 尽快靠港补给”（A2 海上 04 定稿帧，
## 取代 11-03“只变红不出卡”），资源条数字同时变红；耗尽时再出一张耗尽卡。
func _supply(label: Callable, data: Dictionary) -> Dictionary:
	var water: bool = str(data.get("kind", "")) == "water"
	var which: String = "water" if water else "food"
	if not data.get("empty", false):
		var days: int = data.get("days", 0)
		var low: String = label.call(TextRef.ui("notice.supply.%s_low" % which, [maxi(0, days)]))
		var advice: Array = [[label.call(TextRef.ui("notice.supply.advice")), false]]
		return NoteCardPainter.make(low, advice, "water" if water else "food", true)
	var title: String = label.call(TextRef.ui("notice.supply.%s_empty" % which))
	var detail: Array = [[label.call(TextRef.ui("notice.supply.head")), false]]
	detail.append([label.call(TextRef.ui("notice.supply.loss")), true])
	detail.append([label.call(TextRef.ui("notice.supply.tail")), false])
	return NoteCardPainter.make(title, detail, "water" if water else "food", true)


## “里斯本 · 1522年5月22日”；在海上只写日期。
static func _where(ctx: FlowContext, label: Callable) -> String:
	var date: GameDate = GameDate.for_display(ctx.state.calendar)
	var day: String = label.call(TextRef.ui("save.date", [date.year, date.month, date.day]))
	var port_id: int = ctx.state.world.current_port_id
	if port_id < 0:
		return day
	var port: String = label.call(TaskUi.port(ctx, port_id))
	return port + " · " + day


static func _s(label: Callable, ref: TextRef) -> String:
	var text: String = label.call(ref)
	return text
