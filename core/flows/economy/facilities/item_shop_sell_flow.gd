# 中文2EE4A：选物→装备/性能门→报价→确认；仅初拒价R100，成功二报再确认。
# 名单FF退出；拒价回列表保留已消耗随机；收钱后删首ID，后续取消不撤销。
class_name ItemShopSellFlow
extends RefCounted


static func run(ctx: FlowContext, _port_id: int) -> FlowResult:
	if ctx.ui.trade_desk():
		return await TradeDeskFlow.shop_sell(ctx)
	var d: FacilityDialog = FacilityDialog.new(ctx)
	var economy: EconomyService = ctx.services.economy
	var sold: bool = false
	while d.valid():
		var ids: Array[int] = economy.bag_items()
		if ids.is_empty():
			await d.show(243)
			return d.result()
		if not await d.show(248 if sold else 244):
			return d.result()
		var options: Array[MenuOption] = []
		for index: int in ids.size():
			var option: MenuOption = MenuOption.make(index, ctx.data.item(ids[index]).name)
			var state: ItemState = economy.item_state(ids[index])
			if state != null and state.equipped:
				# RC-177 现代化改动（DEC-MODERNIZE）：原版照列、选了才说 333“已经佩戴的东西不能卖”；
				# 改为灰显并附注“佩戴中”，说明沿用原版那句。
				option.enabled = false
				option.note = TextRef.ui("item_shop.equipped")
				option.hint.append(FacilityText.message(333))
			options.append(option)
		var choice: Choice = await d.choose(&"item_shop.sell", options)
		if choice.cancelled:
			return d.result(true)
		if choice.value < 0 or choice.value >= ids.size():
			continue
		var identifier: int = ids[choice.value]
		var item: ItemState = economy.item_state(identifier)
		if item == null:
			continue
		if item.equipped or item.rating_or_discovery == 0:
			await d.show(333 if item.equipped else 929)
			continue
		var definition: ItemDef = ctx.data.item(identifier)
		var quote: int = FacilityRules.sale_quote(definition.price_hundreds)
		var what: TextRef = TextRef.ui("confirm.item_sell", [definition.name])
		if not await price_confirm(
			d, TextRef.ui("facility.say.item_shop.offer", [definition.name]), quote, what, true
		):
			if not d.valid():
				return d.result()
			var hero: Person = economy.hero()
			if ctx.rng.main.roll(100, &"item_shop.counter_offer") > hero.luck:
				continue
			quote = FacilityRules.counter_quote(quote, hero.charm)
			if not await price_confirm(
				d, TextRef.ui("facility.say.item_shop.counter"), quote, what, true
			):
				if not d.valid():
					return d.result()
				continue
		if d.valid():
			sold = economy.sell_item(identifier, quote) or sold
	return d.result()


## A3 问题 12（用户定 B）：数字只进金额卡，对白只留一句短话。原版 240＋价格＋241、245/246＋价格＋247
## 是被价格切开的半句，去掉价格接不成句，改用现代句 say（原版文本不动）；价格在金额卡上。
## income：卖给店家（收钱），金额卡的成交后现金按加算。
static func price_confirm(
	d: FacilityDialog, say: TextRef, price: int, what: TextRef, income: bool = false
) -> bool:
	var choice: Choice = await d.ctx.ui.confirm(
		say, ConfirmCardSpec.make_price(what, price, d.services.economy.get_money(), income)
	)
	return d.valid() and choice.value == 1
