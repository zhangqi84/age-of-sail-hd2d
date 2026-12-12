# #293 建筑7：中文MAIN SHA5854c3fc…，33234..3329C首个同港居民按类别分派。
# 复用 MOD08 契约/报告/宝图，不重新实现公式；类别2/3教学见 SkillTeachingFlow（#319）。
class_name NotableFacilityFlow
extends RefCounted


static func run(ctx: FlowContext, port_id: int) -> FlowResult:
	var world: WorldService = ctx.services.world
	var resident: Notable = null
	for candidate: Notable in ctx.state.notables:
		if candidate.port_id == port_id:
			resident = candidate
			break
	if resident == null:
		var dialog: WorldDialog = WorldDialog.new(ctx, world)
		await dialog.show(933)
		return dialog.result()
	var economy: EconomyService = ctx.services.economy
	var owner: GameState = ctx.state
	economy.begin_facility(&"scholar", port_id)
	var result: FlowResult = FlowResult.make()
	match resident.category:
		0:
			result = await CollectorFlow.run(ctx, world, resident)
		1:
			result = await CartographerFlow.run(ctx, world, resident)
		_:
			if SkillTeachingFlow.is_resident_category(resident.category):
				# 中文DS:B4E4第2/3项：32FB6测量、330F5炮术（#319）。
				var dialog: WorldDialog = WorldDialog.new(ctx, world)
				# 契约 29（portrait-callsites.md 32FD0/3310F）：7EAC 画居民，教学结束由建筑 7 关窗。
				ctx.ui.show_portrait(DialogPortrait.Kind.RESIDENT, resident.id)
				await SkillTeachingFlow.resident(dialog, resident.category)
				DialogPortrait.close(ctx)
				result = dialog.result()
			else:
				# 原far表只有4项；更高类别无原版处理，不猜。
				Diagnostics.warn(
					&"app.notable_category_unwired",
					{"resident_id": resident.id, "category": resident.category}
				)
	economy.end_facility()
	if ctx.state != owner:
		return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
	return result
