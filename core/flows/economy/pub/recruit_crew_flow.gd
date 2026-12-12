# 返回映射：数字取消/0→CANCELLED无日旗；正数量即使全退款→OK并写日旗；无候选提示后OK返回。
# MOD06 pub.recruit/MOD07 C：正数量付款→分配逐船提交→余量退款→日旗。
# 输入取消无付款/日旗；分配退出不回滚，全退款仍消耗当日招募机会。
class_name PubRecruitCrewFlow
extends RefCounted


static func run(ctx: FlowContext, port_id: int) -> FlowResult:
	var economy: EconomyService = ctx.services.economy
	var session: PubSession = economy.pub_session(port_id)
	if ctx.state.daily.action_condition_1:
		return FlowResult.make(FlowResult.Kind.CANCELLED)
	var space: int = 0
	for desc: FleetShip in SupplyRules.active(ctx.state):
		space += maxi(0, ctx.state.ship(desc.ship_uid).crew_capacity - desc.crew)
	if space <= 0:
		# 契约 29（portrait-callsites.md 2A6A1）：参谋说 1Dh，2A6B5 关窗。
		DialogPortrait.show_advisor(ctx)
		await PubUi.message(ctx, 29)
		DialogPortrait.close(ctx)
		return FlowResult.make(FlowResult.Kind.CANCELLED)
	if IntOps.s32(economy.get_money()) < 10:
		await PubUi.message(ctx, 30)
		return FlowResult.make(FlowResult.Kind.CANCELLED)
	if session.atmosphere < 30:
		# 契约 29（2A6CC/2A6DD）：参谋问 1Fh，2A709 关窗。
		# A3 酒-03（主导 11-18）：问句卡左放参谋头像，头像旁照原版 31 句提醒（卡片小字），
		# 下面另写一句纯问句，默认焦点“否”；仍是原版这一个是否框，取随机不变。
		var question: TextRef = TextRef.ui("facility.say.pub.recruit_confirm")
		var card: ConfirmCardSpec = DialogPortrait.advisor_card(ctx.state, question, true)
		card.caption = TextRef.ui("pub.confirm", [31])
		var answer: Choice = await ctx.ui.confirm(question, card)
		var proceed: bool = not answer.cancelled and answer.value == 1
		if not proceed:
			return FlowResult.make(FlowResult.Kind.CANCELLED)
	var commerce: int = ctx.state.port(port_id).commerce
	var rank: int = economy.hero_rank()
	var pool: int = PubRules.recruit_pool(session.atmosphere, commerce, rank)
	if pool == 0:
		await PubUi.message(ctx, 123)
		return FlowResult.make()
	# 中文MESSAGE121/122（13EA起）：人数是候选池，不是现金/舱位上限。
	# A3 酒-04（问题 12 用户定 B，样板 Q12）：人数、单价、合计与空位都进招募卡，对白只留一句。
	# 原版 121“募集了 N 名”与 124“需要 N 枚金币”不再进对白框；少于 20 人时参谋仍提醒一句（去数字）。
	# 这几句原版只等键、不取随机，去掉不改变随机序列。
	# 契约 29（portrait-callsites.md 2A802）：7Ah“只募集了”由参谋说，函数内不关窗，随后的单价句后收起。
	if pool < 20:
		DialogPortrait.show_advisor(ctx)
		await ctx.ui.show_text(TextRef.ui("facility.say.pub.recruit_few"))
		DialogPortrait.close(ctx)
	var maximum: int = PubRules.recruit_limit(
		session.atmosphere, commerce, rank, space, IntOps.s32(economy.get_money())
	)
	var price: int = PubRules.recruit_price(commerce)
	var total: Callable = func(count: int) -> TextRef:
		return TextRef.ui(
			"pub.recruit_total",
			[DisplayFormat.purse(PubRules.recruit_payment(count, price)), space]
		)
	# 问句由老板在对白框里说（追加不等键，留在卡旁），卡上只写数字（样板 Q12）。
	var ask: TextRef = TextRef.ui("facility.say.pub.recruit_ask")
	await ctx.ui.append_text(ask)
	var quantity: Choice = await ctx.ui.input_number(
		ask,
		0,
		maximum,
		0,
		-1,
		null,
		TextRef.ui("facility.pub.recruit_crew"),
		TextRef.ui("pub.recruit_offer", [pool, DisplayFormat.purse(price)]),
		total
	)
	if quantity.cancelled or quantity.value == 0:
		return FlowResult.make(FlowResult.Kind.CANCELLED)
	economy.add_money(-PubRules.recruit_payment(quantity.value, price), &"pub.recruit")
	var remaining: int = await PubCrewDistributionFlow.run(ctx, quantity.value, false, price)
	var refund: int = PubRules.recruit_refund(quantity.value, remaining, price)
	var refunded: int = (
		mini(600000000, IntOps.s32(economy.get_money()) + refund) - IntOps.s32(economy.get_money())
	)
	economy.add_money(refunded, &"pub.recruit_refund")
	# A3 酒-05（分镜 4.7）：退款走左下短讯（同进门费），不进对白。
	ctx.events.emit(&"economy.fee_paid", {"what": "recruit_refund", "money": refunded})
	economy.finish_pub_recruit()
	return FlowResult.make()
