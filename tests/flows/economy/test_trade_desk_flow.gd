# 验收：无（单货柜台，用户 2026-11-05 选买卖方向 B，界面新增，规则不变）
extends GutTest


## 每次 choose 调一个回调改写柜台，返回动作；空表时取消。
class DeskInteraction:
	extends ScriptedInteraction
	var steps: Array[Callable] = []
	var desks: Array[StringName] = []

	func _init() -> void:
		super._init([], func(_message: String) -> void: pass)

	func trade_desk() -> bool:
		return true

	func choose(menu: MenuSpec) -> Choice:
		var desk: TradeDeskSpec = menu as TradeDeskSpec
		if desk != null:
			desks.append(desk.mode)
		if steps.is_empty():
			return Choice.cancel()
		var step: Callable = steps.pop_front()
		var value: int = step.call(desk)
		return Choice.cancel() if value < 0 else Choice.answer(value)

	func show_text(ref: TextRef) -> Choice:
		texts.append(ref)
		return Choice.answer(0)


var ui: DeskInteraction


func context() -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	state.ports[0].specialty_goods_id = -1
	var events: EventBus = EventBus.new()
	ui = DeskInteraction.new()
	return FlowContext.new(state, data, ui, events, Services.for_state(state, data, events))


func _deal(amount: int) -> Callable:
	return func(desk: TradeDeskSpec) -> int:
		desk.quantity = amount
		return TradeDeskSpec.DEAL


func _action(value: int) -> Callable:
	return func(_desk: TradeDeskSpec) -> int: return value


func test_buy_commits_the_chosen_ship_and_quantity_at_the_row_price() -> void:
	var ctx: FlowContext = context()
	var seen: Array[TradeDeskSpec] = []
	var price: Array[int] = []
	ui.steps = [
		func(desk: TradeDeskSpec) -> int:
			seen.append(desk)
			price.append(desk.row().price)
			desk.quantity = 3
			return TradeDeskSpec.DEAL
	]
	var before: int = ctx.services.economy.get_money()
	await BuyFlow.run(ctx, 0)
	assert_eq(ctx.services.economy.get_money(), before - price[0] * 3)
	var goods: int = seen[0].rows[0].goods_id
	var held: int = 0
	for entry: CargoEntry in ctx.services.economy.list_cargo():
		if entry.goods_id == goods and entry.ship_uid == seen[0].ship:
			held += entry.amount
	assert_eq(held, 3)


func test_cancel_changes_nothing() -> void:
	var ctx: FlowContext = context()
	var before: Dictionary = ctx.state.to_dict()
	var result: FlowResult = await BuyFlow.run(ctx, 0)
	assert_eq(result.kind, FlowResult.Kind.CANCELLED)
	assert_eq(ctx.state.to_dict(), before)


func test_row_under_half_price_blocks_deal_and_haggle() -> void:
	var ctx: FlowContext = context()
	ctx.state.player.money = 1
	var rows: Array[TradeDeskRow] = []
	ui.steps = [
		func(desk: TradeDeskSpec) -> int:
			rows.append(desk.row())
			return TradeDeskSpec.DEAL
	]
	var before: Dictionary = ctx.state.to_dict()
	await BuyFlow.run(ctx, 0)
	assert_false(rows[0].enabled)
	assert_eq(rows[0].reason.id, &"ui:market.insufficient_price")
	assert_eq(ctx.state.to_dict(), before)


func test_offer_at_threshold_sets_the_price_for_the_deal() -> void:
	var ctx: FlowContext = context()
	var economy: EconomyService = ctx.services.economy
	var agreed: Array[int] = []
	var seen_qty: Array[int] = []
	var seen_dealt: Array[bool] = []
	ui.steps = [
		func(desk: TradeDeskSpec) -> int:
			desk.quantity = 5
			return TradeDeskSpec.HAGGLE,
		func(desk: TradeDeskSpec) -> int:
			assert_eq(desk.stage, &"haggle")
			assert_eq(desk.say.id, &"ui:market.offer_price")
			var floor_price: int = TradeRules.bargain_floor(desk.asked, economy.bargain_rank(0))
			agreed.append(TradeRules.bargain_threshold(desk.asked, floor_price))
			desk.offer = agreed[0]
			return TradeDeskSpec.DEAL,
		func(desk: TradeDeskSpec) -> int:
			assert_eq(desk.stage, &"trade")
			assert_eq(desk.row().price, agreed[0])
			assert_false(desk.row().can_haggle, "讲成后不再讲")
			assert_eq(desk.say.id, &"ui:market.price_set")
			seen_qty.append(desk.quantity)
			desk.quantity = 2
			return TradeDeskSpec.DEAL,
		func(desk: TradeDeskSpec) -> int:
			seen_dealt.append(desk.just_dealt)
			assert_eq(desk.agreed.size(), 0, "成交后讲成的价作废")
			return -1,
	]
	var before: int = economy.get_money()
	await BuyFlow.run(ctx, 0)
	assert_eq(seen_qty, [5] as Array[int], "RCW-0276：议价成功后保留玩家已选数量，不重置为最大量")
	assert_eq(seen_dealt, [true] as Array[bool], "UX-004：刚成交返回本页带 just_dealt 标记")
	assert_eq(economy.get_money(), before - agreed[0] * 2)


func test_low_offer_answers_in_the_bubble_and_giving_up_keeps_the_money() -> void:
	var ctx: FlowContext = context()
	ctx.services.economy.hero().skills.clear()
	ui.steps = [
		_action(TradeDeskSpec.HAGGLE),
		func(desk: TradeDeskSpec) -> int:
			desk.offer = 1
			return TradeDeskSpec.DEAL,
		func(desk: TradeDeskSpec) -> int:
			assert_eq(desk.stage, &"haggle")
			assert_true(desk.say.id in [&"ui:market.counteroffer", &"ui:market.offer_rejected"])
			return -1,
		func(desk: TradeDeskSpec) -> int:
			assert_eq(desk.stage, &"trade")
			assert_null(desk.say)
			assert_true(desk.row().can_haggle)
			return -1,
	]
	var before: Dictionary = ctx.state.to_dict()
	await BuyFlow.run(ctx, 0)
	assert_eq(ctx.state.to_dict(), before)
	assert_eq(ui.texts.size(), 0, "讲价不弹对话框")


func test_switch_moves_between_buy_and_sell_without_leaving() -> void:
	var ctx: FlowContext = context()
	ui.steps = [_deal(1), _action(TradeDeskSpec.SWITCH), _action(TradeDeskSpec.SWITCH)]
	await EconomyCommands.run(ctx, &"market", &"buy", 0)
	var modes: Array[StringName] = [&"market_buy", &"market_buy", &"market_sell", &"market_buy"]
	assert_eq(ui.desks, modes)


func test_sell_all_empties_the_row_and_reports_when_nothing_is_left() -> void:
	var ctx: FlowContext = context()
	var economy: EconomyService = ctx.services.economy
	ui.steps = [_deal(2), _action(TradeDeskSpec.SWITCH), _action(TradeDeskSpec.ALL)]
	await EconomyCommands.run(ctx, &"market", &"buy", 0)
	assert_eq(economy.list_cargo().size(), 0)
	var last: StringName = ui.desks[ui.desks.size() - 1]
	assert_eq(last, &"market_sell")
	assert_gt(ui.texts.size(), 0, "卖空后照旧提示")


func test_shop_sell_marks_equipped_and_unsellable_rows() -> void:
	var ctx: FlowContext = context()
	ctx.state.party.item_ids.fill(-1)
	ctx.state.party.item_ids[0] = 0
	for equipped: bool in [true, false]:
		ctx.state.items[0].equipped = equipped
		ctx.state.items[0].rating_or_discovery = 1 if equipped else 0
		var rows: Array[TradeDeskRow] = []
		ui.steps = [
			func(desk: TradeDeskSpec) -> int:
				rows.append(desk.row())
				return TradeDeskSpec.DEAL
		]
		var before: Dictionary = ctx.state.to_dict()
		await ItemShopSellFlow.run(ctx, 0)
		assert_false(rows[0].enabled)
		assert_eq(rows[0].tag_good, equipped)
		assert_eq(rows[0].reason.id, FacilityText.message(333 if equipped else 929).id)
		assert_eq(ctx.state.to_dict(), before)


func test_shop_sell_counter_price_keeps_the_luck_roll() -> void:
	for roll: int in [1, 100]:
		var ctx: FlowContext = context()
		var economy: EconomyService = ctx.services.economy
		ctx.state.party.item_ids.fill(-1)
		ctx.state.party.item_ids[0] = 0
		ctx.state.items[0].equipped = false
		ctx.state.items[0].rating_or_discovery = 1
		economy.hero().luck = 50
		var rng: TestSequenceRng = TestSequenceRng.new([roll])
		ctx.rng.main = rng
		var first: Array[int] = []
		var second: Array[int] = []
		var said: Array[TextRef] = []
		ui.steps = [
			func(desk: TradeDeskSpec) -> int:
				first.append(desk.row().price)
				return TradeDeskSpec.HAGGLE,
			func(desk: TradeDeskSpec) -> int:
				second.append(desk.row().price)
				said.append(desk.say)
				return -1,
		]
		await ItemShopSellFlow.run(ctx, 0)
		assert_eq(rng.bounds, [100])
		var counter: int = FacilityRules.counter_quote(first[0], economy.hero().charm)
		assert_eq(second[0], counter if roll == 1 else first[0])
		if roll == 1:
			# RC-268 二口价在柜台行里（second[0]）；A3 问题 12：台词只说一句，不带价格。
			var say: TextRef = said[0]
			assert_eq(say.id, &"ui:facility.say.item_shop.counter")
			assert_true(say.args.is_empty(), "台词不带价格")
		else:
			# RC-277：没过运气不报价，店员说一句回绝，仍可再讲。
			var refused: TextRef = said[0]
			assert_not_null(refused, "检定没过也有台词")
			if refused != null:
				assert_eq(refused.id, &"ui:item_shop.counter_refused")


## UX-051：同槽按实际攻防比较；同品级不抹平差异，其他槽和非装备的数值不参与比较。
func test_shop_gear_grade_and_comparison_buy_and_sell() -> void:
	var ctx: FlowContext = context()
	var items: Array[Dictionary] = ctx.data.rows_for_test(&"items")
	ctx.state.calendar.tick = 0
	ctx.state.port(0).shop_item_ids = [0, 1, 2]
	ctx.state.party.item_ids.fill(-1)
	for id: int in 5:
		items[id]["category"] = [3, 6, 7, 0, 6][id]
		ctx.state.items[id].rating_or_discovery = 20
		ctx.state.items[id].equipped = false
		ctx.state.party.item_ids[id] = id
	var desk: TradeDeskSpec = TradeDeskSpec.start(&"shop_buy")
	for slot: int in [0, 1]:
		var other: ItemState = ctx.state.items[4 - slot]
		other.equipped = true
		var worn: ItemState = ctx.state.items[3 + slot]
		worn.equipped = false
		TradeDeskRows.shop_buy(ctx, 0, desk)
		assert_eq(desk.rows[slot].comparison.id, &"ui:trade.unequipped")
		assert_null(desk.rows[slot].current)
		assert_null(desk.rows[2].grade)
		assert_null(desk.rows[2].comparison)
		var grades: Array[int] = [2, 1]
		assert_eq(desk.rows[slot].grade.id, ItemUseRules.grade_text(grades[slot]).id)
		worn.equipped = true
		for rating: int in [10, 20, 30, 21]:
			worn.rating_or_discovery = rating
			var key: StringName = &"ui:trade.equal"
			if rating != 20:
				key = &"ui:trade.stronger" if rating < 20 else &"ui:trade.weaker"
			var before: Dictionary = ctx.state.to_dict()
			TradeDeskRows.shop_buy(ctx, 0, desk)
			assert_eq(desk.rows[slot].comparison.id, key)
			var selling: TradeDeskSpec = TradeDeskSpec.start(&"shop_sell")
			TradeDeskRows.shop_sell(ctx, selling)
			assert_eq(selling.rows[slot].comparison.id, key)
			assert_eq(selling.rows[slot].current.id, &"ui:trade.current_gear")
			assert_null(selling.rows[2].comparison)
			var own: TradeDeskRow = selling.rows[3 + slot]
			assert_true(own.tag_good)
			assert_not_null(own.grade)
			assert_null(own.comparison)
			assert_null(own.current)
			assert_eq(ctx.state.to_dict(), before)
