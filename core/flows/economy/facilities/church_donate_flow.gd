# 中文31CD0..31D8A：数额0退出；q<=10才R5；先幸运后扣款，无二次确认。
# 中文592A/5597：计算器式输入框只在回车（0Dh）时返回，Esc原样不处理、鼠标只点小键盘，原版不能取消；
# 现代取消按“输入0回车”处理：不扣钱、不抽随机、不提示。已经提交的奖励/款项不因显示取消回滚。
class_name ChurchDonateFlow
extends RefCounted


static func run(ctx: FlowContext, port_id: int) -> FlowResult:
	var d: FacilityDialog = FacilityDialog.new(ctx)
	var mode: int = await d.church(port_id)
	if mode < 0 or not d.valid():
		return d.result(true, true)
	var economy: EconomyService = ctx.services.economy
	# A3 教-03：数量框 A 加标题（命令名）与随数额变化的“捐后现金”一行；上限仍是现金，不设预设钮。
	var cash: int = maxi(0, IntOps.s32(economy.get_money()))
	var after: Callable = func(amount: int) -> TextRef:
		return TextRef.ui("church.after", [DisplayFormat.purse(cash - amount)])
	var answer: Choice = await ctx.ui.input_number(
		d.church_text(93 + mode * 712),
		0,
		cash,
		0,
		-1,
		null,
		TextRef.ui("facility.church.donate"),
		null,
		after
	)
	if not d.valid():
		return d.result()
	var amount: int = 0 if answer.cancelled else answer.value
	if amount <= 0 or not economy.can_pay(amount):
		return d.result(true)
	var q: int = IntOps.div_trunc(IntOps.s32(economy.get_money()), amount)
	if q <= 10:
		var threshold: int = 100 * (ctx.rng.main.roll(5, &"church.donate") + 1)
		if amount >= threshold:
			var hero: Person = economy.hero()
			ctx.services.fleet.apply_world_person(hero.id, {"luck": mini(100, hero.luck - q + 11)})
	economy.add_money(-amount, &"church.donate")
	# 原绘制与等待分离；现代show_text合并，保留等待前提交，不新设确认门。
	await d.show_church((95 if q <= 10 else 94) + mode * 712)
	return d.result()
