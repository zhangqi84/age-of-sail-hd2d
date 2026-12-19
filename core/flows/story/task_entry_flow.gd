# CH32001/31EB8/2F723；任务脚本与入口的局部返回不同，拒绝复用三行快照。
class_name TaskEntryFlow
extends RefCounted


static func accept(ctx: FlowContext, service: StoryService, port: int) -> FlowResult:
	var owner: GameState = ctx.state
	var services: Services = ctx.services
	var bank: StoryVars = StoryVars.new(owner.story, "public")
	if owner.story.public_phase & 255 != 0:
		return await TaskNativeFlow.guild_help(ctx, port)
	if bank.flag("flag_16") and bank.flag("flag_17"):
		var first: FlowResult = await TaskUi.message(
			ctx, 0x19a + (owner.person(owner.player.hero_id).nation_id & 15)
		)
		return await TaskUi.message(ctx, 0x3a4) if first.kind == FlowResult.Kind.OK else first
	# 本接口消费进建筑selector6已生成的V0..5，不重新播种/生成候选。
	var offers: Array[TaskOffer] = TaskRules.offers(owner, port)
	if offers.is_empty():
		return FlowResult.make()
	var last_row: int = -1
	while true:
		var options: Array[MenuOption] = []
		for offer: TaskOffer in offers:
			options.append(MenuOption.make(offer.row, offer_label(offer)))
		var spec: TaskOfferMenuSpec = TaskOfferMenuSpec.of(options, offers)
		# UX-007：拒绝委托或“再看看”回到名单时保留原焦点行，不跳回第一行。
		if last_row >= 0:
			spec.focus_value = last_row
		var answer: Choice = await ctx.ui.choose(spec)
		if ctx.state != owner or ctx.services != services:
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		if answer.cancelled:
			return FlowResult.make(FlowResult.Kind.CANCELLED)
		last_row = answer.value
		# A3 会-03：委托书上的“再看看”只是留在名单。
		if PickListSpec.action_of(answer) == TaskOfferMenuSpec.BROWSE:
			continue
		if answer.value < 0 or answer.value >= offers.size():
			return FlowResult.make(FlowResult.Kind.CANCELLED)
		var offer: TaskOffer = offers[answer.value]
		owner.story.public_phase = offer.mode << 8
		# CH320E7读取当时V3+r；行type为局部快照，seed槽不是持久副本。
		bank.write("v8", TaskRules.number(bank, 3 + answer.value))
		var result: FlowResult = await TaskDispatch.run(ctx, service, port, 6, "public")
		if ctx.state != owner or ctx.services != services or result.kind != FlowResult.Kind.OK:
			return result
		if result.data.get("matched", false):
			owner.story.public_phase = IntOps.u8(TaskRules.number(bank, 6))
		else:
			owner.story.public_phase &= 255
		if owner.story.public_phase != 0:
			ctx.events.emit(
				&"story.task_accepted", {"task": owner.story.public_phase, "port": port}
			)
			return result
	return FlowResult.make()


## RC-116 现代化改动（DEC-MODERNIZE，用户 11-01 定）：同名委托按出现顺序加“（一）（二）”，
## 只出现一次的照原版只写种类名；不算港名，不跑任务脚本。
static func offer_label(offer: TaskOffer) -> TextRef:
	var name: TextRef = TextRef.ui("story.task_offer", [offer.mode])
	if offer.duplicate_index <= 0:
		return name
	return TextRef.ui(
		"story.task_offer_index", [name, TextRef.ui("common.cn_number.%d" % offer.duplicate_index)]
	)


static func palace(ctx: FlowContext, service: StoryService, port: int) -> FlowResult:
	var owner: GameState = ctx.state
	var bank: StoryVars = StoryVars.new(owner.story, "public")
	var hero: Person = owner.person(owner.player.hero_id)
	var location: PortLocation = NationDomain.location(owner, port)
	if hero == null or location == null:
		return FlowResult.make(FlowResult.Kind.CANCELLED)
	if ((location.nation_id ^ hero.nation_id) & 15) == 0 and bank.flag("flag_17"):
		owner.story.public_phase = IntOps.u8(TaskRules.number(bank, 30))
		var admitted: FlowResult = await TaskDispatch.run(ctx, service, port, 5, "public")
		if admitted.kind != FlowResult.Kind.OK:
			return admitted
	for scope: String in ["personal", "public"]:
		var result: FlowResult = await TaskDispatch.run(ctx, service, port, 21, scope)
		if result.kind != FlowResult.Kind.OK or not result.data.get("normal_return", true):
			return result
	# 中文2F784 AX=37h：MENU55普通申请由K08接手，不能捏造第二次任务回报。
	var result: FlowResult = FlowResult.make()
	result.data["ruler_menu_ready"] = true
	return result
