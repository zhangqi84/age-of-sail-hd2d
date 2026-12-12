# K08 EC-2 / MOD06:DOS-EN:FACILITY:00:COMMAND:00 / REQ-M06-TRADE。
# 预检→货物表→价评/确认→可选议价→船→数量→提交→货物表。
# 外表FF→CANCELLED回设施；内部取消/零量回货物表，已完成交易不回滚。
# 仅数量确认且>0时提交现金、货舱、行情；无建筑时间写入。
class_name BuyFlow
extends RefCounted


static func run(ctx: FlowContext, port_id: int) -> FlowResult:
	var service: EconomyService = ctx.services.economy
	if ctx.ui.trade_desk():
		return await TradeDeskFlow.market_buy(ctx, port_id)
	if not await precheck(ctx):
		return FlowResult.make()
	await ctx.ui.show_text(
		TextRef.ui("market.greeting", [0x2fa if service.has_permit(port_id) else 0x2fb])
	)
	while true:
		var message: int = service.specialty_message(port_id)
		if message != 0:
			# 中文MESSAGE 4/5，byte0083E/0084D：商品名占位在选择号之后。
			var text_args: Array = [message]
			if message == 4 or message == 5:
				text_args.append(ctx.state.port(port_id).specialty_goods_id)
			await ctx.ui.show_text(TextRef.ui("market.specialty", text_args))
		var offers: Array[MarketOffer] = service.offers(port_id)
		var options: Array[MenuOption] = []
		for index: int in offers.size():
			options.append(
				MenuOption.make(
					index, TextRef.ui("market.offer", [offers[index].goods_id, offers[index].price])
				)
			)
		var selected: Choice = await ctx.ui.choose(MenuSpec.make(&"market.buy.goods", options))
		if selected.cancelled:
			return FlowResult.make(FlowResult.Kind.CANCELLED)
		if selected.value < 0 or selected.value >= offers.size():
			Diagnostics.warn(&"economy.invalid_offer")
			continue
		var offer: MarketOffer = offers[selected.value]
		if not service.can_pay(IntOps.div_trunc(offer.price, 2)):
			# 中文MESSAGE22：半价不足；零余额预检仍用MESSAGE28。
			# 契约 29（portrait-callsites.md 29CF2）：会计说 16h，29D06 关窗。
			DialogPortrait.show_advisor(ctx, DialogPortrait.Kind.ADVISOR_ACCOUNTANT_FIRST)
			await ctx.ui.show_text(TextRef.ui("market.insufficient_price"))
			DialogPortrait.close(ctx)
			continue
		var rate: int = ctx.state.port(port_id).market_rates[offer.category]
		var assessment: int = 23 if rate <= 40 else (25 if rate <= 60 else 24)
		# 契约 29（29D3B）：只有 17h“便宜，快买吧。”由会计说，29D7F 关窗；18h/19h 原版不画头像。
		if assessment == 23:
			DialogPortrait.show_advisor(ctx, DialogPortrait.Kind.ADVISOR_ACCOUNTANT_FIRST)
		await ctx.ui.show_text(TextRef.ui("market.assessment", [assessment]))
		if assessment == 23:
			DialogPortrait.close(ctx)
		# 中文MESSAGE150 byte0162E：商品名称先于成交价，不改变确认提交点。
		var answer: Choice = await ctx.ui.confirm(
			TextRef.ui("market.price", [offer.goods_id, offer.price]),
			ConfirmCardSpec.quote(
				service, "goods", offer.price, [ctx.data.goods(offer.goods_id).name]
			)
		)
		var price: int = offer.price
		if answer.value == 0:
			price = await bargain(ctx, port_id, price, offer.goods_id)
		if price <= 0:
			if not await precheck(ctx):
				return FlowResult.make()
			continue
		await _quantity(ctx, port_id, offer.goods_id, price)
		if not await precheck(ctx):
			return FlowResult.make()
	return FlowResult.make()


static func _quantity(ctx: FlowContext, port_id: int, goods_id: int, price: int) -> void:
	var service: EconomyService = ctx.services.economy
	var options: Array[MenuOption] = []
	for inventory: ShipInventory in service.cargo_ships():
		options.append(
			MenuOption.make(inventory.ship_uid, TextRef.ui("ship.name", [inventory.ship_uid]))
		)
	while true:
		var ship: Choice = await ctx.ui.choose(MenuSpec.make(&"market.buy.ship", options))
		if ship.cancelled:
			return
		var inventory: ShipInventory = service.inventory_for(ship.value)
		# EN 29FA5–29FA8：不合格船静默回到选船，不回商品表。
		if inventory == null or service.purchase_flags(inventory) != 3:
			continue
		var maximum: int = mini(
			IntOps.div_trunc(IntOps.s32(service.get_money()), price), service.free_space(ship.value)
		)
		# EN 29FB1：数量输入前提示9，参数为商品名称。
		await ctx.ui.show_text(TextRef.ui("market.quantity_prelude", [9, goods_id]))
		var quantity: Choice = await ctx.ui.input_number(
			TextRef.ui("market.quantity"),
			0,
			maxi(0, maximum),
			0,
			-1,
			null,
			ctx.data.goods(goods_id).name
		)
		if not quantity.cancelled:
			commit(ctx, port_id, ship.value, goods_id, quantity.value, price)
		return


## 提交成交；数量为 0 不提交。
static func commit(
	ctx: FlowContext, port_id: int, ship_uid: int, goods_id: int, amount: int, price: int
) -> void:
	if amount > 0 and ctx.services.economy.buy(port_id, ship_uid, goods_id, amount, price):
		# #321 中文297E2..297F7：找到货位后写日志type12；+6为单价右移16位（恒0），
		# +8单价低WORD，+10数量低WORD。与扣款同一步，无等待。
		if ctx.services.world is WorldService:
			(ctx.services.world as WorldService).append_voyage_log(
				VoyageLogRules.KIND_PURCHASE, goods_id, 0, price, amount
			)


static func precheck(ctx: FlowContext) -> bool:
	# EN 29E17–29E23：无船静默失败，不是满舱。
	if ctx.services.economy.cargo_ships().is_empty():
		return false
	var reason: String = ctx.services.economy.purchase_failure()
	if reason.is_empty():
		return true
	await ctx.ui.show_text(TextRef.ui(reason))
	return false


## EN 2A254–2A2D7：初始主角查交涉；转会计后先查会计技能，下轮才查其交涉。
## desk 非空时在单货柜台上讲价：台词写进气泡，不弹对话框，条件和结果相同。
static func bargain(
	ctx: FlowContext, port_id: int, asked: int, goods_id: int, desk: TradeDeskSpec = null
) -> int:
	var service: EconomyService = ctx.services.economy
	var floor_price: int = TradeRules.bargain_floor(asked, service.bargain_rank(port_id))
	var threshold: int = TradeRules.bargain_threshold(asked, floor_price)
	var negotiator: Person = service.hero()
	while true:
		var offer: Choice = await _ask_offer(ctx, asked, desk)
		if offer.cancelled or offer.value == 0:
			return 0
		if offer.value >= threshold:
			# EN 2A2D9–2A2FA：接受提示10，随后显示150及商品/成交价。
			await _tell(ctx, TextRef.ui("market.bargain_accepted", [0xa]), desk)
			await _tell(ctx, TextRef.ui("market.price_set", [goods_id, offer.value]), desk)
			return offer.value
		if threshold - floor_price <= 1:
			await _tell(ctx, TextRef.ui("market.offer_rejected"), desk)
			continue
		var counter: int = maxi(floor_price, asked - IntOps.div_trunc(threshold - floor_price, 2))
		await _tell(ctx, TextRef.ui("market.counteroffer", [counter]), desk)
		# EN 2A254–2A2D7：人物+0x28 bit0=交涉；切会计后查bit1=会计。
		var succeeds: bool = negotiator != null and negotiator.skills.has("negotiation")
		if not succeeds:
			negotiator = service.accountant()
			succeeds = negotiator != null and negotiator.skills.has("accounting")
		if succeeds:
			# 契约 29（299B2/299D7）：讲成的人说 353h——主角讲成画主角（7F06），会计讲成画会计；299ED 关窗。
			if desk != null:
				desk.say = TextRef.ui("market.seller_yields", [floor_price])
				return floor_price
			if negotiator == service.hero():
				DialogPortrait.show_person(ctx, negotiator.id)
			else:
				DialogPortrait.show_advisor(ctx, DialogPortrait.Kind.ADVISOR_ACCOUNTANT_FIRST)
			await ctx.ui.show_text(TextRef.ui("market.negotiation", [floor_price]))
			DialogPortrait.close(ctx)
			await ctx.ui.show_text(TextRef.ui("market.seller_yields", [floor_price]))
			await ctx.ui.show_text(TextRef.ui("market.quantity_prelude", [9, goods_id]))
			return floor_price
	return 0


static func _ask_offer(ctx: FlowContext, asked: int, desk: TradeDeskSpec) -> Choice:
	if desk == null:
		return await ctx.ui.input_number(TextRef.ui("market.offer_price", [asked]), 0, asked)
	desk.stage = &"haggle"
	desk.asked = asked
	if desk.say == null:
		desk.say = TextRef.ui("market.offer_price", [asked])
	var answer: Choice = await ctx.ui.choose(desk)
	if answer.cancelled or answer.value != TradeDeskSpec.DEAL:
		desk.say = null
		return Choice.cancel()
	return Choice.answer(desk.offer)


static func _tell(ctx: FlowContext, text: TextRef, desk: TradeDeskSpec) -> void:
	if desk == null:
		await ctx.ui.show_text(text)
	else:
		desk.say = text
