# #291/#317/#326 中文25F6C MENU27“船长变更/人事变更/水手编组/水手比例/舰船销毁/积载分配”，港内与海上共用。
# 原版同一函数，无港号CAE分支；菜单本身不推进时间或抽随机，子项返回后留在菜单。
class_name OrganizationMenuFlow
extends RefCounted

const TEXT: Array[int] = [0x3dc, 0x3e5, 0x3ee, 0x3f7, 0x400, 0x409]


## 25F86..25FA2：无活动船禁0/2/3/4/5，无伙伴禁1。
static func enabled(ctx: FlowContext) -> Array[bool]:
	var ships: bool = not SupplyRules.active(ctx.state).is_empty()
	var mates: bool = not ctx.services.fleet.list_crew_members().is_empty()
	return [ships, mates, ships, ships, ships, ships]


static func menu(ctx: FlowContext, key: StringName) -> MenuSpec:
	var mask: Array[bool] = enabled(ctx)
	var result: MenuSpec = MenuSpec.make(key)
	for index: int in TEXT.size():
		var option: MenuOption = MenuOption.make(
			index, InformationText.menu(TEXT[index]), mask[index]
		)
		# A2 城市 09（主导 11-12）：没有伙伴时“人事变更”灰显并挂“没有伙伴”小签，说明为什么不能选。
		if index == 1 and not mask[index]:
			option.note = TextRef.ui("fleet.no_mates_tag")
		result.options.append(option)
	return result


static func run(ctx: FlowContext, key: StringName) -> FlowResult:
	var owner: GameState = ctx.state
	var fleet: FleetService = ctx.services.fleet
	while ctx.state == owner:
		var spec: MenuSpec = menu(ctx, key)
		var answer: Choice = await ctx.ui.choose(spec)
		if ctx.state != owner:
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		if answer.cancelled or answer.value == 255:
			return FlowResult.make()
		if (
			answer.value < 0
			or answer.value >= spec.options.size()
			or not spec.options[answer.value].enabled
		):
			continue
		var result: FlowResult = FlowResult.make()
		match answer.value:
			0:
				result = await PostAssignFlow.new().run_captains(ctx, fleet, spec)
			1:
				result = await PostAssignFlow.new().run(ctx, fleet, spec)
			2:
				# 中文24145/2414B：编组入口先清人数WORD与健康BYTE。
				result = await CrewAssignFlow.run_reassign(ctx, fleet, CrewRules.new(0, 0), spec)
			3:
				result = await run_ratios(ctx, fleet, CrewAssignFlow.run)
			4:
				result = await ScrapShipFlow.run(ctx)
			5:
				result = await ShipCargoAllocateFlow.run_city(ctx, spec.title)
		if ctx.state != owner:
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		if result.kind not in [FlowResult.Kind.OK, FlowResult.Kind.CANCELLED]:
			return result
	return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)


## 中文2453D/24558：先选活动船再进比例子流程；与子流程共用终态协议。
static func run_ratios(ctx: FlowContext, fleet: FleetService, runner: Callable) -> FlowResult:
	var owner: GameState = ctx.state
	while ctx.state == owner:
		var answer: Choice = await ShipyardUi.pick_ship(ctx, &"city.sidebar.crew_ratio.ship")
		if ctx.state != owner:
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		if answer.cancelled:
			return FlowResult.make()
		var result: FlowResult = await runner.call(ctx, fleet, answer.value)
		if ctx.state != owner:
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		if result.kind not in [FlowResult.Kind.OK, FlowResult.Kind.CANCELLED]:
			return result
	return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
