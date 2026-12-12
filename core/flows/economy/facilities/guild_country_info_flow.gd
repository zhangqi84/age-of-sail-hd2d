# 中文322B1：选六国→确认100→资金门→扣100→读取缓存→显示。
# 名单FF/确认否不扣；显示中取消不退款，不重新计算利润/随机，OK回菜单。
class_name GuildCountryInfoFlow
extends RefCounted


static func run(ctx: FlowContext, _port_id: int) -> FlowResult:
	var d: FacilityDialog = FacilityDialog.new(ctx)
	if not await d.show(162):
		return d.result()
	var options: Array[MenuOption] = []
	for nation: NationState in ctx.state.nations:
		if nation.id >= 0 and nation.id < NationDomain.KINGDOMS:
			var label: TextRef = CombatText.nation(nation.id)
			options.append(MenuOption.make(nation.id, label))
	var choice: Choice = await d.choose(&"guild.country", options)
	if choice.cancelled or choice.value < 0 or choice.value >= NationDomain.KINGDOMS:
		return d.result(true)
	if not await d.confirm(86, [], ConfirmCardSpec.quote(ctx.services.economy, "guild_info", 100)):
		if d.valid():
			await d.show(87)
		return d.result(true)
	if not ctx.services.economy.can_pay(100):
		await d.show(163)
		return d.result(true)
	ctx.services.economy.add_money(-100, &"guild.information")
	if not d.valid():
		return d.result()
	var world: WorldService = ctx.services.world
	var info: NationalInfo = world.get_national_info(choice.value)
	if info == null:
		return d.result()
	# A3 ④ 会-07：国家情报改为信息卡（定稿帧 07），数值仍是原版缓存的显示口径；舰队动向照旧在卡后念。
	var display: Choice = await ctx.ui.choose(GuildNationCard.spec(info))
	if not d.valid():
		return d.result()
	if display.cancelled:
		return d.result(true)
	if info.target_nation <= NationDomain.PIRATES:
		if not await d.show(
			88, [CombatText.nation(info.nation_id), CombatText.nation(info.target_nation)]
		):
			return d.result()
	elif not await d.show(853, [CombatText.nation(info.nation_id)]):
		return d.result()
	for destination: PortLocation in ctx.state.port_locations:
		if destination.id == info.destination_port_id:
			var name: Variant = destination.custom_name
			if destination.custom_name.is_empty():
				name = TextRef.of(StringName(destination.name_text_id))
			await d.show(89, [name])
			break
	return d.result()
