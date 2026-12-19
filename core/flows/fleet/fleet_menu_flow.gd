# DEC-FLEET-MENU-SPLIT（用户 2026-12-15 拍板 Q4-A）：港内与海上统一拆出独立“舰队”指令树，
# 集中队形变更、水手编组、水手比例、积载分配与舰船销毁五项；规则子流程全部复用，不改任何数值或随机。
class_name FleetMenuFlow
extends RefCounted

const FORMATION: int = 0
const CREW: int = 1
const RATIO: int = 2
const CARGO: int = 3
const SCRAP: int = 4

## 原版 MENU28 第 3 项队形变更与 MENU27 第 2/3/5/4 项文本偏移。
const TEXT: Array[int] = [0x429, 0x3ee, 0x3f7, 0x409, 0x400]


## 25F86..25FA2 / 26051..26079：五项均在无活动船时禁用。
static func enabled(ctx: FlowContext) -> Array[bool]:
	var ships: bool = not SupplyRules.active(ctx.state).is_empty()
	return [ships, ships, ships, ships, ships]


static func menu(ctx: FlowContext, key: StringName) -> MenuSpec:
	var mask: Array[bool] = enabled(ctx)
	var result: MenuSpec = MenuSpec.make(key)
	for index: int in TEXT.size():
		result.options.append(
			MenuOption.make(index, InformationText.menu(TEXT[index]), mask[index])
		)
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
			FORMATION:
				result = await FormationFlow.run(ctx, spec)
			CREW:
				# 中文24145/2414B：编组入口先清人数WORD与健康BYTE。
				result = await CrewAssignFlow.run_reassign(ctx, fleet, CrewRules.new(0, 0), spec)
			RATIO:
				result = await OrganizationMenuFlow.run_ratios(ctx, fleet, CrewAssignFlow.run)
			CARGO:
				result = await ShipCargoAllocateFlow.run_city(ctx, spec.title)
			SCRAP:
				result = await ScrapShipFlow.run(ctx)
		if ctx.state != owner:
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		if result.kind not in [FlowResult.Kind.OK, FlowResult.Kind.CANCELLED]:
			return result
	return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
