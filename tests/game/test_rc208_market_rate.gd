# 验收：无（RC-208 交易所行情页缺陷回归）
# 选类别后要看得到行情与买卖价。原先表写在类别菜单标题里，HD 设施子菜单不显示标题，表看不到；
# 改为追加到对话区，回类别列表时留着显示。
extends UiWalkTest


func test_rate_table_shows_in_dialogue_after_pick() -> void:
	if not ready_to_walk():
		return
	var ctx: FlowContext = session.ctx
	var port: int = ctx.state.world.current_port_id
	if port < 0:
		port = 0
	var walker: UiWalker = UiWalker.new(main, get_tree(), &"keyboard")
	var picks: Array[int] = [0]
	var shown: Array[String] = []
	var policy: Callable = func(w: UiWalker) -> Dictionary:
		if w.menu_id() == &"market.rate" and picks[0] == 0:
			picks[0] = 1
			return {"op": UiWalker.PICK, "value": 0}
		if w.menu_id() == &"market.rate" and main.text_box.active:
			shown.append(main.text_box._text.text)
		return {"op": UiWalker.CANCEL}
	var task: Callable = func() -> void: await MarketRateFlow.run(ctx, port)
	var ended: bool = await walker.run(task, policy)
	report(walker, &"keyboard", ended)
	assert_eq(shown.size(), 1, "选类别后回到列表时对话区有字")
	var said: String = main.ui.label(
		TextRef.of(
			MarketRateFlow.MESSAGE_151,
			[MarketRateFlow.category_name(0), ctx.state.port(port).market_rates[0] + 50]
		)
	)
	if not shown.is_empty():
		assert_true(shown[0].begins_with(said.substr(0, 4)), "先说行情：%s" % shown[0])
