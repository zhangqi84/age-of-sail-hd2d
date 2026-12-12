# K08 EC-2 / MOD06:DOS-EN:FACILITY:00:COMMAND:01 / REQ-M06-TRADE。
# EN 2A8C4：有货船菜单→船内货物表→数量。货物取消回船菜单，数量取消回本船表。
# 零量仍更新；选船取消退出；卖空本船提示0x15后重建船菜单。
# RC-058：货物行带卖出单价（价格列），数量框显示合计；get_price 不取随机、不改状态。
class_name SellFlow
extends RefCounted


static func run(ctx: FlowContext, port_id: int) -> FlowResult:
	var service: EconomyService = ctx.services.economy
	if ctx.ui.trade_desk():
		return await TradeDeskFlow.market_sell(ctx, port_id)
	while true:
		var ships: Array[int] = []
		for entry: CargoEntry in service.list_cargo():
			if not ships.has(entry.ship_uid):
				ships.append(entry.ship_uid)
		if ships.is_empty():
			await report_empty(ctx)
			return FlowResult.make()
		var options: Array[MenuOption] = []
		for ship_uid: int in ships:
			options.append(MenuOption.make(ship_uid, TextRef.ui("ship.name", [ship_uid])))
		var selected: Choice = await ctx.ui.choose(MenuSpec.make(&"market.sell.ship", options))
		if selected.cancelled:
			return FlowResult.make(FlowResult.Kind.CANCELLED)
		if not ships.has(selected.value):
			Diagnostics.warn(&"economy.invalid_ship_choice")
			continue
		await _ship_cargo(ctx, port_id, selected.value)
		if service.list_cargo().is_empty():
			return FlowResult.make()
	return FlowResult.make()


static func _ship_cargo(ctx: FlowContext, port_id: int, ship_uid: int) -> void:
	var service: EconomyService = ctx.services.economy
	while true:
		var cargo: Array[CargoEntry] = []
		for entry: CargoEntry in service.list_cargo():
			if entry.ship_uid == ship_uid:
				cargo.append(entry)
		if cargo.is_empty():
			await report_empty(ctx)
			return
		var options: Array[MenuOption] = []
		for index: int in cargo.size():
			var entry: CargoEntry = cargo[index]
			options.append(
				MenuOption.make(
					index,
					TextRef.ui(
						"market.cargo",
						[
							entry.ship_uid,
							entry.goods_id,
							entry.amount,
							service.get_price(port_id, entry.goods_id)
						]
					)
				)
			)
		var selected: Choice = await ctx.ui.choose(MenuSpec.make(&"market.sell.goods", options))
		if selected.cancelled:
			return
		if selected.value < 0 or selected.value >= cargo.size():
			Diagnostics.warn(&"economy.invalid_cargo_choice")
			continue
		var entry: CargoEntry = cargo[selected.value]
		var maximum: int = IntOps.s16(entry.amount)
		if maximum < 0:
			# TODO(needs-research): 原输入例程处理负上限的表现，正常舱容不可达。
			Diagnostics.warn(&"economy.sell_quantity_unverified", {"amount": entry.amount})
			continue
		# RC-058：数量框按卖出单价显示合计收入（只是显示，结算仍由 sell 按当时价格算）。
		var quantity: Choice = await ctx.ui.input_number(
			TextRef.ui("market.sell_quantity"),
			0,
			maximum,
			service.get_price(port_id, entry.goods_id),
			-1,
			null,
			ctx.data.goods(entry.goods_id).name,
			TextRef.ui("number.have", [entry.amount])
		)
		if not quantity.cancelled:
			service.sell(port_id, entry.ship_uid, entry.slot, quantity.value)


## 契约 29（portrait-callsites.md 2A149/2A173）：15h“货仓空了。”由参谋（会计优先）说，印完关窗。
static func report_empty(ctx: FlowContext) -> void:
	DialogPortrait.show_advisor(ctx, DialogPortrait.Kind.ADVISOR_ACCOUNTANT_FIRST)
	await ctx.ui.show_text(TextRef.ui("market.no_goods"))
	DialogPortrait.close(ctx)
