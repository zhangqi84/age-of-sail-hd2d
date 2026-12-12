# 验收：无（A3 ④ 教-03 赠献金额输入，分镜 4.5：上限＝现金，“捐后现金”一行，不设预设钮；规则不变）
extends GutTest

var ui: FacilityInteraction


func context() -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	ui = FacilityInteraction.new()
	return FlowContext.new(state, data, ui, events, Services.for_state(state, data, events))


func test_donate_card_after_line() -> void:
	var ctx: FlowContext = context()
	ctx.services.economy.hero().nation_id = 0
	ctx.state.player.money = 12345
	ui.choices = [Choice.answer(0)]
	await ChurchDonateFlow.run(ctx, 0)
	assert_eq(ui.number_prompts.size(), 1, "进了赠献金额输入")
	assert_eq(ui.number_results.size(), 1)
	var line: Callable = ui.number_results[0]
	var after: TextRef = line.call(2345)
	assert_eq(after.id, &"ui:church.after")
	var purse: TextRef = after.args[0]
	assert_eq(purse.id, DisplayFormat.purse(10000).id, "捐后现金按金块＋金币写")
	assert_eq(purse.args, DisplayFormat.purse(10000).args)
	assert_eq(ctx.state.player.money, 12345, "输入 0 不扣钱")
