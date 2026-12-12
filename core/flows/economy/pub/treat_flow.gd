# 返回映射：原数字取消或0→CANCELLED无写；正瓶数→OK，父菜单无统一成交返回值。
# MOD06 pub.treat：取消/零瓶无写；付款→气氛；回答后王宫邀请段经剧情服务（#236，中文2B048）。
# 公共提示handled→既有王宫邀请→七国/港货传闻，保留原随机顺序。
class_name PubTreatFlow
extends RefCounted


static func run(ctx: FlowContext, port_id: int) -> FlowResult:
	var result: FlowResult = await _run(ctx, port_id)
	# 契约 29：2AF99 返回后由父流程（2B1F4 之后）关窗。
	DialogPortrait.close(ctx)
	return result


## 中文 2AF99..2B043：取三项名声最大者（同值取前项），<1000 显示 36，<5000 显示 132
## （名声称号 MENU.DAT 菜单 10、名、姓），否则 133（名、姓）。
static func reply_args(ctx: FlowContext) -> Array:
	var hero: Person = ctx.state.person(ctx.state.player.hero_id)
	var best: int = 0
	for fame: HeroFame in ctx.state.hero_fame:
		if fame.id == ctx.state.player.hero_id:
			best = maxi(maxi(fame.trade, fame.piracy), fame.adventure)
	var topic: int = ctx.services.economy.pub_fame_topic()
	if best < 1000 or hero == null:
		return [36]
	var first: Variant = InformationText.person_first(hero)
	var last: Variant = WorldText.last_name(hero)
	if best < 5000:
		return [132, TextRef.ui("pub.fame_title", [topic]), first, last]
	return [133, first, last]


static func _run(ctx: FlowContext, port_id: int) -> FlowResult:
	var economy: EconomyService = ctx.services.economy
	var d: FacilityDialog = FacilityDialog.new(ctx)
	var price: int = ctx.data.pub_drink_price(ctx.state.port(port_id).drink_selector)
	if price <= 0:
		return FlowResult.make(FlowResult.Kind.CANCELLED)
	# A3 酒-07（分镜 4.7，主导 11-19）：同酒-04 的紧凑卡——老板在对白框问份数，卡上写标题“饮酒叙话”、
	# “每份 × 金币”与“合计 × 金币”（不加付后）。上限仍取 50 与现金÷单价的小值。
	var ask: TextRef = TextRef.ui("facility.say.pub.treat_ask")
	await ctx.ui.append_text(ask)
	var total: Callable = func(count: int) -> TextRef:
		return TextRef.ui("pub.treat_total", [DisplayFormat.purse(count * price)])
	var bottles: Choice = await ctx.ui.input_number(
		ask,
		0,
		maxi(0, mini(50, IntOps.div_trunc(IntOps.s32(economy.get_money()), price))),
		0,
		-1,
		null,
		TextRef.ui("facility.pub.treat"),
		TextRef.ui("pub.treat_offer", [DisplayFormat.purse(price)]),
		total
	)
	if not d.valid():
		return d.result()
	if bottles.cancelled or bottles.value == 0:
		return FlowResult.make(FlowResult.Kind.CANCELLED)
	var commerce: int = ctx.state.port(port_id).commerce
	if commerce <= 0:
		Diagnostics.warn(&"pub.treat_commerce_invalid", {"port": port_id, "commerce": commerce})
	var strength: int = 0 if commerce <= 0 else IntOps.div_trunc(bottles.value * 200, commerce)
	economy.treat_pub(port_id, bottles.value, price)
	if not d.valid():
		return d.result()
	# 契约 29（portrait-callsites.md 2AFF1）：扣款与气氛之后，右下画随机脸（7E15 抽 R(3FFFh)）再印 24h。
	ctx.ui.show_portrait(
		DialogPortrait.Kind.RANDOM, DialogPortrait.random_face(ctx.rng.main, &"pub.treat.portrait")
	)
	await ctx.ui.show_text(TextRef.ui("pub.treat_reply", reply_args(ctx)))
	if not d.valid():
		return d.result()
	var invited: bool = false
	if ctx.services.story != null:
		var hint: FlowResult = await ctx.services.story.run_pub_treat_hint(ctx, port_id)
		if not d.valid():
			return d.result()
		if hint.kind not in [FlowResult.Kind.OK, FlowResult.Kind.CANCELLED]:
			return hint
		if hint.data.get("handled", false):
			return d.result()
		var invitation: FlowResult = await ctx.services.story.run_pub_invitation(ctx)
		if not d.valid():
			return d.result()
		if invitation.kind not in [FlowResult.Kind.OK, FlowResult.Kind.CANCELLED]:
			return invitation
		invited = invitation.data.get("invited", false)
	if not invited and commerce > 0:
		return await PubTreatRumorFlow.run(ctx, port_id, strength)
	return d.result()
