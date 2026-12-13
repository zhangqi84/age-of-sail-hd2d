# MOD06 MARKET COMMAND03：中文 2A4CF 列 10 个类别名（列表样式 0x88），选中一类调 2A3A2：
# 先显示 MESSAGE151“{类别}的价钱是{行情+50}枚金币”，再在窗口里把整类商品分左右两栏画完，
# 不翻页、不等键，直接回到类别列表；选 FF 退出。
# RC-208：行情表原先写进类别菜单的标题，HD 设施子菜单不显示标题（10-26 定），表就看不到了。
# 改为追加到对话区（C8，不等键），回到类别列表时这页留着只读显示，与原版窗口叠放一致；菜单标题固定。
class_name MarketRateFlow
extends RefCounted

# 原版一屏两栏 4 行（类内最多 7 种）；内容包扩展的类别超过 8 种时按屏分页，页间等键。
const SCREEN_ROWS: int = 4
const COLUMNS: int = 2
const MESSAGE_151: StringName = &"dos-zh:MESSAGE.DAT:byte:0000164C"
const HEADER: StringName = &"dos-zh:MAIN.EXE:byte:000481F5"


static func run(ctx: FlowContext, port_id: int) -> FlowResult:
	var economy: EconomyService = ctx.services.economy
	var owner: GameState = ctx.state
	var port: PortState = owner.port(port_id)
	if port == null:
		return FlowResult.make(FlowResult.Kind.CANCELLED)
	var title: TextRef = TextRef.ui("menu.market.rate")
	var page: LedgerSpec
	var desk: bool = ctx.ui.trade_desk()
	while ctx.state == owner and ctx.services.economy == economy:
		var options: Array[MenuOption] = []
		for category: int in port.market_rates.size():
			options.append(MenuOption.make(category, category_name(category)))
		# 设施柜台显示上一次已确认的末页。其他宿主保留 RC-208 对白表。
		var menu: MenuSpec = MenuSpec.make(LedgerSpec.MARKET, options)
		if desk:
			menu = page if page != null else LedgerSpec.new(LedgerSpec.MARKET, options)
		menu.title = title
		var selected: Choice = await ctx.ui.choose(menu)
		if ctx.state != owner or ctx.services.economy != economy:
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		if selected.cancelled:
			return FlowResult.make(FlowResult.Kind.CANCELLED)
		if selected.value < 0 or selected.value >= port.market_rates.size():
			continue
		var rows: Array[Dictionary] = economy.market_rate_rows(port_id, selected.value)
		var said: TextRef = TextRef.of(
			MESSAGE_151, [category_name(selected.value), port.market_rates[selected.value] + 50]
		)
		var per_screen: int = SCREEN_ROWS * COLUMNS
		var start: int = 0
		while true:
			var part: Array[Dictionary] = rows.slice(start, start + per_screen)
			if desk:
				page = _ledger(options, selected.value, part, said)
			start += per_screen
			if start >= rows.size():
				# 末屏不等键：追加到对话区后直接回类别列表，这页留着显示。
				if not desk:
					await ctx.ui.append_text(_page(part, said))
				break
			if desk:
				# 扩展类别的中间页仍逐页等待，InfoCardSpec 与 show_text 同为只读等待。
				var card: InfoCardSpec = InfoCardSpec.card(title)
				page.attach(card, selected.value)
				var reply: Choice = await ctx.ui.choose(card)
				if reply.cancelled and reply.return_menu == LedgerSpec.MARKET:
					break
			else:
				await ctx.ui.show_text(_page(part, said))
			if ctx.state != owner or ctx.services.economy != economy:
				return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
	return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)


static func _ledger(
	options: Array[MenuOption], category: int, rows: Array[Dictionary], said: TextRef
) -> LedgerSpec:
	var menu: LedgerSpec = LedgerSpec.new(LedgerSpec.MARKET, options)
	menu.initial_focus = category
	menu.statement = said
	for row: Dictionary in rows:
		var name: TextRef = row["name"]
		var id: int = row["goods_id"]
		var asking: int = row["asking"]
		var paying: int = row["paying"]
		menu.quotes.append(LedgerSpec.Line.new(name, &"goods", id, asking, paying))
	return menu


## 中文 2A3A2：第 n 个商品在第 n%2 栏、第 n/2 行；每格“名称 卖价 买价”，本区不卖也非特产时卖价写“----”。
static func _page(rows: Array[Dictionary], said: TextRef) -> TextRef:
	var cells: Array = []
	for row: Dictionary in rows:
		var asking: int = row["asking"]
		if asking < 0:
			cells.append(TextRef.ui("market.rate.cell_none", [row["name"], row["paying"]]))
		else:
			cells.append(TextRef.ui("market.rate.cell", [row["name"], asking, row["paying"]]))
	var lines: Array = []
	for line: int in SCREEN_ROWS:
		var left: Variant = cells[line * COLUMNS] if line * COLUMNS < cells.size() else ""
		var right: Variant = cells[line * COLUMNS + 1] if line * COLUMNS + 1 < cells.size() else ""
		lines.append(TextRef.ui("market.rate.row", [left, right]))
	return TextRef.ui(
		"market.rate.table", [said, TextRef.of(HEADER), TextRef.ui("market.rate.rows", lines)]
	)


## 界面审查 T1：类别名取中文 MAIN.EXE 3D49C 起的类别名表（香料……其他）；
## 内容包新增的类别没有原文名，回落为“类别 n”。
static func category_name(category: int) -> TextRef:
	return TextRef.ui("market.category_name", [category, category + 1])
