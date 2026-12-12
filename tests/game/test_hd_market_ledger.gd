# 验收：无（确认稿 23 在真实设施宿主上同时保留类别选择、已确认行情与鼠标返回）
extends UiWalkTest


func test_market_facility_retains_confirmed_prices_and_accepts_next_input() -> void:
	if not ready_to_walk():
		return
	var ctx: FlowContext = session.ctx
	var port: int = maxi(0, ctx.state.world.current_port_id)
	main.presentation.present_facility(ctx.services.economy.begin_facility(&"market", port))
	await wait_process_frames(3)
	assert_true(ctx.ui.trade_desk())
	var ledger: HdLedgerView = A3Screens.of(main.ui).ledger
	for device: StringName in [&"keyboard", &"mouse"]:
		var walker: UiWalker = UiWalker.new(main, get_tree(), device)
		var visits: Array[String] = []
		var policy: Callable = func(w: UiWalker) -> Dictionary:
			assert_eq(w.menu_id(), LedgerSpec.MARKET)
			assert_true(ledger.visible)
			if not ledger.visible:
				return {"op": UiWalker.CANCEL}
			var statement: Label = ledger.find_child("Statement", true, false) as Label
			visits.append(statement.text)
			if visits.size() == 1:
				assert_null(ledger.find_child("Table", true, false))
				return {"op": UiWalker.PICK, "value": 1}
			assert_not_null(ledger.find_child("Table", true, false))
			assert_eq(ledger.current(), 1)
			return {"op": UiWalker.CANCEL}
		var task: Callable = func() -> void: await MarketRateFlow.run(ctx, port)
		var ended: bool = await walker.run(task, policy, 120)
		report(walker, device, ended)
		var text: TextRef = TextRef.of(
			MarketRateFlow.MESSAGE_151,
			[MarketRateFlow.category_name(1), ctx.state.port(port).market_rates[1] + 50]
		)
		assert_eq(visits, ["", main.ui.label(text).strip_edges()])
	ctx.services.economy.end_facility()
