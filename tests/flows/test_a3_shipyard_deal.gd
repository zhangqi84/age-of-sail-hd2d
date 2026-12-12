# 验收：无（A3 船-05 议价卡与开价卡，界面新增；成交与议价的判定、随机与付款不变）
# 用户 11-21 批定稿帧 23、24：成交＝原版答“是”，还价＝原版答“否”进入议价，“算了”直接退回、不说话不付款。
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


func _deal() -> Dictionary:
	return {"type_id": 0, "sub": TextRef.ui("shipyard.deal.used"), "old_uid": -1}


func test_deal_card_spec_carries_ship_and_cash_after_credit() -> void:
	var ctx: FlowContext = context([])
	ctx.state.player.money = 24580
	var card: ConfirmCardSpec = ConfirmCardSpec.deal(
		ctx.services.economy, TextRef.ui("confirm.unit"), 3, null, 18000, 4200
	)
	assert_eq(card.layout, ConfirmCardSpec.LAYOUT_DEAL)
	assert_eq(card.deal_ship_type, 3)
	assert_eq(card.amount, 18000)
	assert_eq(card.money, 24580)
	assert_eq(card.money_after, 24580 + 4200 - 18000, "付后现金算上旧船折价")


func test_dismiss_backs_out_without_haggling_or_paying() -> void:
	var ctx: FlowContext = context([{"expect": "confirm:ui:shipyard.confirm", "cancelled": true}])
	ctx.state.player.money = 10000
	ctx.rng.main.set_trace(true)
	var result: FlowResult = await ShipyardUi.negotiate(
		ctx, 1000, 0, false, TextRef.ui("confirm.unit"), _deal()
	)
	assert_eq(result.kind, FlowResult.Kind.CANCELLED)
	assert_eq(ctx.state.player.money, 10000)
	assert_eq(ctx.rng.main.trace().size(), 0, "算了不抽随机")
	var ui: ScriptedInteraction = ctx.ui._interaction
	assert_eq(ui.remaining(), 0, "不进开价")


func test_accept_pays_asking_price() -> void:
	var ctx: FlowContext = context([{"expect": "confirm:ui:shipyard.confirm", "choose": 1}])
	ctx.state.player.money = 10000
	var result: FlowResult = await ShipyardUi.negotiate(
		ctx, 1000, 0, false, TextRef.ui("confirm.unit"), _deal()
	)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(result.value, 1000, "成交按要价")


func test_haggle_is_original_no_and_offer_card_gets_rows() -> void:
	# 同 test_shipyard_flow 低价被拒（seed 1 普通拒绝）：还价＝原版答“否”，随机与结果不变。
	var ctx: FlowContext = context(
		[
			{"expect": "confirm:ui:shipyard.confirm", "choose": 0},
			{"expect": "input_number:ui:shipyard.message", "choose": 0},
			{"expect": "show_text:ui:shipyard.message"}
		]
	)
	ctx.state.person(0).charm = 0
	ctx.state.daily.action_condition_2 = false
	ctx.rng.main.seed_state = 1
	ctx.rng.main.set_trace(true)
	var result: FlowResult = await ShipyardUi.negotiate(
		ctx, 1000, 0, false, TextRef.ui("confirm.unit"), _deal()
	)
	assert_eq(result.kind, FlowResult.Kind.CANCELLED)
	assert_eq(ctx.rng.main.trace().size(), 1)
	assert_eq(ctx.state.player.money, 10000)
	var rows: Array[Array] = ShipyardUi._offer_rows(18000, 4200, 2000)
	assert_eq(rows.size(), 2, "换购时要价、旧船折价两行")
	var label: TextRef = rows[1][0]
	assert_eq(label.id, &"ui:shipyard.deal.credit")
	assert_eq(ShipyardUi._offer_rows(18000, 0, -1).size(), 1, "不换购只有要价")
