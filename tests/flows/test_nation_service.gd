# 需求：REQ-M08-NATION   验收：ACC-M08-NATION
extends GutTest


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


## ACC-M08-NATION-C46
func test_ownership_and_info_share_live_state_but_query_copies_arrays() -> void:
	var ctx: FlowContext = context()
	var world: WorldService = ctx.services.world
	var location: PortLocation = ctx.state.port_locations[0]
	var nation: NationState = ctx.state.nations[0]
	nation.guild_profit = 123
	nation.target_nation = 6
	nation.merchant_port_id = location.id
	var seed: int = ctx.rng.main.seed_state
	world.set_port_owner(location.id, nation.id, &"test")
	assert_eq(world.get_port_owner(location.id), nation.id)
	var info: RefCounted = world.get_national_info(nation.id)
	assert_not_null(info)
	if info == null:
		return
	var profit: int = info.get("profit")
	assert_eq(profit, 123)
	var target: int = info.get("target_nation")
	assert_eq(target, 6)
	var relations: Array = info.get("relations")
	relations[0] = 199
	assert_ne(nation.relations[0], 199)
	assert_eq(ctx.rng.main.seed_state, seed)
	world.set_port_owner(location.id, 255, &"test")
	assert_eq(location.nation_id, nation.id)


func seven_nations(ctx: FlowContext) -> void:
	ctx.state.nations.clear()
	for identifier: int in range(7):
		var nation: NationState = NationState.from_dict(SyntheticData.record("NationState"))
		nation.id = identifier
		nation.guild_profit = 100
		nation.relations.fill(0)
		nation.allied.fill(false)
		nation.blockaded.fill(false)
		nation.relation_condition_64.fill(false)
		nation.relation_condition_128.fill(false)
		nation.capital_port_id = identifier
		ctx.state.nations.append(nation)


## ACC-M08-NATION-C16
func test_diplomacy_writes_reverse_in_place_and_clears_full_diagonal() -> void:
	var ctx: FlowContext = context()
	seven_nations(ctx)
	var world: WorldService = ctx.services.world
	assert_true(world.has_method("relations_monthly"))
	if not world.has_method("relations_monthly"):
		return
	ctx.state.nations[0].guild_profit = 150
	ctx.state.nations[0].allied[0] = true
	ctx.state.nations[0].blockaded[0] = true
	ctx.state.nations[0].relation_condition_64[0] = true
	ctx.state.nations[0].relation_condition_128[0] = true
	ctx.rng.main.seed_state = 42
	ctx.rng.main.set_trace(true)
	var reference: GameRng = GameRng.create_main(42)
	var expected: int = reference.roll(5, &"test") + 3
	var result: FlowResult = await world.call("relations_monthly", ctx)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(ctx.state.nations[0].relations[1], expected)
	assert_eq(ctx.state.nations[1].relations[0], expected)
	assert_false(ctx.state.nations[0].allied[0])
	assert_false(ctx.state.nations[0].blockaded[0])
	assert_false(ctx.state.nations[0].relation_condition_64[0])
	assert_false(ctx.state.nations[0].relation_condition_128[0])
	assert_eq(ctx.rng.main.trace().size(), 5)
	assert_not_null(GameState.from_dict(ctx.state.to_dict()))


## ACC-M08-NATION-C11
func test_strategy_uses_fallback_destination_without_rewriting_strategy() -> void:
	var ctx: FlowContext = context()
	seven_nations(ctx)
	assert_true(ResourceLoader.exists("res://core/rules/world/nation_plan.gd"))
	if not ResourceLoader.exists("res://core/rules/world/nation_plan.gd"):
		return
	var rules: GDScript = load("res://core/rules/world/nation_plan.gd")
	var nation: NationState = ctx.state.nations[1]
	nation.strategy_mode = 0
	for location: PortLocation in ctx.state.port_locations:
		location.nation_id = 0
	var rng: GameRng = GameRng.create_main(42)
	rng.set_trace(true)
	var selected: int = rules.call("destination", ctx.state, ctx.data, nation, rng)
	assert_between(selected, 75, 92)
	assert_eq(nation.strategy_mode, 0)
	assert_gt(rng.trace().size(), 0)
	nation.strategy_mode = 8
	var seed: int = rng.seed_state
	selected = rules.call("destination", ctx.state, ctx.data, nation, rng)
	assert_eq(selected, -1)
	assert_eq(rng.seed_state, seed)


## ACC-M07-SHIPS-C10、ACC-M08-NATION-C21、ACC-M08-NATION-C22、ACC-M08-NATION-C23
func test_daily_ownership_last_support_wins_and_prices_only_on_recovery() -> void:
	var ctx: FlowContext = context()
	seven_nations(ctx)
	var world: WorldService = ctx.services.world
	assert_true(world.has_method("ports_daily"))
	if not world.has_method("ports_daily"):
		return
	for port: PortState in ctx.state.ports:
		port.support.fill(0)
		port.order_days = 255
	var port: PortState = ctx.state.port(50)
	port.support[0] = 80
	port.support[5] = 90
	port.commerce = 149
	port.market_rates.fill(50)
	port.order_days = 2
	ctx.rng.main.set_trace(true)
	var result: FlowResult = await world.call("ports_daily", ctx)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(world.get_port_owner(50), 5)
	assert_true(ctx.state.port_locations[50].selected)
	assert_eq(port.order_days, 1)
	assert_eq(ctx.rng.main.trace().size(), 0)
	port.commerce = 150
	result = await world.call("ports_daily", ctx)
	assert_false(ctx.state.port_locations[50].selected)
	assert_eq(ctx.rng.main.trace().size(), 10)
	for rate: int in port.market_rates:
		assert_between(rate, 60, 64)
	assert_eq(port.order_days, 0)
	assert_eq(ctx.state.port(0).order_days, 255)


## ACC-M08-NATION-C24、ACC-M06-BANK-C10、ACC-M06-TRADE-C42
func test_monthly_ports_discard_remainder_bank_floor_and_old_season_permits() -> void:
	var ctx: FlowContext = context()
	var world: WorldService = ctx.services.world
	assert_true(world.has_method("ports_monthly"))
	assert_true(world.has_method("bank_monthly"))
	assert_true(world.has_method("season_items_monthly"))
	if not world.has_method("ports_monthly"):
		return
	var port: PortState = ctx.state.port(0)
	port.commerce = 999
	port.industry = 40
	port.commerce_investment = 601
	port.industry_investment = 299
	port.market_rates.fill(255)
	ctx.rng.main.set_trace(true)
	var result: FlowResult = await world.call("ports_monthly", ctx)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq([port.commerce, port.industry], [1000, 40])
	assert_eq([port.commerce_investment, port.industry_investment], [0, 0])
	assert_eq(ctx.rng.main.trace().size(), 1000)
	for rate: int in port.market_rates:
		assert_between(rate, 250, 254)
	ctx.state.player.bank_hundreds = -1
	ctx.state.player.bank_remainder = 99
	result = await world.call("bank_monthly", ctx)
	assert_eq([ctx.state.player.bank_hundreds, ctx.state.player.bank_remainder], [-1, 99])
	ctx.state.player.bank_hundreds = -2
	ctx.state.player.bank_remainder = 0
	result = await world.call("bank_monthly", ctx)
	assert_eq([ctx.state.player.bank_hundreds, ctx.state.player.bank_remainder], [-3, 80])
	ctx.state.party.item_ids.fill(-1)
	ctx.state.party.item_ids[0] = 35
	ctx.state.party.item_ids[1] = 41
	ctx.state.calendar.month = 1
	result = await world.call("season_items_monthly", ctx)
	assert_eq(ctx.state.party.item_ids[0], 35)
	ctx.state.calendar.month = 2
	result = await world.call("season_items_monthly", ctx)
	assert_eq(ctx.state.party.item_ids[0], -1)
	assert_eq(ctx.state.party.item_ids[1], 41)
	assert_eq(ctx.rng.main.trace().size(), 1000)
	assert_not_null(GameState.from_dict(ctx.state.to_dict()))


## ACC-M08-NATION-C19
func test_transfer_highest_noncapital_keeps_other_shares_and_own_event_index() -> void:
	var ctx: FlowContext = context()
	seven_nations(ctx)
	var world: WorldService = ctx.services.world
	var left: NationState = ctx.state.nations[0]
	var right: NationState = ctx.state.nations[1]
	right.capital_port_id = 99
	left.event_port_ids.fill(255)
	for location: PortLocation in ctx.state.port_locations:
		location.nation_id = 1
	ctx.state.port(98).support.fill(77)
	ctx.rng.main.set_trace(true)
	assert_true(NationDiplomacy.transfer(ctx, world, left, right))
	assert_eq(world.get_port_owner(98), 0)
	assert_eq(world.get_port_owner(99), 1)
	assert_eq(left.event_port_ids[0], 98)
	assert_eq(left.event_port_ids[1], 255)
	assert_between(ctx.state.port(98).support[0], 80, 89)
	assert_eq(ctx.state.port(98).support[1], 77)
	assert_eq(ctx.rng.main.trace().size(), 1)
	for location: PortLocation in ctx.state.port_locations:
		location.nation_id = 0
	assert_false(NationDiplomacy.transfer(ctx, world, left, right))
	assert_eq(ctx.rng.main.trace().size(), 1)
	assert_not_null(GameState.from_dict(ctx.state.to_dict()))


## ACC-M08-NATION-C25、ACC-M06-BANK-C16
func test_profit_weight_and_signed_pirate_mean_store_as_unsigned_words() -> void:
	var ctx: FlowContext = context()
	seven_nations(ctx)
	for port: PortState in ctx.state.ports:
		port.commerce = 0
		port.industry = 0
		port.geography_id = 0
	ctx.state.port(0).commerce = 65535
	ctx.state.port_locations[0].selected = true
	var world: WorldService = ctx.services.world
	var result: FlowResult = world.nation_profit_monthly(ctx)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(ctx.state.nations[0].guild_profit, 16383)
	assert_eq(ctx.state.nations[6].guild_profit, 2730)
	assert_not_null(GameState.from_dict(ctx.state.to_dict()))


## ACC-M08-NATION-C23、ACC-M08-NATION-C48、ACC-M06-BANK-C09
func test_bank_write_boundaries_and_chinese_investigation_counter() -> void:
	var ctx: FlowContext = context()
	assert_false(ctx.services.economy.apply_world_bank(32768, 0))
	assert_false(ctx.services.economy.apply_world_bank(0, -1))
	assert_true(ctx.services.economy.apply_world_bank(-32768, 255))
	assert_eq([ctx.state.player.bank_hundreds, ctx.state.player.bank_remainder], [-32768, 255])
	var before_port: int = ctx.state.pub_npcs[0].port_id
	for days: int in [0, 1, 2, 255]:
		ctx.state.pub_npcs[0].investigation_days = days
		ctx.services.economy.advance_world_investigations()
		assert_eq(ctx.state.pub_npcs[0].investigation_days, days if days in [0, 255] else days - 1)
		assert_eq(ctx.state.pub_npcs[0].port_id, before_port)


## ACC-M08-NATION-C19
## ACC-M08-NATION-C48
func test_rejected_support_transfer_keeps_owner_event_port_and_no_event() -> void:
	var ctx: FlowContext = context()
	seven_nations(ctx)
	for location: PortLocation in ctx.state.port_locations:
		location.nation_id = 0
	var location: PortLocation = NationDomain.location(ctx.state, 50)
	location.nation_id = 1
	ctx.state.port(50).support[5] = 256
	var left: NationState = ctx.state.nations[0]
	var before: Array[int] = left.event_port_ids.duplicate()
	var world: WorldService = ctx.services.world
	ctx.events.clear_history()
	assert_false(
		NationDiplomacy.transfer(ctx, world, left, ctx.state.nations[1], TestSequenceRng.new([0]))
	)
	assert_eq(location.nation_id, 1)
	assert_eq(left.event_port_ids, before)
	assert_eq(ctx.events.history().size(), 0)


func test_daily_accepts_independent_port_order() -> void:
	var a: FlowContext = context()
	var b: FlowContext = context()
	for ctx: FlowContext in [a, b]:
		for row: PortState in ctx.state.ports:
			row.order_days = posmod(row.id, 5) + 1
	b.state.ports.reverse()
	b.state.port_locations.push_front(b.state.port_locations.pop_back())
	for ctx: FlowContext in [a, b]:
		assert_eq(
			NationCalendarFlow.daily(ctx, ctx.services.world as WorldService).kind,
			FlowResult.Kind.OK
		)
	b.state.ports.reverse()
	b.state.port_locations.push_back(b.state.port_locations.pop_front())
	assert_eq(a.state.to_dict(), b.state.to_dict())
	assert_eq(a.rng.main.seed_state, b.rng.main.seed_state)
