# #291/#317/#326 中文25F6C MENU27；DEC-FLEET-MENU-SPLIT（用户 2026-12-15 拍板 Q4-A）港内与海上统一拆分：
# “人事”保留“船长变更/人事变更”两项，“舰队”承接队形、水手编组、水手比例、积载分配、舰船销毁（FleetMenuFlow）。
# 菜单本身不推进时间或抽随机，子项返回后留在菜单。
class_name OrganizationMenuFlow
extends RefCounted

const TEXT: Array[int] = [0x3dc, 0x3e5]


## 25F86..25FA2：无活动船禁 0，无伙伴禁 1。
static func enabled(ctx: FlowContext) -> Array[bool]:
	var ships: bool = not SupplyRules.active(ctx.state).is_empty()
	var mates: bool = not ctx.services.fleet.list_crew_members().is_empty()
	return [ships, mates]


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
	var cursor: MenuSpec.Cursor = MenuSpec.Cursor.new()
	while ctx.state == owner:
		var spec: MenuSpec = menu(ctx, key)
		var answer: Choice = await cursor.choose(ctx, spec)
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
		if ctx.state != owner:
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		if result.kind not in [FlowResult.Kind.OK, FlowResult.Kind.CANCELLED]:
			return result
	return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)


## 中文2453D/24558：先选活动船再进比例子流程；与子流程共用终态协议。
static func run_ratios(ctx: FlowContext, fleet: FleetService, runner: Callable) -> FlowResult:
	var owner: GameState = ctx.state
	var cursor: MenuSpec.Cursor = MenuSpec.Cursor.new()
	while ctx.state == owner:
		var answer: Choice = await ShipyardUi.pick_ship(
			ctx, &"city.sidebar.crew_ratio.ship", -1, {}, -1, cursor
		)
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
