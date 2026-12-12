# 需求：REQ-M06-SERVICE   验收：ACC-M06-SERVICE、ACC-X-STAGED-CANCEL
extends GutTest


func context(answers: Array[Dictionary] = []) -> FlowContext:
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


## ACC-M06-SERVICE-C24
func test_lodge_rest_is_free_request_without_time_or_random_and_exits_parent() -> void:
	var ctx: FlowContext = context()
	ctx.state.player.money = 0
	var tick: int = ctx.state.calendar.tick
	var rng: TestSequenceRng = TestSequenceRng.new([])
	ctx.rng.main = rng
	var result: FlowResult = await EconomyCommands.run(ctx, &"lodge", &"check_in", 0)
	assert_true(ctx.state.daily.action_condition_128)
	var leaves: bool = result.data.get("leave_facility", false)
	assert_true(leaves)
	assert_eq(ctx.state.calendar.tick, tick)
	assert_eq(ctx.state.player.money, 0)
	assert_eq(rng.bounds.size(), 0)
	assert_not_null(GameState.from_dict(ctx.state.to_dict()))


## ACC-M06-SERVICE-C33
func test_public_task_entries_are_explicit_unimplemented_without_rng() -> void:
	for pair: Array in [[&"palace", &"meet_ruler"], [&"guild", &"job"]]:
		var ctx: FlowContext = context()
		var rng: TestSequenceRng = TestSequenceRng.new([])
		ctx.rng.main = rng
		var facility: StringName = pair[0]
		var command: StringName = pair[1]
		var result: FlowResult = await EconomyCommands.run(ctx, facility, command, 0)
		var missing: bool = result.data.get("unimplemented", false)
		assert_true(missing)
		assert_eq(rng.bounds.size(), 0)


## ACC-M06-SERVICE-C27
func test_prayer_first_call_rolls_at_cap_but_repeat_does_not() -> void:
	var ctx: FlowContext = context()
	ctx.ui = UiPort.new(FacilityInteraction.new(), ctx.rng)
	ctx.state.person(ctx.state.player.hero_id).nation_id = 0
	ctx.state.person(ctx.state.player.hero_id).luck = 100
	var rng: TestSequenceRng = TestSequenceRng.new([1])
	ctx.rng.main = rng
	await EconomyCommands.run(ctx, &"church", &"pray", 0)
	await EconomyCommands.run(ctx, &"church", &"pray", 0)
	assert_eq(rng.bounds, [2])
	assert_eq(ctx.services.economy.hero().luck, 100)


## ACC-M06-SERVICE-C30、ACC-X-STAGED-CANCEL-C24
func test_fortune_paid_mates_cancel_keeps_fee() -> void:
	var ctx: FlowContext = context()
	ctx.state.party.person_ids[0] = ctx.state.player.hero_id
	var ui: FacilityInteraction = FacilityInteraction.new()
	ui.choices = [Choice.answer(1)]
	ctx.ui = UiPort.new(ui, ctx.rng)
	ctx.state.player.money = 51
	await EconomyCommands.run(ctx, &"fortune", &"mates", 0)
	assert_eq(ctx.state.player.money, 1)
	assert_eq(ui.menus.size(), 1)


## ACC-M06-SERVICE-C28
func test_donate_tenth_equal_threshold_commits_luck_then_money() -> void:
	var ctx: FlowContext = context()
	var ui: FacilityInteraction = FacilityInteraction.new()
	ui.choices = [Choice.answer(100)]
	ctx.ui = UiPort.new(ui, ctx.rng)
	ctx.services.economy.hero().nation_id = 0
	ctx.services.economy.hero().luck = 40
	ctx.state.player.money = 1000
	var rng: TestSequenceRng = TestSequenceRng.new([0])
	ctx.rng.main = rng
	await EconomyCommands.run(ctx, &"church", &"donate", 0)
	assert_eq(ctx.state.player.money, 900)
	assert_eq(ctx.services.economy.hero().luck, 41)
	assert_eq(rng.bounds, [5])


## ACC-M06-BANK-C11
func test_gold_over_cap_refuses_but_equal_pays_and_clears_aid() -> void:
	for money: int in [599999000, 599999001]:
		var ctx: FlowContext = context()
		ctx.ui = UiPort.new(FacilityInteraction.new(), ctx.rng)
		var nation: NationState = ctx.state.nations[0]
		nation.capital_port_id = 0
		nation.gold_aid_thousands = 1
		ctx.state.player.money = money
		await EconomyCommands.run(ctx, &"palace", &"gold", 0)
		assert_eq(ctx.state.player.money, 600000000 if money == 599999000 else money)
		assert_eq(nation.gold_aid_thousands, 0 if money == 599999000 else 1)


## ACC-M06-BANK-C14、ACC-X-STAGED-CANCEL-C24
func test_guild_info_cancel_after_payment_does_not_refund_or_recompute() -> void:
	var ctx: FlowContext = context()
	var ui: FacilityInteraction = FacilityInteraction.new()
	# A3 ④ 会-07：情报改为信息卡，第三个回答（卡上取消）没给，FacilityInteraction 按取消处理。
	ui.choices = [Choice.answer(0), Choice.answer(1)]
	ctx.ui = UiPort.new(ui, ctx.rng)
	ctx.state.player.money = 100
	ctx.state.nations[0].guild_profit = 65535
	var result: FlowResult = await EconomyCommands.run(ctx, &"guild", &"country_info", 0)
	assert_eq(result.kind, FlowResult.Kind.CANCELLED)
	assert_true(ui.menus[-1] is InfoCardSpec, "显示的是国家情报卡")
	assert_ne(ui.texts[-1].id, FacilityText.message(89).id, "取消后不再念舰队动向")
	assert_eq(ctx.state.player.money, 0)
	assert_eq(ctx.state.nations[0].guild_profit, 65535)


## ACC-M06-TRADE-C47
func test_shop_zero_sale_is_confirmable_and_first_duplicate_is_removed() -> void:
	var ctx: FlowContext = context()
	var ui: FacilityInteraction = FacilityInteraction.new()
	ui.choices = [Choice.answer(0), Choice.answer(1), Choice.cancel()]
	ctx.ui = UiPort.new(ui, ctx.rng)
	var item_id: int = ctx.state.items[0].id
	ctx.state.items[0].equipped = false
	ctx.state.items[0].rating_or_discovery = 1
	var records: Array = ctx.data.rows_for_test(&"items")
	records[0].price_hundreds = 1
	ctx.state.party.item_ids.fill(-1)
	ctx.state.party.item_ids[2] = item_id
	ctx.state.party.item_ids[5] = item_id
	var money: int = ctx.state.player.money
	await EconomyCommands.run(ctx, &"item_shop", &"sell", 0)
	assert_eq(ctx.state.player.money, money)
	assert_eq(ctx.state.party.item_ids[2], -1)
	assert_eq(ctx.state.party.item_ids[5], item_id)
	assert_eq(ui.questions.size(), 1)


## ACC-M06-TRADE-C46
func test_shop_buy_keeps_stock_and_uses_first_empty_slot() -> void:
	var ctx: FlowContext = context()
	var ui: FacilityInteraction = FacilityInteraction.new()
	var item_id: int = ctx.state.items[0].id
	ui.choices = [Choice.answer(item_id), Choice.answer(1), Choice.cancel()]
	ctx.ui = UiPort.new(ui, ctx.rng)
	ctx.state.party.item_ids.fill(-1)
	ctx.state.port(0).shop_item_ids = [item_id, -1, -1]
	ctx.state.calendar.tick = 30
	var records: Array = ctx.data.rows_for_test(&"items")
	records[0].price_hundreds = 3
	ctx.state.player.money = 301
	await EconomyCommands.run(ctx, &"item_shop", &"buy", 0)
	assert_eq(ctx.state.player.money, 1)
	assert_eq(ctx.state.party.item_ids[0], item_id)
	assert_eq(ctx.state.port(0).shop_item_ids, [item_id, -1, -1])


## ACC-M06-BANK-C11
func test_palace_gold_compares_signed_low_32_sum_and_wraps_payment() -> void:
	for money: int in [2147483640, 4294967000]:
		var ctx: FlowContext = context()
		var ui: FacilityInteraction = FacilityInteraction.new()
		ctx.ui = UiPort.new(ui, ctx.rng)
		ctx.state.nations[0].capital_port_id = 0
		ctx.state.nations[0].gold_aid_thousands = 1
		ctx.state.player.money = money
		await PalaceGoldFlow.run(ctx, 0)
		assert_eq(ctx.state.player.money, IntOps.u32(money + 1000))
		assert_eq(ctx.state.nations[0].gold_aid_thousands, 0)
		assert_eq(ui.texts[0].id, FacilityText.message(462).id)
		assert_not_null(GameState.from_dict(ctx.state.to_dict()))


## ACC-M06-BANK-C15
func test_guild_info_full_display_reads_cache_texts_without_rng_or_time() -> void:
	# services-contracts guild.countryinfo：扣100后读缓存；目标国88/无目标853，港口89。
	for target: int in [1, 7]:
		var ctx: FlowContext = context()
		var ui: FacilityInteraction = FacilityInteraction.new()
		ui.choices = [Choice.answer(0), Choice.answer(1), Choice.answer(0)]
		ctx.ui = UiPort.new(ui, ctx.rng)
		var rng: TestSequenceRng = TestSequenceRng.new([])
		ctx.rng.main = rng
		ctx.state.player.money = 150
		ctx.state.nations[0].guild_profit = 1952
		ctx.state.nations[0].target_nation = target
		ctx.state.nations[0].merchant_port_id = ctx.state.port_locations[0].id
		ctx.state.port_locations[0].custom_name = "缓存港"
		var clock: Dictionary = ctx.state.calendar.to_dict()
		var result: FlowResult = await EconomyCommands.run(ctx, &"guild", &"country_info", 0)
		assert_eq(result.kind, FlowResult.Kind.OK)
		assert_eq(ctx.state.player.money, 50)
		assert_eq(ctx.state.nations[0].guild_profit, 1952, "不现场重算利润")
		var ids: Array[StringName] = []
		for ref: TextRef in ui.texts:
			ids.append(ref.id)
		# A3 ④ 会-07：情报是信息卡（不进对话文本），舰队动向照旧在卡后念。
		var expected: Array[StringName] = [
			FacilityText.message(162).id,
			FacilityText.message(88 if target == 1 else 853).id,
			FacilityText.message(89).id
		]
		assert_eq(ids, expected)
		var card: InfoCardSpec = ui.menus[-1] as InfoCardSpec
		assert_not_null(card, "国家情报卡")
		var pairs: Array = card.sections[0]["rows"]
		var profit_row: Array = pairs[0]
		var profit: TextRef = profit_row[1]
		assert_eq(profit.args, [1952], "贸易收益取缓存")
		var port_name: Variant = ui.texts[2].args[0]
		assert_eq(str(port_name), "缓存港")
		assert_eq(ui.questions[0].id, FacilityText.message(86).id)
		assert_eq(rng.bounds, [])
		assert_eq(ctx.state.calendar.to_dict(), clock)
