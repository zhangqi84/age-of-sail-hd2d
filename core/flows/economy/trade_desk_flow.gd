# 单货柜台流程（HD 皮肤，用户 2026-11-05 选方向 B）：同一组买卖规则，把选货、选船、定量、成交收进一屏。
# 提交点和各服务调用与逐层流程相同；每步一次一种货一艘船，取消离开。买入卖出切换由 run 换命令。
class_name TradeDeskFlow
extends RefCounted


## 买入卖出互切时换命令再跑，不回设施菜单。
static func run(
	ctx: FlowContext, facility: StringName, command: StringName, port_id: int
) -> FlowResult:
	var current: StringName = command
	while true:
		var result: FlowResult = await _command(ctx, facility, current, port_id)
		if not result.data.get("trade_switch", false):
			return result
		current = &"sell" if current == &"buy" else &"buy"
	return FlowResult.make()


static func _command(
	ctx: FlowContext, facility: StringName, command: StringName, port_id: int
) -> FlowResult:
	if facility == &"market":
		if command == &"buy":
			return await BuyFlow.run(ctx, port_id)
		return await SellFlow.run(ctx, port_id)
	if command == &"buy":
		return await ItemShopBuyFlow.run(ctx, port_id)
	return await ItemShopSellFlow.run(ctx, port_id)


static func market_buy(ctx: FlowContext, port_id: int) -> FlowResult:
	var desk: TradeDeskSpec = TradeDeskSpec.start(&"market_buy")
	while true:
		if not await BuyFlow.precheck(ctx):
			return FlowResult.make()
		TradeDeskRows.market_buy(ctx, port_id, desk)
		var answer: Choice = await ctx.ui.choose(desk)
		if answer.cancelled:
			return FlowResult.make(FlowResult.Kind.CANCELLED)
		if answer.value == TradeDeskSpec.SWITCH:
			return _switched()
		var line: TradeDeskRow = desk.row()
		if line == null:
			continue
		if answer.value == TradeDeskSpec.HAGGLE and line.enabled and line.can_haggle:
			desk.just_dealt = false
			desk.offer = 0
			desk.say = null
			var price: int = await BuyFlow.bargain(ctx, port_id, line.price, line.goods_id, desk)
			desk.stage = &"trade"
			if price > 0:
				desk.agreed[line.goods_id] = price
		elif answer.value == TradeDeskSpec.DEAL and line.enabled:
			BuyFlow.commit(ctx, port_id, desk.ship, line.goods_id, desk.quantity, line.price)
			desk.agreed.clear()
			desk.say = null
			desk.quantity = -1
			desk.just_dealt = true
	return FlowResult.make()


static func market_sell(ctx: FlowContext, port_id: int) -> FlowResult:
	var service: EconomyService = ctx.services.economy
	var desk: TradeDeskSpec = TradeDeskSpec.start(&"market_sell")
	while true:
		if service.list_cargo().is_empty():
			await SellFlow.report_empty(ctx)
			return FlowResult.make()
		TradeDeskRows.market_sell(ctx, port_id, desk)
		var answer: Choice = await ctx.ui.choose(desk)
		if answer.cancelled:
			return FlowResult.make(FlowResult.Kind.CANCELLED)
		if answer.value == TradeDeskSpec.SWITCH:
			return _switched()
		var line: TradeDeskRow = desk.row()
		if line == null:
			continue
		var amount: int = line.amount if answer.value == TradeDeskSpec.ALL else desk.quantity
		service.sell(port_id, line.ship_uid, line.slot, amount)
		desk.quantity = -1
	return FlowResult.make()


static func shop_buy(ctx: FlowContext, port_id: int) -> FlowResult:
	var d: FacilityDialog = FacilityDialog.new(ctx)
	var economy: EconomyService = ctx.services.economy
	var desk: TradeDeskSpec = TradeDeskSpec.start(&"shop_buy")
	while d.valid():
		if economy.get_money() == 0 or not ctx.state.party.item_ids.has(-1):
			await d.show(236 if economy.get_money() == 0 else 237)
			return d.result()
		TradeDeskRows.shop_buy(ctx, port_id, desk)
		if desk.rows.is_empty():
			return d.result()
		var answer: Choice = await ctx.ui.choose(desk)
		if answer.cancelled:
			return d.result(true)
		if answer.value == TradeDeskSpec.SWITCH:
			return _switched()
		var line: TradeDeskRow = desk.row()
		if line != null and line.enabled and answer.value == TradeDeskSpec.DEAL:
			economy.buy_item(port_id, line.key)
			desk.just_dealt = true
	return d.result()


static func shop_sell(ctx: FlowContext) -> FlowResult:
	var d: FacilityDialog = FacilityDialog.new(ctx)
	var economy: EconomyService = ctx.services.economy
	var desk: TradeDeskSpec = TradeDeskSpec.start(&"shop_sell")
	while d.valid():
		if economy.bag_items().is_empty():
			await d.show(243)
			return d.result()
		TradeDeskRows.shop_sell(ctx, desk)
		var answer: Choice = await ctx.ui.choose(desk)
		if answer.cancelled:
			return d.result(true)
		if answer.value == TradeDeskSpec.SWITCH:
			return _switched()
		var line: TradeDeskRow = desk.row()
		if line == null:
			continue
		if answer.value == TradeDeskSpec.EQUIP:
			var used: FlowResult = await ItemUseFlow.run(ctx, ctx.services.world as WorldService)
			if used.kind == FlowResult.Kind.LOAD_REQUESTED:
				return used
			continue
		if not line.enabled:
			continue
		if answer.value == TradeDeskSpec.DEAL:
			economy.sell_item(line.key, line.price)
			desk.agreed.clear()
			desk.say = null
		elif answer.value == TradeDeskSpec.HAGGLE and line.can_haggle:
			# 中文2EE4A：拒第一口价才掷 R100，过了运气报二口价，没过这次就算了。
			var hero: Person = economy.hero()
			if ctx.rng.main.roll(100, &"item_shop.counter_offer") <= hero.luck:
				desk.agreed.clear()
				var counter: int = FacilityRules.counter_quote(line.price, hero.charm)
				desk.agreed[line.key] = counter
				# RC-268 二口价写在柜台行里；A3 问题 12：对白去数字，只说一句（价格不进对白）。
				desk.say = TextRef.ui("facility.say.item_shop.counter")
			else:
				# RC-277：没过运气不报二口价；原版无声，现代化后店员说一句回绝，免得像没按到。
				desk.say = TextRef.ui("item_shop.counter_refused")
	return d.result()


static func _switched() -> FlowResult:
	var result: FlowResult = FlowResult.make(FlowResult.Kind.CANCELLED)
	result.data["trade_switch"] = true
	return result
