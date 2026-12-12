# ST5中文32001/2F723：设施侧仅分派，任务状态归StoryService。
class_name GuildJobFlow
extends RefCounted


static func run(ctx: FlowContext, port_id: int) -> FlowResult:
	if ctx.services.story == null:
		ctx.services.economy.warn_unwired(&"story.service_unwired")
		var result: FlowResult = FlowResult.make()
		result.data["unimplemented"] = true
		return result
	return await ctx.services.story.run_task_accept(ctx, port_id)
