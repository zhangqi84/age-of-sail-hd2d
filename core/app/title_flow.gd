# K13 AP-3：中文1C168/1C196/1C1F2/1C204四槽。
class_name TitleFlow
extends RefCounted


static func run(session: GameSession, load_entry: Callable = Callable()) -> FlowResult:
	var ctx: FlowContext = session.ctx
	var owner: GameState = ctx.state
	# A4 结-13：结局前存过档的结局放完回到标题，出一张短讯（标题画面自己画，焦点仍在“读取进度”）。
	if session.title_notice != null:
		ctx.events.emit(&"app.title_notice", {"text": session.title_notice})
		session.title_notice = null
	while ctx.state == owner:
		var menu: MenuSpec = MenuSpec.make(&"app.title")
		menu.cancellable = false
		var keys: Array[String] = ["title.load", "title.new", "title.options", "title.quit"]
		for index: int in 4 if session.supports_quit else 3:
			menu.options.append(MenuOption.make(index, TextRef.ui(keys[index])))
		var choice: Choice = await ctx.ui.choose(menu)
		if ctx.state != owner:
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		if choice.cancelled:
			continue
		match choice.value:
			0:
				if load_entry.is_valid():
					var loaded: FlowResult = await load_entry.call(session)
					if loaded.value != 0 or loaded.kind == FlowResult.Kind.LOAD_REQUESTED:
						return loaded
			1:
				var result: FlowResult = FlowResult.make(FlowResult.Kind.OK, 1)
				result.data["phase"] = "new_game"
				return result
			2:
				var result: FlowResult = await OptionsFlow.run(ctx)
				if result.kind == FlowResult.Kind.LOAD_REQUESTED:
					return result
			3:
				if not session.supports_quit:
					continue
				var answer: Choice = await ctx.ui.confirm(TextRef.ui("title.quit_confirm"))
				if ctx.state != owner:
					return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
				if answer.value != 0:
					var result: FlowResult = FlowResult.make(FlowResult.Kind.OK, 0x80)
					result.data["phase"] = "quit"
					return result
	return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
