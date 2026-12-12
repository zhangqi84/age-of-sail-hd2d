# 中文32564 / 父325D7：确认→扣50→显示→子流程；不足退出设施。
# 确认否不扣；子名单取消/无人/读档不退已付50；原FF映射CANCELLED。
# A3 ④（主导 11-16，DEC-MODERNIZE）：“显示”改为占卜师一句引子＋签文卡（FortuneCard），原句不再逐句念。
class_name FortuneMatesFlow
extends RefCounted


static func run(ctx: FlowContext, _port_id: int) -> FlowResult:
	var d: FacilityDialog = FacilityDialog.new(ctx)
	if not await d.fortune_fee():
		return d.result(true, d.leave_after_fee)
	# A3 占-03：选伙伴用名单＋人物卡（与旅馆名单同一张卡），直接选行即占卦。
	var options: Array[MenuOption] = []
	var rows: Array[Dictionary] = []
	for identifier: int in ctx.state.party.person_ids:
		var person: Person = ctx.state.person(identifier)
		if person != null:
			options.append(MenuOption.make(identifier, person.first_name))
			rows.append(LodgeGossipFlow.person_row(person))
	if options.is_empty():
		return d.result()
	var spec: PickListSpec = PickListSpec.make_pick(&"fortune.mates", options, &"person")
	spec.rows = rows
	var choice: Choice = await ctx.ui.choose(spec)
	if not d.valid():
		choice.cancelled = true
	if choice.cancelled:
		return d.result(true)
	var selected: Person = ctx.state.person(choice.value)
	if selected == null or not ctx.state.party.person_ids.has(choice.value):
		return d.result(true)
	var reading: Dictionary = FortuneReading.mates(selected)
	await FortuneCard.present(d, FortuneCard.mates(reading, selected))
	return d.result()
