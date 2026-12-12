# ST5中文32001/2F723：设施侧仅分派，任务状态归StoryService。
class_name PalaceMeetRulerFlow
extends RefCounted


static func run(ctx: FlowContext, port_id: int) -> FlowResult:
	if ctx.services.story == null:
		ctx.services.economy.warn_unwired(&"story.service_unwired")
		var result: FlowResult = FlowResult.make()
		result.data["unimplemented"] = true
		return result
	var result: FlowResult = await ctx.services.story.run_palace_tasks(ctx, port_id)
	if result.kind == FlowResult.Kind.OK and result.data.get("ruler_menu_ready", false):
		return await PalaceGrantFlow.run(ctx, port_id)
	return result
