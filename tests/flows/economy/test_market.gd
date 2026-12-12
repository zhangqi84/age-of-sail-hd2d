# 需求：REQ-M06-TRADE   验收：ACC-M06-TRADE、ACC-X-STAGED-CANCEL、ACC-X-WIDTH
extends GutTest


class RecordingInput:
	extends ScriptedInteraction
	var refs: Array[TextRef] = []

	func show_text(ref: TextRef) -> Choice:
		refs.append(ref)
		return await super.show_text(ref)

	func confirm(ref: TextRef) -> Choice:
		refs.append(ref)
		return await super.confirm(ref)


var _script: RecordingInput


func _context(answers: Array[Dictionary]) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	state.ports[0].specialty_goods_id = -1
	state.rng.main.set_trace(true)
	# 原码每轮货物菜单前提示3；选定合格船后提示9。
	var transcript: Array[Dictionary] = []
	for answer: Dictionary in answers:
		if answer["expect"] == "market.buy.goods":
			transcript.append({"expect": "show_text:ui:market.specialty"})
		if answer["expect"] == "input_number:ui:market.quantity":
			transcript.append({"expect": "show_text:ui:market.quantity_prelude"})
		transcript.append(answer)
	_script = RecordingInput.new(transcript, fail_test)
	var events: EventBus = EventBus.new()
	var services: Services = Services.new()
	services.economy = EconomyService.new(state, data, events)
	return FlowContext.new(state, data, _script, events, services)


func _buy_prefix(confirm_value: int = 1) -> Array[Dictionary]:
	return [
		{"expect": "show_text:ui:market.greeting"},
		{"expect": "market.buy.goods", "choose": 0, "wait_units": 2},
		{"expect": "show_text:ui:market.assessment"},
		{"expect": "confirm:ui:market.price", "choose": confirm_value, "wait_units": 1}
	]


func _outer_cancel() -> Dictionary:
	return {"expect": "market.buy.goods", "cancelled": true}


## ACC-M06-TRADE-C23、ACC-X-STAGED-CANCEL-C17
func test_buy_sell_normal_and_committed_purchase_survives_cancel() -> void:
	var answers: Array[Dictionary] = _buy_prefix()
	answers.append_array(
		[
			{"expect": "market.buy.ship", "choose": 2000},
			{"expect": "input_number:ui:market.quantity", "choose": 10},
			_outer_cancel(),
			{"expect": "market.sell.ship", "choose": 2000},
			{"expect": "market.sell.goods", "choose": 0},
			{"expect": "input_number:ui:market.sell_quantity", "choose": 10},
			{"expect": "show_text:ui:market.no_goods"}
		]
	)
	var ctx: FlowContext = _context(answers)
	var result: FlowResult = await ctx.services.economy.run_facility_command(
		ctx, &"market", &"buy", 0
	)
	assert_eq(result.kind, FlowResult.Kind.CANCELLED)
	assert_eq(ctx.state.player.money, 8800)
	assert_eq(ctx.state.inventories[0].cargo_amounts[0], 10)
	assert_eq(ctx.state.ports[0].market_rates[0], 52)
	result = await ctx.services.economy.run_facility_command(ctx, &"market", &"sell", 0)
	# 102旧价*10=1020；选类减1，重新价101导致全体再减1。
	assert_eq(ctx.state.player.money, 9820)
	# RC-058：卖出货物行带当时的卖出单价（价格列），与结算用的 102 一致。
	var scripted: ScriptedInteraction = ctx.ui._interaction as ScriptedInteraction
	var shown: Array[int] = []
	for menu: MenuSpec in scripted.menus:
		if menu.id == &"market.sell.goods":
			var price: int = menu.options[0].label.args[3]
			shown.append(price)
	assert_eq(shown, [102] as Array[int])
	assert_eq(ctx.state.ports[0].market_rates[0], 50)
	assert_eq(ctx.state.inventories[0].cargo_goods_ids[0], -1)
	assert_eq(ctx.state.inventories[0].cargo_amounts[0], 0)
	# 商品选择 2 单位 + 是/否框 1 单位（input-wait-rng.md）。
	assert_eq(ctx.state.rng.main.trace().size(), 3)
	assert_eq(_script.remaining(), 0)


## ACC-M06-TRADE-C24、ACC-X-STAGED-CANCEL-C17
func test_all_buy_cancel_points_preserve_money_cargo_rates() -> void:
	for stage: String in ["outer", "offer", "ship", "quantity", "zero_offer", "zero_quantity"]:
		var answers: Array[Dictionary] = []
		if stage != "outer":
			answers = _buy_prefix(0 if stage in ["offer", "zero_offer"] else 1)
			if stage in ["offer", "zero_offer"]:
				answers.append(
					{
						"expect": "input_number:ui:market.offer_price",
						"cancelled": stage == "offer",
						"choose": 0
					}
				)
			else:
				answers.append(
					{"expect": "market.buy.ship", "choose": 2000, "cancelled": stage == "ship"}
				)
				if stage != "ship":
					answers.append(
						{
							"expect": "input_number:ui:market.quantity",
							"choose": 0,
							"cancelled": stage == "quantity"
						}
					)
		if stage == "outer":
			answers.append({"expect": "show_text:ui:market.greeting"})
		answers.append(_outer_cancel())
		var ctx: FlowContext = _context(answers)
		var before: Dictionary = ctx.state.to_dict()
		await BuyFlow.run(ctx, 0)
		assert_eq(ctx.state.player.money, 10000, stage)
		assert_eq(ctx.state.inventories[0].cargo_amounts, [0, 0, 0, 0, 0], stage)
		assert_eq(ctx.state.ports[0].market_rates, [50, 50, 50, 50, 50, 50, 50, 50, 50, 50], stage)
		var old_calendar: Dictionary = before["calendar"]
		assert_eq(ctx.state.calendar.to_dict(), old_calendar, stage)
		assert_eq(_script.remaining(), 0, stage)


## ACC-M06-TRADE-C25
func test_no_money_and_full_hold_reject_before_selection() -> void:
	for reason: String in ["no_money", "no_room", "no_empty_slot"]:
		var ctx: FlowContext = _context([{"expect": "show_text:ui:market." + reason}])
		if reason == "no_money":
			ctx.state.player.money = 0
		elif reason == "no_room":
			ctx.state.inventories[0].materials = 100
		else:
			ctx.state.inventories[0].cargo_goods_ids = [0, 1, 2, 3, 4]
			ctx.state.inventories[0].cargo_amounts = [1, 1, 1, 1, 1]
		var balance: int = ctx.state.player.money
		await BuyFlow.run(ctx, 0)
		assert_eq(ctx.state.player.money, balance)
		assert_eq(ctx.state.rng.main.trace().size(), 0)
		assert_eq(_script.remaining(), 0)


## ACC-M06-TRADE-C26、ACC-X-WIDTH-C08
func test_half_price_precheck_and_zero_quantity_bound() -> void:
	var ctx: FlowContext = _context(
		[
			{"expect": "show_text:ui:market.greeting"},
			{"expect": "market.buy.goods", "choose": 0},
			{"expect": "show_text:ui:market.insufficient_price"},
			_outer_cancel()
		]
	)
	ctx.state.player.money = 59
	await BuyFlow.run(ctx, 0)
	assert_eq(ctx.state.player.money, 59)
	assert_eq(_script.remaining(), 0)
	var answers: Array[Dictionary] = _buy_prefix()
	answers.append_array(
		[
			{"expect": "market.buy.ship", "choose": 2000},
			{"expect": "input_number:ui:market.quantity", "choose": 0},
			_outer_cancel()
		]
	)
	ctx = _context(answers)
	ctx.state.player.money = 60
	await BuyFlow.run(ctx, 0)
	assert_eq(ctx.state.player.money, 60)
	assert_eq(_script.remaining(), 0)


## ACC-M06-TRADE-C27
func test_ineligible_ship_silently_repeats_ship_selector() -> void:
	for reason: String in ["no_room", "no_empty_slot"]:
		var answers: Array[Dictionary] = _buy_prefix()
		answers.append_array(
			[
				{"expect": "market.buy.ship", "choose": 2000, "wait_units": 2},
				{"expect": "market.buy.ship", "cancelled": true, "wait_units": 3},
				_outer_cancel()
			]
		)
		var ctx: FlowContext = _context(answers)
		# 第二条船允许外层预检通过，第一条船单独不满足=3。
		var ship: Ship = Ship.from_dict(ctx.state.ships[0].to_dict())
		ship.uid = 2001
		ship.slot = 1
		ctx.state.ships.append(ship)
		var inventory: ShipInventory = ShipInventory.from_dict(ctx.state.inventories[0].to_dict())
		inventory.uid = 3001
		inventory.slot = 1
		inventory.ship_uid = 2001
		ctx.state.inventories.append(inventory)
		var member: FleetShip = FleetShip.from_dict(SyntheticData.record("FleetShip"))
		member.uid = 4010
		member.slot = 1
		member.ship_uid = 2001
		member.activity = 1
		ctx.state.player_fleet().ships.append(member)
		if reason == "no_room":
			ctx.state.inventories[0].materials = 100
		else:
			ctx.state.inventories[0].cargo_goods_ids = [0, 1, 2, 3, 4]
			ctx.state.inventories[0].cargo_amounts = [1, 1, 1, 1, 1]
		await BuyFlow.run(ctx, 0)
		assert_eq(ctx.state.player.money, 10000)
		# 前缀 2+1（含是/否框）+ 选船 2+3。
		assert_eq(ctx.state.rng.main.trace().size(), 8)
		assert_eq(_script.remaining(), 0)


## ACC-M06-TRADE-C28
func test_sell_cancel_and_zero_quantity() -> void:
	var ctx: FlowContext = _context(
		[
			{"expect": "market.sell.ship", "choose": 2000, "wait_units": 1},
			{"expect": "market.sell.goods", "choose": 0, "wait_units": 2},
			{"expect": "input_number:ui:market.sell_quantity", "cancelled": true, "wait_units": 9},
			{"expect": "market.sell.goods", "choose": 0, "wait_units": 3},
			{"expect": "input_number:ui:market.sell_quantity", "choose": 0},
			{"expect": "market.sell.goods", "cancelled": true, "wait_units": 4},
			{"expect": "market.sell.ship", "cancelled": true, "wait_units": 5}
		]
	)
	ctx.state.inventories[0].cargo_goods_ids[0] = 0
	ctx.state.inventories[0].cargo_amounts[0] = 10
	var result: FlowResult = await SellFlow.run(ctx, 0)
	assert_eq(result.kind, FlowResult.Kind.CANCELLED)
	assert_eq(ctx.state.player.money, 10000)
	assert_eq(ctx.state.inventories[0].cargo_amounts[0], 10)
	assert_eq(ctx.state.ports[0].market_rates[0], 50)
	assert_eq(ctx.state.rng.main.trace().size(), 15)
	assert_eq(_script.remaining(), 0)


## ACC-M06-TRADE-C29
func test_bargain_without_skill_repeats_then_accepts_threshold() -> void:
	var answers: Array[Dictionary] = _buy_prefix(0)
	answers.append_array(
		[
			{"expect": "input_number:ui:market.offer_price", "choose": 1},
			{"expect": "show_text:ui:market.counteroffer"},
			{"expect": "input_number:ui:market.offer_price", "choose": 117},
			{"expect": "show_text:ui:market.bargain_accepted"},
			{"expect": "show_text:ui:market.price_set"},
			{"expect": "market.buy.ship", "choose": 2000},
			{"expect": "input_number:ui:market.quantity", "choose": 1},
			_outer_cancel()
		]
	)
	var ctx: FlowContext = _context(answers)
	await BuyFlow.run(ctx, 0)
	assert_eq(ctx.state.player.money, 9883)
	assert_eq(_script.remaining(), 0)


## ACC-M06-TRADE-C29
func test_bookkeeper_negotiation_applies_on_second_low_offer() -> void:
	var answers: Array[Dictionary] = _buy_prefix(0)
	answers.append_array(
		[
			{"expect": "input_number:ui:market.offer_price", "choose": 1},
			{"expect": "show_text:ui:market.counteroffer"},
			{"expect": "input_number:ui:market.offer_price", "choose": 1},
			{"expect": "show_text:ui:market.counteroffer"},
			{"expect": "show_text:ui:market.negotiation"},
			{"expect": "show_text:ui:market.seller_yields"},
			{"expect": "show_text:ui:market.quantity_prelude"},
			{"expect": "market.buy.ship", "choose": 2000},
			{"expect": "input_number:ui:market.quantity", "choose": 1},
			_outer_cancel()
		]
	)
	var ctx: FlowContext = _context(answers)
	var accountant: Person = ctx.state.person(1)
	accountant.post = Person.Post.ACCOUNTANT
	accountant.skills = ["negotiation"]
	ctx.state.party.person_ids[0] = 1
	await BuyFlow.run(ctx, 0)
	assert_eq(ctx.state.player.money, 9886)
	assert_eq(_script.remaining(), 0)


## ACC-M06-TRADE-C30
func test_permit_and_no_controller_and_specialty_threshold() -> void:
	var ctx: FlowContext = _context([])
	ctx.state.port_locations[0].nation_id = 0
	ctx.state.party.item_ids[0] = 0x23
	assert_eq(ctx.services.economy.offers(0)[0].price, 100)
	ctx.state.port_locations[0].nation_id = 6
	ctx.state.party.item_ids[0] = 0x29
	assert_eq(ctx.services.economy.offers(0)[0].price, 120)
	ctx.state.ports[0].specialty_goods_id = 0
	ctx.state.ports[0].specialty_price = 101
	ctx.state.ports[0].market_rates[0] = 90
	assert_eq(ctx.services.economy.offers(0).size(), 1)
	ctx.state.ports[0].market_rates[0] = 89
	assert_true(ctx.services.economy.offers(0)[1].available)


## ACC-M06-TRADE-C31、ACC-X-WIDTH-C15
func test_money_wrap_and_cargo_partial_load() -> void:
	var ctx: FlowContext = _context([])
	ctx.state.player.money = 0xffffffff
	ctx.services.economy.add_money(2, &"test")
	assert_eq(ctx.state.player.money, 1)
	ctx.services.economy.add_money(-2, &"test")
	assert_eq(ctx.state.player.money, 0xffffffff)
	assert_eq(ctx.services.economy.load_cargo(0, 200), 100)
	assert_eq(ctx.services.economy.unload_cargo(0, 200), 100)
	assert_eq(ctx.state.inventories[0].cargo_goods_ids[0], -1)


## ACC-M06-TRADE-C25
func test_post_purchase_precheck_exits_when_no_cash_or_no_room() -> void:
	for reason: String in ["no_money", "no_room", "no_empty_slot"]:
		var answers: Array[Dictionary] = _buy_prefix()
		answers.append_array(
			[
				{"expect": "market.buy.ship", "choose": 2000},
				{"expect": "input_number:ui:market.quantity", "choose": 1},
				{"expect": "show_text:ui:market." + reason}
			]
		)
		var ctx: FlowContext = _context(answers)
		if reason == "no_money":
			ctx.state.player.money = 120
		elif reason == "no_room":
			ctx.state.ships[0].cargo_capacity = 1
		else:
			ctx.state.inventories[0].cargo_goods_ids = [1, 2, 3, 4, -1]
			ctx.state.inventories[0].cargo_amounts = [1, 1, 1, 1, 0]
		var result: FlowResult = await BuyFlow.run(ctx, 0)
		assert_eq(result.kind, FlowResult.Kind.OK)
		assert_eq(ctx.state.inventories[0].cargo_amounts[4 if reason == "no_empty_slot" else 0], 1)
		assert_eq(_script.remaining(), 0)


## ACC-M06-TRADE-C25
func test_full_same_goods_slots_still_fail_empty_slot_precheck() -> void:
	var ctx: FlowContext = _context([])
	var inventory: ShipInventory = ctx.state.inventories[0]
	inventory.cargo_goods_ids = [0, 1, 2, 3, 4]
	inventory.cargo_amounts = [1, 1, 1, 1, 1]
	assert_eq(ctx.services.economy.purchase_flags(inventory), 1)
	assert_eq(ctx.services.economy.purchase_failure(), "market.no_empty_slot")
	assert_false(ctx.services.economy.buy(0, inventory.ship_uid, 0, 1, 120))


## ACC-M06-TRADE-C30
func test_specialty_hint_prioritizes_threshold_then_rate() -> void:
	var ctx: FlowContext = _context([])
	ctx.state.ports[0].specialty_goods_id = 0
	ctx.state.ports[0].specialty_price = 101
	ctx.state.ports[0].specialty_threshold_tens = 60
	ctx.state.ports[0].market_rates[0] = 90
	assert_eq(ctx.services.economy.specialty_message(0), 3)
	assert_eq(ctx.services.economy.offers(0).size(), 1)
	ctx.state.ports[0].specialty_threshold_tens = 0
	assert_eq(ctx.services.economy.specialty_message(0), 4)
	ctx.state.ports[0].market_rates[0] = 89
	assert_eq(ctx.services.economy.specialty_message(0), 5)
	assert_eq(ctx.services.economy.offers(0).size(), 2)


## ACC-M06-TRADE-C27
func test_pending_ship_is_excluded_from_cargo_and_trade() -> void:
	var ctx: FlowContext = _context([])
	var inventory: ShipInventory = ctx.state.inventories[0]
	inventory.cargo_goods_ids[0] = 0
	inventory.cargo_amounts[0] = 10
	ctx.state.player_fleet().ships[0].activity = 2
	assert_true(ctx.services.economy.cargo_ships().is_empty())
	assert_true(ctx.services.economy.list_cargo().is_empty())
	assert_null(ctx.services.economy.inventory_for(inventory.ship_uid))
	assert_eq(ctx.services.economy.load_cargo(0, 1), 0)
	assert_eq(ctx.services.economy.unload_cargo(0, 1), 0)
	assert_false(ctx.services.economy.buy(0, inventory.ship_uid, 0, 1, 120))
	assert_false(ctx.services.economy.sell(0, inventory.ship_uid, 0, 1))
	assert_eq(inventory.cargo_amounts[0], 10)
	assert_eq(ctx.state.player.money, 10000)


## ACC-M06-TRADE-C32
func test_absent_specialty_and_zero_cargo_are_real_entries() -> void:
	var ctx: FlowContext = _context([])
	assert_eq(ctx.services.economy.specialty_message(0), 3)
	ctx.state.inventories[0].cargo_goods_ids[0] = 0
	ctx.state.inventories[0].cargo_amounts[0] = 0
	assert_eq(ctx.services.economy.list_cargo().size(), 1)


## ACC-M06-TRADE-C27
func test_no_ships_returns_without_any_prompt() -> void:
	var ctx: FlowContext = _context([])
	ctx.state.player_fleet().ships.clear()
	await BuyFlow.run(ctx, 0)
	assert_eq(_script.mismatches.size(), 0)


class ZeroPriceEconomy:
	extends EconomyService

	func offers(port_id: int) -> Array[MarketOffer]:
		var result: Array[MarketOffer] = super.offers(port_id)
		result[0].price = 0
		return result


## ACC-M06-TRADE-C32
func test_zero_offer_has_no_invented_unavailable_message() -> void:
	var answers: Array[Dictionary] = _buy_prefix()
	answers.append(_outer_cancel())
	var ctx: FlowContext = _context(answers)
	ctx.services.economy = ZeroPriceEconomy.new(ctx.state, ctx.data, ctx.events)
	await BuyFlow.run(ctx, 0)
	assert_eq(_script.remaining(), 0)
	assert_eq(ctx.state.player.money, 10000)


## ACC-M06-TRADE-C32
func test_buy_confirmation_passes_goods_id_before_price() -> void:
	var answers: Array[Dictionary] = _buy_prefix()
	answers.append({"expect": "market.buy.ship", "cancelled": true})
	answers.append(_outer_cancel())
	var ctx: FlowContext = _context(answers)
	await BuyFlow.run(ctx, 0)
	for ref: TextRef in _script.refs:
		if ref.id == &"ui:market.price":
			assert_eq(ref.args.size(), 2)
			if ref.args.size() == 2:
				var goods_id: int = ref.args[0]
				assert_eq(goods_id, 0)
				var price: int = ref.args[1]
				assert_eq(price, 120)


## ACC-M06-TRADE-C30
func test_specialty_messages_include_goods_name_in_original_parameter_order() -> void:
	for rate: int in [50, 90]:
		var ctx: FlowContext = _context(
			[{"expect": "show_text:ui:market.greeting"}, _outer_cancel()]
		)
		ctx.state.ports[0].specialty_goods_id = 0
		ctx.state.ports[0].specialty_threshold_tens = 0
		ctx.state.ports[0].market_rates[0] = rate
		await BuyFlow.run(ctx, 0)
		var found: bool = false
		for ref: TextRef in _script.refs:
			if ref.id != &"ui:market.specialty":
				continue
			found = true
			assert_eq(ref.args.size(), 2)
			var selector: int = ref.args[0]
			assert_eq(selector, 4 if rate == 90 else 5)
			var goods_id: int = ref.args[1]
			assert_eq(goods_id, 0)
		assert_true(found)


## ACC-M06-TRADE-C34
func test_purchase_survives_save_and_sale_continues_on_loaded_state_without_time() -> void:
	# economy/contracts.json COMMAND:00/01：买入写现金/货槽/行情后存档，读档续卖与不存档连续结果一致。
	var answers: Array[Dictionary] = _buy_prefix()
	answers.append_array(
		[
			{"expect": "market.buy.ship", "choose": 2000},
			{"expect": "input_number:ui:market.quantity", "choose": 10},
			_outer_cancel()
		]
	)
	var ctx: FlowContext = _context(answers)
	var clock: Dictionary = ctx.state.calendar.to_dict()
	await ctx.services.economy.run_facility_command(ctx, &"market", &"buy", 0)
	var loaded: GameState = GameState.from_dict(ctx.state.to_dict())
	assert_eq(loaded.to_dict(), ctx.state.to_dict())
	var resumed: FlowContext = _context(
		[
			{"expect": "market.sell.ship", "choose": 2000},
			{"expect": "market.sell.goods", "choose": 0},
			{"expect": "input_number:ui:market.sell_quantity", "choose": 10},
			{"expect": "show_text:ui:market.no_goods"}
		]
	)
	resumed.state = loaded
	resumed.services.economy = EconomyService.new(loaded, resumed.data, resumed.events)
	await resumed.services.economy.run_facility_command(resumed, &"market", &"sell", 0)
	assert_eq(loaded.player.money, 9820)
	assert_eq(loaded.ports[0].market_rates[0], 50)
	assert_eq(loaded.inventories[0].cargo_goods_ids[0], -1)
	assert_eq(loaded.calendar.to_dict(), clock, "交易命令不推进模拟时间")
	assert_eq(_script.remaining(), 0)
