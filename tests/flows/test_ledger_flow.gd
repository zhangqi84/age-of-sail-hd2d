# 验收：无（情报、行情与登陆分货纸面菜单的分步显示回归）
extends GutTest


class Desk:
	extends ScriptedInteraction

	func trade_desk() -> bool:
		return true


func _context(input: ScriptedInteraction) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	return FlowContext.new(state, data, input, events, Services.for_state(state, data, events))


## 扩展包 46 项。首屏确认后才有报价；前五页各等一次，末页直接回列表。
func test_rate_pages_keep_category_and_do_not_advance_rng() -> void:
	var answers: Array[Dictionary] = [{"expect": "market.rate", "choose": 0}]
	for i: int in 5:
		answers.append({"expect": "info.card", "wait_units": 4})
	answers.append({"expect": "market.rate", "cancelled": true})
	var input: Desk = Desk.new(answers, fail_test)
	var ctx: FlowContext = _context(input)
	ctx.state.port(0).specialty_goods_id = -1
	ctx.state.rng.main.set_trace(true)
	var before: Dictionary = ctx.state.to_dict()
	await MarketRateFlow.run(ctx, 0)
	assert_eq(input.remaining(), 0)
	assert_eq(input.menus.size(), 7)
	var first: LedgerSpec = input.menus.front()
	assert_true(first.quotes.is_empty())
	assert_null(first.statement)
	var expected: Array[Dictionary] = ctx.services.economy.market_rate_rows(0, 0)
	var position: int = 0
	for index: int in range(1, input.menus.size()):
		var menu: MenuSpec = input.menus[index]
		var page: LedgerSpec = menu if menu is LedgerSpec else menu.context["ledger"]
		assert_eq(page.initial_focus, 0)
		assert_eq(page.statement.id, MarketRateFlow.MESSAGE_151)
		assert_eq(page.quotes.size(), 8 if index < 6 else 6)
		for line: LedgerSpec.Line in page.quotes:
			var quote: Dictionary = expected[position]
			assert_eq(
				[line.goods_id, line.first, line.second],
				[quote.goods_id, quote.asking, quote.paying]
			)
			position += 1
	assert_eq(position, expected.size())
	assert_true(input.appended.is_empty())
	assert_eq(ctx.state.to_dict(), before)
	assert_true(ctx.state.rng.main.trace().is_empty())


func test_landing_food_stays_in_portions_across_cancel_and_assignment() -> void:
	var input: Desk = Desk.new(
		[
			{"expect": "world.cargo.ship", "choose": 2000},
			{"expect": "world.cargo.item", "choose": 1},
			{"expect": "input_number:ui:world.number", "cancelled": true},
			{"expect": "world.cargo.item", "choose": 1},
			{"expect": "input_number:ui:world.number", "choose": 5},
			{"expect": "world.cargo.item", "cancelled": true},
			{"expect": "world.cargo.ship", "cancelled": true},
			{"expect": "confirm:ui:world.confirm", "choose": 1}
		],
		fail_test
	)
	var ctx: FlowContext = _context(input)
	var inventory: ShipInventory = ctx.state.inventories[0]
	inventory.food = 47
	var pool: ShipCargoPool = ShipCargoPool.new()
	pool.items.append(ShipCargoAmount.new(&"food", -1, 50))
	var dialog: WorldDialog = WorldDialog.new(ctx, ctx.services.world as WorldService)
	await WorldCargoFlow.run(dialog, pool)
	assert_eq(input.remaining(), 0)
	assert_eq(input.number_limits, [Vector2i(0, 54), Vector2i(0, 54)])
	assert_eq(inventory.food, 57)
	assert_eq(pool.total(), 49)
	assert_eq(input.confirm_questions[0].args, [0xd3])
	for i: int in input.menus.size():
		var menu: LedgerSpec = input.menus[i] as LedgerSpec
		var row: LedgerSpec.Line = menu.manifests[2000][1]
		assert_eq(row.icon_kind, &"food")
		assert_eq([row.first, row.second], [4, 50] if i < 3 else [5, 49])
		if i == 3:
			assert_eq(menu.initial_focus, 1)
		if i == 4:
			assert_eq(menu.initial_focus, 2000)


func test_discovery_card_uses_only_visible_list_and_restores_focus() -> void:
	var input: Desk = Desk.new(
		[
			{"expect": "fleet.information", "choose": 6},
			{"expect": "fleet.information.discoveries", "choose": 2},
			{"expect": "fleet.information.discovery", "choose": 0},
			{"expect": "fleet.information.discoveries", "cancelled": true},
			{"expect": "fleet.information", "cancelled": true}
		],
		fail_test
	)
	var ctx: FlowContext = _context(input)
	for site: DiscoveryState in ctx.state.discoveries:
		site.excluded = false
		site.rumor = true
		site.discovered = site.id in [1, 2]
		site.content = 47
	await InfoMenuFlow.run(ctx)
	assert_eq(input.remaining(), 0)
	var list: LedgerSpec = input.menus[1] as LedgerSpec
	assert_eq(list.options.size(), 2)
	assert_eq([list.options[0].value, list.options[1].value], [1, 2])
	assert_true(list.context.is_empty())
	var card: InfoPanelSpec = input.menus[2] as InfoPanelSpec
	var background: LedgerSpec = card.context["ledger"]
	assert_same(background, list)
	assert_eq(card.discovery_id, 2)
	assert_eq(card.discovery_content, -1)
	assert_eq(input.menus[3].initial_focus, 2)
