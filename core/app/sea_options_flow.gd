# K13 AP-5：中文267BD四项功能菜单，不等价于进程退出。
class_name SeaOptionsFlow
extends RefCounted


static func run(session: GameSession) -> FlowResult:
	session.manual_save_open = true
	var result: FlowResult = await _run(session)
	session.manual_save_open = false
	return result


static func _run(session: GameSession) -> FlowResult:
	var ctx: FlowContext = session.ctx
	var owner: GameState = ctx.state
	var cursor: MenuSpec.Cursor = MenuSpec.Cursor.new()
	while ctx.state == owner:
		var menu: MenuSpec = MenuSpec.make(&"app.sea_options")
		for index: int in 4:
			menu.options.append(MenuOption.make(index, TextRef.ui("sea_options.%d" % index)))
		var answer: Choice = await cursor.choose(ctx, menu)
		if ctx.state != owner:
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		if answer.cancelled or answer.value < 0 or answer.value > 3:
			return FlowResult.make()
		match answer.value:
			0:
				var result: FlowResult = await OptionsFlow.run(ctx)
				if result.kind == FlowResult.Kind.LOAD_REQUESTED:
					return result
			1:
				# 中文26836忽略普通AX返回，仍回功能菜单。
				var result: FlowResult = await SaveEntryFlow.run(session, false)
				if result.kind == FlowResult.Kind.LOAD_REQUESTED:
					return result
			2:
				var result: FlowResult = await SaveEntryFlow.run(session)
				if result.value != 0 or result.kind == FlowResult.Kind.LOAD_REQUESTED:
					return result
			3:
				var confirmed: Choice = await ctx.ui.confirm(TextRef.ui("title.return_confirm"))
				if ctx.state != owner:
					return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
				if confirmed.value != 0:
					return FlowResult.make(FlowResult.Kind.RETURN_TO_TITLE, 0x88)
	return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
