# K13：航行父层只传递领域返回，不在表现层决定进出港。
class_name SeaPhaseFlow
extends RefCounted


static func run(session: GameSession) -> FlowResult:
	if not session.sea_input_ready:
		Diagnostics.warn(&"app.sea_view_pending")
		return FlowResult.make(FlowResult.Kind.CANCELLED)
	var ctx: FlowContext = session.ctx
	while true:
		var ending: VoyageEnd = await ctx.services.voyage.run_voyage(ctx, session.from_port)
		session.from_port = -1
		if ending.kind == VoyageEnd.Kind.ARRIVED:
			var result: FlowResult = FlowResult.make(FlowResult.Kind.OK, 1)
			result.data["phase"] = "port"
			return result
		if ending.kind != VoyageEnd.Kind.LANDED:
			return ending.flow_result
		# 中文3A2B7：登陆菜单39F54返回后直接回航海指令循环（等待时保留地点并锚泊），
		# 原版没有独立陆上阶段；同一上下文继续航海，不切换阶段、不发phase_changed。
		if session.ctx != ctx:
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
	return FlowResult.make(FlowResult.Kind.CANCELLED)
