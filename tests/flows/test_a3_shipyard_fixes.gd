# 验收：无（A3 船厂盘点【错】项：船-01“可领取”纸签、船-02/09 确认改问句卡；判定与作答不变）
# 主导 11-21 定：三处旧是/否框换成码-03 那套确认卡；订单造好时根菜单“造新船”行尾写“可领取”。
extends GutTest


func context(answers: Array[Dictionary]) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	return FlowContext.new(
		state,
		data,
		ScriptedInteraction.new(answers, fail_test),
		events,
		Services.for_state(state, data, events)
	)


func _order(ctx: FlowContext, days: int) -> int:
	var uid: int = ctx.services.fleet.acquire_ship_at(0, ShipRules.ACTIVE_CAPACITY, false, &"test")
	ctx.services.fleet.prepare_ship(uid, 0, 50, 0)
	ctx.state.port(0).order_days = days
	return uid


func test_ready_only_when_order_is_done() -> void:
	var ctx: FlowContext = context([])
	ctx.state.port(0).order_days = 255
	assert_false(ShipyardDeliveryFlow.ready(ctx, 0), "没有订单")
	_order(ctx, 5)
	assert_false(ShipyardDeliveryFlow.ready(ctx, 0), "还差 5 天")
	ctx.state.port(0).order_days = 0
	assert_true(ShipyardDeliveryFlow.ready(ctx, 0), "造好了")


func test_root_menu_notes_ready_order() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	var ui: FacilityInteraction = FacilityInteraction.new()
	var ctx: FlowContext = FlowContext.new(
		state, data, ui, events, Services.for_state(state, data, events)
	)
	_order(ctx, 0)
	await FacilityMenuFlow.run(ctx, &"shipyard", 0)
	var menu: MenuSpec = ui.menus[0]
	var commands: Array = FacilityMenuFlow.COMMANDS[&"shipyard"]
	var built: MenuOption = menu.options[commands.find(&"new_ship")]
	assert_not_null(built.note, "造新船行尾有纸签")
	if built.note != null:
		assert_eq(built.note.id, &"ui:facility.shipyard.ready")


func test_delivery_asks_with_question_card() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "confirm:ui:shipyard.finished", "choose": 0},
			{"expect": "show_text:ui:shipyard.message"}
		]
	)
	_order(ctx, 0)
	var result: FlowResult = await ShipyardDeliveryFlow.run(ctx, 0)
	assert_eq(result.kind, FlowResult.Kind.CANCELLED, "答否暂时保管")
	var scripted: ScriptedInteraction = ctx.ui._interaction
	# 文字句也会把“下一次的卡”清成 null 记一笔，取第一笔（交付确认）。
	assert_false(scripted.confirm_cards.is_empty())
	if scripted.confirm_cards.is_empty():
		return
	var card: ConfirmCardSpec = scripted.confirm_cards[0]
	assert_not_null(card, "交付确认带卡")
	if card != null:
		assert_eq(card.layout, ConfirmCardSpec.LAYOUT_QUESTION)
	assert_eq(scripted.remaining(), 0)
