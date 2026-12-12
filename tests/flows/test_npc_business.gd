# 需求：REQ-M08-NPC   验收：ACC-M08-NPC
extends GutTest


## ACC-M08-NPC-C09
func test_chinese_trade_oracle_signed_prices_low_quotient_and_unsigned_rate_room() -> void:
	var oracle: Dictionary = JSON.parse_string(
		PackFiles.read_text("res://tests/oracles/world/npc_business_vectors.json")
	)
	var ctx: FlowContext = context()
	var fleet: Fleet = npc(ctx)
	var world: WorldService = ctx.services.world
	var port: PortState = ctx.state.port(0)
	for row: Dictionary in oracle.trade:
		fleet.objective_argument = 0
		fleet.money_hundreds = row.cash
		fleet.goods_id = -1
		fleet.goods_amount = 0
		port.market_rates[0] = row.rate
		var regions: Array = ctx.data.rows_for_test(&"trade_regions")
		regions[0].sell_prices[10].price = row.base
		var roll: int = row.roll
		var rng: TestSequenceRng = TestSequenceRng.new([0, roll])
		NpcBusiness.trade(world, fleet, rng)
		var expected: Array[int] = []
		var raw_expected: Array = row.after
		expected.assign(raw_expected)
		assert_eq(
			[fleet.money_hundreds, fleet.goods_id, fleet.goods_amount, port.market_rates[0]],
			expected
		)
		assert_eq(rng.bounds, [16, 3] if row.buys else [16])
		assert_not_null(GameState.from_dict(ctx.state.to_dict()))


func context() -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	return FlowContext.new(
		state,
		data,
		ScriptedInteraction.new([], fail_test),
		events,
		Services.for_state(state, data, events)
	)


func npc(ctx: FlowContext) -> Fleet:
	var fleet: Fleet = Fleet.from_dict(ctx.state.player_fleet().to_dict())
	fleet.uid = ctx.state.alloc_uid()
	fleet.slot = 11
	fleet.admiral_id = 6
	fleet.objective_argument = 0
	fleet.home_port_id = 1
	fleet.ships.clear()
	ctx.state.fleets.append(fleet)
	return fleet


## ACC-M08-NPC-C08、ACC-X-WIDTH-C07
func test_investment_only_one_account_equal_prefers_industry_and_deducts_even_both_full() -> void:
	for equal: bool in [false, true]:
		var ctx: FlowContext = context()
		var fleet: Fleet = npc(ctx)
		var port: PortState = ctx.state.port(0)
		port.commerce = 100
		port.industry = 100 if equal else 101
		port.support = [60, 20, 20, 0, 0, 0]
		fleet.money_hundreds = 11
		NpcBusiness.invest(ctx.services.world as WorldService, fleet)
		assert_eq(port.commerce_investment, 0 if equal else 500)
		assert_eq(port.industry_investment, 500 if equal else 0)
		assert_eq(fleet.money_hundreds, 6)
		assert_eq(port.support, [58, 23, 19, 0, 0, 0])
		assert_eq([fleet.objective, fleet.objective_argument], [0, 1])
		port.commerce_investment = 50000
		port.industry_investment = 50000
		fleet.objective_argument = 0
		NpcBusiness.invest(ctx.services.world as WorldService, fleet)
		assert_eq([port.commerce_investment, port.industry_investment], [50000, 50000])
		assert_eq(fleet.money_hundreds, 3)
		assert_not_null(GameState.from_dict(ctx.state.to_dict()))


## ACC-M08-NPC-C09
func test_trade_uses_sell_price_quantity_low_word_and_post_purchase_rate() -> void:
	var ctx: FlowContext = context()
	var fleet: Fleet = npc(ctx)
	fleet.money_hundreds = 11
	var rng: TestSequenceRng = TestSequenceRng.new([0, 2])
	NpcBusiness.trade(ctx.services.world as WorldService, fleet, rng)
	assert_eq([fleet.goods_id, fleet.goods_amount, fleet.money_hundreds], [10, 11, 0])
	assert_eq(ctx.state.port(0).market_rates[0], 55)
	assert_eq(rng.bounds, [16, 3])
	assert_not_null(GameState.from_dict(ctx.state.to_dict()))


## ACC-M08-NPC-C07
func test_turnaround_zero_quantity_still_adjusts_ten_rates_then_item_gate_chain() -> void:
	var ctx: FlowContext = context()
	var fleet: Fleet = npc(ctx)
	fleet.goods_id = 10
	fleet.goods_amount = 0
	fleet.item_ids = [50, -1, -1, -1]
	BattleWorldCommit.nation(ctx.state, 1).guild_profit = 100
	var sequence: Array[int] = []
	sequence.resize(10)
	sequence.fill(1)
	sequence.append_array([0, 0, 19, 1, 2])
	var rng: TestSequenceRng = TestSequenceRng.new(sequence)
	assert_true(NpcBusiness.turnaround(ctx.services.world as WorldService, fleet, rng))
	assert_eq(ctx.state.port(0).market_rates, [47, 49, 49, 49, 49, 49, 49, 49, 49, 49])
	assert_eq(fleet.item_ids, [50, 69, -1, -1])
	assert_eq([fleet.goods_id, fleet.goods_amount, fleet.money_hundreds], [-1, 0, 13])
	assert_eq(rng.bounds.slice(10), [2, 4, 20, 6, 3])


## ACC-M08-NPC-C10
func test_port_context_updates_on_mode_nine_and_wait_but_unknown_writer_does_not_roll() -> void:
	var ctx: FlowContext = context()
	var fleet: Fleet = npc(ctx)
	var world: WorldService = ctx.services.world
	var rng: TestSequenceRng = TestSequenceRng.new([])
	fleet.objective = 9
	fleet.port_wait_days = 7
	NpcPortFlow.process(world, fleet, rng)
	assert_eq(world.last_dispatch_nation, 1)
	assert_eq(fleet.port_wait_days, 7)
	fleet.objective = 0
	fleet.slot = 21
	NpcPortFlow.process(world, fleet, rng)
	assert_eq(world.last_dispatch_nation, 2)
	assert_eq(fleet.port_wait_days, 6)
	world.bind_domain_writers(null, null)
	fleet.port_wait_days = 0
	NpcPortFlow.process(world, fleet, rng)
	assert_eq(rng.bounds.size(), 0)


func test_zero_price_returns_home_and_second_process_does_not_repeat_goods_draw() -> void:
	var ctx: FlowContext = context()
	var fleet: Fleet = npc(ctx)
	fleet.objective = 2
	fleet.port_wait_days = 0
	fleet.money_hundreds = 100
	fleet.goods_id = 11
	fleet.goods_amount = 15
	var regions: Array = ctx.data.rows_for_test(&"trade_regions")
	regions[0].sell_prices[10].price = 0
	var rng: TestSequenceRng = TestSequenceRng.new([0, 1])
	var world: WorldService = ctx.services.world
	Diagnostics.clear()
	NpcPortFlow.process(world, fleet, rng)
	assert_eq([fleet.objective, fleet.objective_argument], [0, 1])
	assert_eq([fleet.money_hundreds, fleet.goods_id, fleet.goods_amount], [100, 11, 15])
	assert_eq(rng.bounds, [16])
	assert_true(
		Diagnostics.history().any(
			func(row: Dictionary) -> bool: return row.code == &"world.npc_trade_zero_price"
		)
	)
	NpcPortFlow.process(world, fleet, rng)
	assert_eq(rng.bounds.count(16), 1)


## ACC-M08-NPC-C08
func test_pirate_investment_uses_market_rate_alias_and_deducts_all_six_supports() -> void:
	var ctx: FlowContext = context()
	var fleet: Fleet = npc(ctx)
	fleet.slot = 61
	fleet.money_hundreds = 11
	var port: PortState = ctx.state.port(0)
	port.market_rates[0] = 50
	port.support = [60, 20, 20, 0, 0, 0]
	NpcBusiness.invest(ctx.services.world as WorldService, fleet)
	assert_eq(fleet.money_hundreds, 6)
	assert_eq(port.market_rates[0], 53)
	assert_eq(port.support, [59, 19, 19, 0, 0, 0])
	assert_eq([fleet.objective, fleet.objective_argument], [0, 1])
	assert_not_null(GameState.from_dict(ctx.state.to_dict()))


## ACC-M08-NPC-C08
func test_pirate_gain_precedes_debit_cap_and_preserves_word_byte_width() -> void:
	# 中文390DC低WORD乘法、390FC BYTE加、390FF才min(gain,sum)。独立手算向量。
	for vector: Array in [[20, 40, 10, 46], [21846, 50, 10923, 50], [1000, 250, 500, 38]]:
		var ctx: FlowContext = context()
		var fleet: Fleet = npc(ctx)
		fleet.slot = 61
		fleet.money_hundreds = vector[0]
		var port: PortState = ctx.state.port(0)
		port.market_rates[0] = vector[1]
		port.support = [1, 2, 0, 0, 0, 0]
		NpcBusiness.invest(ctx.services.world as WorldService, fleet)
		var expected_cash: int = vector[2]
		var expected_rate: int = vector[3]
		assert_eq(fleet.money_hundreds, expected_cash)
		assert_eq(port.market_rates[0], expected_rate)
		var expected: Array = [1, 2, 0, 0, 0, 0] if vector[0] == 21846 else [0, 0, 0, 0, 0, 0]
		assert_eq(port.support, expected)
		assert_not_null(GameState.from_dict(ctx.state.to_dict()))
