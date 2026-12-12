# 中文2ECFB：资金/20槽门→名单→重复/价格→确认→扣款→首空槽；商店不减库存。
# 名单FF退出；确认否回列表，无付款；提交后后续取消不回滚；CANCELLED回设施。
class_name ItemShopBuyFlow
extends RefCounted


static func run(ctx: FlowContext, port_id: int) -> FlowResult:
	if ctx.ui.trade_desk():
		return await TradeDeskFlow.shop_buy(ctx, port_id)
	var d: FacilityDialog = FacilityDialog.new(ctx)
	var economy: EconomyService = ctx.services.economy
	var bought: bool = false
	while d.valid():
		if economy.get_money() == 0 or not ctx.state.party.item_ids.has(-1):
			await d.show(236 if economy.get_money() == 0 else 237)
			return d.result()
		var options: Array[MenuOption] = []
		for identifier: int in economy.item_shop_offers(port_id):
			options.append(MenuOption.make(identifier, ctx.data.item(identifier).name))
		if options.is_empty():
			return d.result()
		if not await d.show(242 if bought else 238):
			return d.result()
		var choice: Choice = await d.choose(&"item_shop.buy", options)
		if choice.cancelled:
			return d.result(true)
		if not economy.item_shop_offers(port_id).has(choice.value):
			continue
		var failure: StringName = economy.item_purchase_failure(choice.value)
		if failure == &"duplicate":
			await d.show(332)
			continue
		if failure not in [&"", &"money"]:
			continue
		var item: ItemDef = ctx.data.item(choice.value)
		var accepted: bool = await ItemShopSellFlow.price_confirm(
			d,
			TextRef.ui("facility.say.item_shop.price", [item.name]),
			IntOps.s16(item.price_hundreds) * 100,
			TextRef.ui("confirm.goods", [item.name])
		)
		if not d.valid():
			return d.result()
		if accepted:
			if economy.item_purchase_failure(choice.value) == &"money":
				await d.show(239)
			else:
				bought = economy.buy_item(port_id, choice.value) or bought
	return d.result()
