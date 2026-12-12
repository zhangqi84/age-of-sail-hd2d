# MOD06 FACILITY:02:COMMAND:05：输入取消无写；累计→支持→控制委托→扣款。
# 中文31AD0..31B90与商业同构：首都MESSAGE2、已满MESSAGE7，否则MESSAGE8后输入；0回13。
# K10控制/奖励经有界入口提交；每次等待后检查原owner，已提交结果不回滚。
class_name ShipyardInvestFlow
extends RefCounted


static func run(ctx: FlowContext, port_id: int) -> FlowResult:
	var economy: EconomyService = ctx.services.economy
	var owner: GameState = ctx.state
	var services: Services = ctx.services
	var refusal: int = economy.invest_refusal(port_id, true)
	if refusal != 0:
		await ctx.ui.show_text(
			TextRef.of(MarketInvestFlow.REFUSED if refusal == 2 else MarketInvestFlow.SATURATED)
		)
		return _result(ctx, owner, services, economy, FlowResult.Kind.CANCELLED)
	var upper: int = economy.industry_invest_limit(port_id)
	var port: PortState = ctx.state.port(port_id)
	var amount: Choice = await MarketInvestFlow.ask(
		ctx, "industry", port.industry, port.industry_investment, upper
	)
	if not _owns(ctx, owner, services, economy):
		return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
	if amount.cancelled or amount.value == 0:
		await ShipyardUi.message(ctx, 13)
		return _result(ctx, owner, services, economy, FlowResult.Kind.CANCELLED)
	var before: int = MarketInvestFlow.controller(ctx, port_id)
	if not economy.invest_industry(port_id, amount.value):
		return FlowResult.make(FlowResult.Kind.CANCELLED)
	var code: int = 14 if amount.value < 500 else 15 if amount.value < 10000 else 16
	var reply: TextRef = TextRef.ui("shipyard.message", [code])
	await MarketInvestFlow.report(ctx, "industry", reply, amount.value, port.industry_investment)
	if _owns(ctx, owner, services, economy):
		# B3 现代化改动（DEC-MODERNIZE）：成了同盟港时追加一句，同交易所投资。
		await MarketInvestFlow.ally_hint(ctx, port_id, before)
	return _result(ctx, owner, services, economy, FlowResult.Kind.OK)


static func _owns(
	ctx: FlowContext, owner: GameState, services: Services, economy: EconomyService
) -> bool:
	return ctx.state == owner and ctx.services == services and ctx.services.economy == economy


static func _result(
	ctx: FlowContext, owner: GameState, services: Services, economy: EconomyService, kind: int
) -> FlowResult:
	return FlowResult.make(
		kind if _owns(ctx, owner, services, economy) else FlowResult.Kind.LOAD_REQUESTED
	)
