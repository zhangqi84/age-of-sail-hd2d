# #317/#326 中文26038 MENU28“侦察/交涉/战斗/队形变更/粮食分配/酬金设定”，港内与海上共用。
# 菜单本身不推进时间或抽随机；第2项“战斗”与交涉开战后关闭菜单（260BA→2609F SI=1），其余留在菜单。
class_name CommandMenuFlow
extends RefCounted

const TEXT: Array[int] = [0x414, 0x41b, 0x422, 0x429, 0x432, 0x43b]


## 26051..26079：CAE非FF（港内）禁0..2；无活动船禁3、4；无伙伴禁5。
static func enabled(ctx: FlowContext) -> Array[bool]:
	var sea: bool = ctx.state.world.current_port_id == -1
	var ships: bool = not SupplyRules.active(ctx.state).is_empty()
	var mates: bool = not ctx.services.fleet.list_crew_members().is_empty()
	return [sea, sea, sea, ships, ships, mates]


static func menu(ctx: FlowContext, key: StringName) -> MenuSpec:
	var mask: Array[bool] = enabled(ctx)
	var result: MenuSpec = MenuSpec.make(key)
	var sea: bool = ctx.state.world.current_port_id == -1
	for index: int in TEXT.size():
		# DEC-FLEET-MENU-SPLIT：队形变更（原第 3 项）已迁入独立“舰队”指令树；
		# A2（DEC-MODERNIZE）：港内永远灰的侦察、交涉、战斗不列出；其余选项值保持不变。
		if index == 3 or (not sea and index < 3):
			continue
		result.options.append(
			MenuOption.make(index, InformationText.menu(TEXT[index]), mask[index])
		)
	return result


static func run(ctx: FlowContext, key: StringName) -> FlowResult:
	var owner: GameState = ctx.state
	var cursor: MenuSpec.Cursor = MenuSpec.Cursor.new()
	while ctx.state == owner:
		var spec: MenuSpec = menu(ctx, key)
		var mask: Array[bool] = enabled(ctx)
		var answer: Choice = await cursor.choose(ctx, spec)
		if ctx.state != owner:
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		if answer.cancelled or answer.value == 255:
			return FlowResult.make()
		if (
			answer.value < 0
			or answer.value >= mask.size()
			or answer.value == 3
			or not mask[answer.value]
		):
			continue
		var result: FlowResult = FlowResult.make()
		match answer.value:
			0:
				result = await SeaScoutFlow.run(ctx)
			1:
				# 25C6D：交涉返回0（对方开战）时关闭菜单，其余留在菜单。
				result = await SeaNegotiateFlow.run(ctx)
				if result.data.get("close", false) == true:
					return result
			2:
				return await SeaAttackFlow.run(ctx)
			4:
				result = await RationFlow.run(ctx)
			5:
				result = await WageSetFlow.run(ctx, spec)
		if ctx.state != owner:
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		if result.kind not in [FlowResult.Kind.OK, FlowResult.Kind.CANCELLED]:
			return result
	return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
