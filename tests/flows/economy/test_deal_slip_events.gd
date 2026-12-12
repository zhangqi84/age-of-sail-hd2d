# 验收：无（用户 11-26 成交卡铺开：交易所、码头补给、造船厂各成交点出居中大卡；核心层只补“只通知”事件）
# 只通知，不改判定与数值：成交才发，取消、零量、没补不发；金额是实付或实得，船名在卖船释放前取。
extends GutTest

var _events: Array[GameEvent] = []
## 每条事件发出时脚本还剩几步（看卡片排在哪一步之后）。
var _left_at: Dictionary = {}
var _script: ScriptedInteraction


func _bus() -> EventBus:
	var events: EventBus = EventBus.new()
	_events.clear()
	_left_at.clear()
	events.emitted.connect(
		func(event: GameEvent) -> void:
			_events.append(event)
			if _script != null:
				_left_at[event.type] = _script.remaining()
	)
	return events


func _of(type: StringName) -> Array[GameEvent]:
	return _events.filter(func(event: GameEvent) -> bool: return event.type == type)


func _one(type: StringName) -> Dictionary:
	var found: Array[GameEvent] = _of(type)
	assert_eq(found.size(), 1, "%s 发一次" % type)
	return found[0].data if not found.is_empty() else {}


func _shipyard(answers: Array[Dictionary]) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = _bus()
	_script = ScriptedInteraction.new(answers, fail_test)
	return FlowContext.new(state, data, _script, events, Services.for_state(state, data, events))


func _market(answers: Array[Dictionary]) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	state.ports[0].specialty_goods_id = -1
	var transcript: Array[Dictionary] = []
	for answer: Dictionary in answers:
		if answer["expect"] == "market.buy.goods":
			transcript.append({"expect": "show_text:ui:market.specialty"})
		if answer["expect"] == "input_number:ui:market.quantity":
			transcript.append({"expect": "show_text:ui:market.quantity_prelude"})
		transcript.append(answer)
	var events: EventBus = _bus()
	var services: Services = Services.new()
	services.economy = EconomyService.new(state, data, events)
	_script = ScriptedInteraction.new(transcript, fail_test)
	return FlowContext.new(state, data, _script, events, services)


func _harbor(answers: Array[Dictionary]) -> FlowContext:
	var ctx: FlowContext = _shipyard(answers)
	ctx.state.world.current_port_id = 0
	ctx.services.economy.begin_harbor_supply(0)
	ctx.state.player_fleet().ships[0].crew = 1
	var inventory: ShipInventory = ShipRules.inventory(ctx.state, 2000)
	inventory.food = 100
	inventory.water = 100
	return ctx


func test_market_buy_and_sell_emit_goods_amount_and_money() -> void:
	var ctx: FlowContext = _market(
		[
			{"expect": "show_text:ui:market.greeting"},
			{"expect": "market.buy.goods", "choose": 0, "wait_units": 2},
			{"expect": "show_text:ui:market.assessment"},
			{"expect": "confirm:ui:market.price", "choose": 1, "wait_units": 1},
			{"expect": "market.buy.ship", "choose": 2000},
			{"expect": "input_number:ui:market.quantity", "choose": 10},
			{"expect": "market.buy.goods", "cancelled": true},
			{"expect": "market.sell.ship", "choose": 2000},
			{"expect": "market.sell.goods", "choose": 0},
			{"expect": "input_number:ui:market.sell_quantity", "choose": 10},
			{"expect": "show_text:ui:market.no_goods"}
		]
	)
	await ctx.services.economy.run_facility_command(ctx, &"market", &"buy", 0)
	var bought: Dictionary = _one(&"economy.goods_bought")
	assert_eq(bought, {"goods_id": 0, "amount": 10, "money": 1200}, "买 10 箱付 1,200")
	await ctx.services.economy.run_facility_command(ctx, &"market", &"sell", 0)
	var sold: Dictionary = _one(&"economy.goods_sold")
	assert_eq(sold, {"goods_id": 0, "amount": 10, "money": 1020}, "卖 10 箱得 1,020（同 test_market）")


func test_zero_amount_sale_sends_nothing() -> void:
	var ctx: FlowContext = _market([])
	var inventory: ShipInventory = ctx.state.inventories[0]
	inventory.cargo_goods_ids[0] = 0
	inventory.cargo_amounts[0] = 5
	assert_true(ctx.services.economy.sell(0, inventory.ship_uid, 0, 0), "零量照原版走更新链")
	assert_eq(_of(&"economy.goods_sold").size(), 0, "零量不出卡")


func test_supply_sends_one_merged_event_when_leaving_and_none_when_only_dumped() -> void:
	var ctx: FlowContext = _harbor(
		[
			{"expect": "harbor.supply", "choose": 1},
			{"expect": "input_number:ui:harbor.quantity", "choose": 2},
			{"expect": "harbor.supply", "choose": 1},
			{"expect": "input_number:ui:harbor.quantity", "choose": 1},
			{"expect": "harbor.supply", "cancelled": true}
		]
	)
	await HarborSupplyFlow.run(ctx, 0)
	assert_eq(_of(&"economy.supplied").size(), 1, "补两次，离开时合并一条")
	var supplied: Dictionary = _one(&"economy.supplied")
	var money: int = supplied["money"]
	assert_eq(money, 10000 - ctx.state.player.money, "金额是这次在补给表花的")
	var dumped: FlowContext = _harbor(
		[
			{"expect": "harbor.supply", "choose": -2},
			{"expect": "harbor.supply", "choose": 1},
			{"expect": "input_number:ui:harbor.quantity", "choose": 1},
			{"expect": "harbor.supply", "cancelled": true}
		]
	)
	await HarborSupplyFlow.run(dumped, 0)
	assert_eq(_of(&"economy.supplied").size(), 0, "只卸没补不出")


func test_repair_emits_ship_name_and_cost() -> void:
	var ctx: FlowContext = _shipyard(
		[
			{"expect": "shipyard.repair.ship", "choose": 2000},
			{"expect": "confirm:ui:shipyard.confirm", "choose": 1},
			{"expect": "shipyard.repair.ship", "cancelled": true}
		]
	)
	var desc: FleetShip = ctx.services.fleet.descriptor(2000)
	desc.max_durability = 10
	desc.durability = 7
	ctx.state.ship(2000).custom_name = "海燕"
	await ShipyardRepairFlow.run(ctx, 0)
	var repaired: Dictionary = _one(&"shipyard.repaired")
	var repaired_name: String = repaired["name"]
	assert_eq(repaired_name, "海燕")
	var money: int = repaired["money"]
	assert_eq(money, 60, "同 test_shipyard_flow：10000 → 9940")


func test_remodel_emits_figurehead_and_cannons_but_rename_does_not() -> void:
	var ctx: FlowContext = _shipyard(
		[
			{"expect": "shipyard.remodel", "choose": 0},
			{"expect": "shipyard.remodel.ship", "choose": 2000},
			{"expect": "shipyard.figurehead", "choose": 1},
			{"expect": "confirm:ui:shipyard.figurehead_price", "choose": 1},
			{"expect": "shipyard.figurehead", "cancelled": true},
			{"expect": "shipyard.remodel.ship", "cancelled": true},
			{"expect": "shipyard.remodel", "choose": 1},
			{"expect": "shipyard.remodel.ship", "choose": 2000},
			{"expect": "fleet.cannon", "choose": 0},
			{"expect": "input_number:ui:fleet.cannon_count", "choose": 2},
			{"expect": "confirm:ui:fleet.cannon_price", "choose": 1},
			{"expect": "fleet.cannon", "cancelled": true},
			{"expect": "shipyard.remodel.ship", "cancelled": true},
			{"expect": "shipyard.remodel", "cancelled": true}
		]
	)
	ctx.state.ship(2000).cannon_capacity = 10
	ctx.services.fleet.descriptor(2000).cannons = 0
	ctx.state.port(0).industry = 100
	ctx.state.port(0).commerce = 100
	await ShipyardRemodelFlow.run(ctx, 0)
	var head: Dictionary = _one(&"shipyard.figurehead_fitted")
	var head_label: TextRef = head["label"]
	assert_eq(head_label.id, &"dos-zh:MAIN.EXE:byte:0003D665", "原版船首像名")
	var head_money: int = head["money"]
	assert_eq(head_money, 500)
	var guns: Dictionary = _one(&"shipyard.cannons_fitted")
	var count: int = guns["count"]
	assert_eq(count, 2, "写本次装的门数")
	var gun_money: int = guns["money"]
	assert_eq(head_money + gun_money, 10000 - ctx.state.player.money, "两笔合计等于实扣")


func test_ship_sale_emits_name_taken_before_release_and_gain() -> void:
	var ctx: FlowContext = _shipyard(
		[
			{"expect": "shipyard.sell.ship", "choose": 2000},
			{"expect": "confirm:ui:shipyard.confirm", "choose": 1},
			{"expect": "show_text:ui:shipyard.message"}
		]
	)
	ctx.services.fleet.acquire_ship(0, &"test")
	ctx.state.inventories[0].captain_id = 1
	ctx.services.fleet.descriptor(2000).crew = 0
	ctx.state.ship(2000).custom_name = "旧船"
	# 同 test_shipyard_flow 半价用例：估值 10010，半价 5005。
	ctx.state.ship(2000).material = 2
	ctx.data.rows_for_test(&"ship_types")[0]["base_price_units"] = 1002
	ctx.state.port(0).market_rates.fill(50)
	ctx.state.player.money = 10000
	await ShipyardSellFlow.run(ctx, 0)
	assert_null(ctx.state.ship(2000), "船已释放")
	var sold: Dictionary = _one(&"shipyard.ship_sold")
	var sold_name: String = sold["name"]
	assert_eq(sold_name, "旧船", "船名在释放前取")
	var money: int = sold["money"]
	assert_eq(money, 5005, "所得是半价收购价")
	var left: int = _left_at.get(&"shipyard.ship_sold", -1)
	assert_eq(left, 0, "只剩一艘：208 句说完、回到造船厂菜单才发，不压在旧名单上")


## 同 test_shipyard_purchase 的夹具：两种船型可买、本港可造。
func _purchase(answers: Array[Dictionary]) -> FlowContext:
	var ctx: FlowContext = _shipyard(answers)
	ctx.data._facilities = {"build": [{"id": 0, "values": [1, 255, 255, 255, 255, 255, 255, 255]}]}
	for identifier: int in [0, 1]:
		var row: Dictionary = ctx.data.rows_for_test(&"ship_types")[identifier]
		row.merge(
			{
				"base_price_units": 100,
				"base_durability": 30,
				"capacity": 100,
				"min_crew": 1,
				"max_crew_tens": 8,
				"template_crew_capacity": 20,
				"cannon_slots": 10,
				"description_text_id": "ui:test.ship_description"
			},
			true
		)
	ctx.state.port(0).order_days = 255
	ctx.state.port(0).industry = 500
	ctx.state.port(0).ship_stock_selector = 0
	ctx.state.person(0).post = Person.Post.ADMIRAL
	return ctx


func test_used_ship_card_comes_after_naming_and_names_what_was_paid() -> void:
	var ctx: FlowContext = _purchase(
		[
			{"expect": "show_text:ui:shipyard.message"},
			{"expect": "show_text:ui:shipyard.message"},
			{"expect": "shipyard.exchange", "choose": 2000},
			{"expect": "confirm:ui:shipyard.confirm", "choose": 1},
			{"expect": "confirm:ui:shipyard.exchange_flagship", "choose": 1},
			{"expect": "shipyard.ship_detail", "choose": ShipDetailSpec.YES},
			{"expect": "confirm:ui:shipyard.confirm", "choose": 1},
			{"expect": "input_name:ui:fleet.ship_name", "cancelled": true}
		]
	)
	var stock: UsedShipStock = ctx.state.used_ship_stock[0]
	stock.port_id = 0
	stock.ship_type_ids.assign([-1, 1, -1, -1, -1])
	var before: int = IntOps.s32(ctx.state.player.money)
	var result: FlowResult = await ShipyardUsedFlow.run(ctx, 0)
	assert_eq(result.kind, FlowResult.Kind.OK)
	var got: Dictionary = _one(&"shipyard.ship_acquired")
	var used: bool = got.get("used", false)
	assert_true(used, "买旧船")
	var type_id: int = got["type_id"]
	assert_eq(type_id, 1)
	var paid: int = got["money"]
	assert_eq(paid, before - IntOps.s32(ctx.state.player.money), "实付（含旧船折价）")
	var left: int = _left_at.get(&"shipyard.ship_acquired", -1)
	assert_eq(left, 0, "命名、搬货、任命都结束才发")


func test_delivered_ship_card_says_new_ship() -> void:
	var ctx: FlowContext = _purchase([{"expect": "confirm:ui:shipyard.finished", "choose": 1}])
	ctx.state.party.person_ids[0] = 1
	ctx.state.person(1).post = Person.Post.FIRST_MATE
	var uid: int = ctx.services.fleet.acquire_ship_at(1, 12)
	ctx.services.fleet.prepare_ship(uid, 2, 30, 0)
	ctx.state.port(0).order_days = 0
	_events.clear()
	await ShipyardDeliveryFlow.run(ctx, 0)
	var got: Dictionary = _one(&"shipyard.ship_acquired")
	var used: bool = got.get("used", true)
	assert_false(used, "领订造的新船")
	var paid: int = got["money"]
	assert_eq(paid, 0, "没换旧船，不付不得")
