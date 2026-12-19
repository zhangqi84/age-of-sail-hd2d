# 验收：无（A3 ⑨ 码-03 出航检查卡、码-04 补给表一屏，界面新增；规则与作答顺序不变）
# 核对：原出航门不变，续航按当前配给估计；调配给和一键补给后重问，补给表保留手动装卸。
extends GutTest

var scripted: ScriptedInteraction


func context(answers: Array[Dictionary] = []) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	var services: Services = Services.for_state(state, data, events)
	scripted = ScriptedInteraction.new(answers, fail_test)
	var ctx: FlowContext = FlowContext.new(state, data, scripted, events, services)
	state.world.current_port_id = 0
	services.economy.begin_harbor_supply(0)
	state.player_fleet().ships[0].crew = 10
	state.party.water_percent = 100
	state.party.food_percent = 100
	var inv: ShipInventory = ShipRules.inventory(state, 2000)
	inv.sailing_crew_percent = 50
	inv.secondary_crew_percent = 50
	inv.crew_health = 100
	inv.food = 300
	inv.water = 200
	return ctx


func _ids(card: ConfirmCardSpec) -> Array[StringName]:
	var ids: Array[StringName] = []
	for row: Dictionary in card.checks:
		var text: TextRef = row["text"]
		ids.append(text.id)
	return ids


func _marks(card: ConfirmCardSpec) -> Array[int]:
	var marks: Array[int] = []
	for row: Dictionary in card.checks:
		var mark: int = row["mark"]
		marks.append(mark)
	return marks


func test_sail_card_rows_when_allowed() -> void:
	var ctx: FlowContext = context()
	var card: ConfirmCardSpec = HarborSailFlow.sail_card(ctx, HarborRules.departure(ctx.state))
	assert_eq(card.layout, ConfirmCardSpec.LAYOUT_CHECKLIST)
	assert_eq(
		_ids(card), [&"ui:harbor.check.crew", &"ui:harbor.check.days", &"ui:harbor.check.days"]
	)
	assert_eq(
		_marks(card), [ConfirmCardSpec.MARK_OK, ConfirmCardSpec.MARK_OK, ConfirmCardSpec.MARK_OK]
	)
	var water: TextRef = card.checks[1]["text"]
	var food: TextRef = card.checks[2]["text"]
	var water_days: int = water.args[1]
	var food_days: int = food.args[1]
	assert_eq([water_days, food_days], [17, 26], "日耗 11，离港先扣一次")
	assert_eq(card.ask.id, &"ui:harbor.quick.depart")
	var days: int = card.ask.args[0]
	assert_eq(days, 17)
	assert_not_null(card.action)
	assert_false(card.yes_blocked)
	assert_not_null(card.link, "卡上有“调配给”")


func test_sail_card_blocks_yes_and_names_crewless_ship() -> void:
	var ctx: FlowContext = context()
	ctx.state.player_fleet().ships[0].crew = 0
	var card: ConfirmCardSpec = HarborSailFlow.sail_card(ctx, HarborRules.departure(ctx.state))
	assert_true(card.yes_blocked, "不能出航：“是”禁用")
	assert_true(card.default_no)
	assert_eq(_ids(card), [&"ui:harbor.check.no_crew"], "全舰队没有水手时食水不计天数")
	assert_eq(card.ask.id, &"ui:harbor.message")
	var code: int = card.ask.args[0]
	assert_eq(code, 0x39, "这样可走不了（57）")


func test_sail_card_marks_short_supply() -> void:
	var ctx: FlowContext = context()
	ShipRules.inventory(ctx.state, 2000).food = 5
	var card: ConfirmCardSpec = HarborSailFlow.sail_card(ctx, HarborRules.departure(ctx.state))
	assert_eq(
		_marks(card), [ConfirmCardSpec.MARK_OK, ConfirmCardSpec.MARK_OK, ConfirmCardSpec.MARK_FAIL]
	)
	assert_eq(_ids(card)[2], &"ui:harbor.check.short", "食物：不够一天")
	assert_true(card.yes_blocked)


func test_departure_confirm_carries_card_and_link_reopens_after_rations() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "confirm:ui:harbor.confirm", "choose": ConfirmCardSpec.LINK},
			{"expect": "city.sidebar.rations", "cancelled": true},
			{"expect": "confirm:ui:harbor.confirm", "choose": 0},
		]
	)
	var before: Dictionary = ctx.state.to_dict()
	await HarborSailFlow.run(ctx, 0)
	assert_eq(scripted.remaining(), 0, "调配给 → 配给面板 → 重问")
	assert_eq(scripted.confirm_cards.size(), 2)
	assert_not_null(scripted.confirm_cards[0], "确认带检查卡")
	assert_eq(ctx.state.to_dict(), before, "答“否”不出航")


func test_refusal_shows_card_and_link_reopens() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "show_text:ui:harbor.message_reason", "choose": ConfirmCardSpec.LINK},
			{"expect": "city.sidebar.rations", "cancelled": true},
			{"expect": "show_text:ui:harbor.message_reason"},
		]
	)
	ShipRules.inventory(ctx.state, 2000).water = 0
	await HarborSailFlow.run(ctx, 0)
	assert_eq(scripted.remaining(), 0)
	var card: ConfirmCardSpec = scripted.confirm_cards[0]
	assert_true(card.yes_blocked, "不能出航的卡")


func test_classic_answers_never_link() -> void:
	# 经典皮肤只会答是／否：答 1 照旧出航，不会进配给面板。
	var ctx: FlowContext = context([{"expect": "confirm:ui:harbor.confirm", "choose": 1}])
	var result: FlowResult = await HarborSailFlow.run(ctx, 0)
	assert_eq(result.value, 1)
	assert_eq(scripted.remaining(), 0)


func test_supply_table_spec_keeps_menu_values_and_tracks_spent() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "harbor.supply", "choose": 1},
			{"expect": "input_number:ui:harbor.quantity", "choose": 2},
			{"expect": "harbor.supply", "cancelled": true},
		]
	)
	var money: int = ctx.state.player.money
	await HarborSupplyFlow.run(ctx, 0)
	assert_eq(scripted.remaining(), 0)
	var first: SupplyTableSpec = scripted.menus[0] as SupplyTableSpec
	assert_not_null(first, "补给表一屏的说明")
	assert_eq(first.title.id, &"ui:menu.harbor.supply", "标题同原文字菜单")
	assert_eq(first.options.size(), first.cells.size() + 1, "页签一行加每格一行")
	assert_eq(first.options[0].value, SupplyTableSpec.TOGGLE)
	for index: int in first.cells.size():
		assert_eq(first.options[index + 1].value, index, "格号即作答值")
	assert_eq(first.ships.size(), 1)
	var ship: Dictionary = first.ships[0]
	assert_eq(_int(ship, "uid"), 2000)
	assert_gt(_int(ship, "capacity"), 0)
	assert_eq(first.spent, 0)
	var second: SupplyTableSpec = scripted.menus[1] as SupplyTableSpec
	var price: int = ctx.services.economy.supply_price(&"food")
	assert_eq(second.spent, 2 * price, "本次花费 = 进场现金 − 现在现金")
	assert_eq(second.money, money - 2 * price)
	assert_eq(second.focus, 1, "回到表上焦点留在刚选的格")
	var heading: TextRef = scripted.number_statuses[0]
	assert_eq(heading.id, &"ui:harbor.cell_load", "数量卡写现有与最多可补")


func _int(row: Dictionary, key: String) -> int:
	var value: int = row[key]
	return value


func test_quick_supply_loads_only_deficits_and_updates_table() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "harbor.supply", "choose": SupplyTableSpec.QUICK},
			{"expect": "harbor.fleet_supply", "choose": FleetSupplySpec.answer(0, 30)},
			{"expect": "harbor.supply", "cancelled": true},
		]
	)
	ctx.state.ship(2000).cargo_capacity = 180
	ctx.state.player.money = 5000
	var inv: ShipInventory = ShipRules.inventory(ctx.state, 2000)
	inv.water = 201
	await HarborSupplyFlow.run(ctx, 0)
	assert_eq(scripted.remaining(), 0)
	assert_eq([inv.water, inv.food], [341, 350], "保留零头，按整份补足")
	var cost: int = 5 * ctx.services.economy.supply_price(&"food")
	assert_eq(ctx.state.player.money, 5000 - cost)
	assert_eq((scripted.menus[2] as SupplyTableSpec).spent, cost)


func test_previously_blocked_sail_can_supply_and_still_cancel() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "show_text:ui:harbor.message_reason", "choose": ConfirmCardSpec.ACTION},
			{"expect": "harbor.fleet_supply", "choose": FleetSupplySpec.answer(1, 10)},
			{"expect": "confirm:ui:harbor.confirm", "choose": ConfirmCardSpec.ACTION},
			{"expect": "harbor.fleet_supply", "choose": FleetSupplySpec.answer(2, 30)},
			{"expect": "confirm:ui:harbor.confirm", "choose": 0},
		]
	)
	ctx.state.ship(2000).cargo_capacity = 180
	ctx.state.player.money = 5000
	var inv: ShipInventory = ShipRules.inventory(ctx.state, 2000)
	inv.water = 0
	var result: FlowResult = await HarborSailFlow.run(ctx, 0)
	assert_eq(result.value, 0)
	assert_eq(scripted.remaining(), 0)
	assert_eq([inv.water, inv.food], [130, 350])
	assert_eq(ctx.state.player.money, 5000 - 5 * ctx.services.economy.supply_price(&"food"))
	assert_eq(ctx.state.world.current_port_id, 0)
	var days: int = scripted.confirm_cards[-1].ask.args[0]
	assert_eq(days, 10)


func test_quick_cancel_and_over_limit_do_not_write() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "harbor.fleet_supply", "cancelled": true},
			{"expect": "harbor.fleet_supply", "choose": FleetSupplySpec.answer(0, 90)},
		]
	)
	ctx.state.player.money = 0
	var before: Dictionary = ctx.state.to_dict()
	var dialog: HarborDialog = HarborDialog.new(ctx)
	assert_false(await HarborSupplyFlow.quick(ctx, dialog))
	assert_false(await HarborSupplyFlow.quick(ctx, dialog))
	assert_eq(ctx.state.to_dict(), before)


func test_plan_limits_and_separate_rations() -> void:
	var ctx: FlowContext = context()
	var inv: ShipInventory = ShipRules.inventory(ctx.state, 2000)
	ctx.state.ship(2000).cargo_capacity = TradeRules.used_space(inv) + 12
	ctx.state.party.water_percent = 50
	ctx.state.player.money = 60
	var plan: FleetSupplyPlan = FleetSupplyPlan.capture(ctx.state, 30)
	assert_eq([plan.daily_water, plan.daily_food], [6, 11])
	assert_eq(plan.maximum(0), 28)
	assert_eq(plan.maximum(1), 52)
	assert_eq(plan.maximum(2), 28)
	var funds: String = plan.quote(FleetSupplyPlan.Mode.BOTH, 29).problem
	var space: String = plan.quote(FleetSupplyPlan.Mode.WATER, 53).problem
	assert_eq(funds, "funds")
	assert_eq(space, "space")
	var water_only: Dictionary = plan.quote(FleetSupplyPlan.Mode.WATER, 52)
	assert_eq(_int(water_only, "cost"), 0)
	assert_eq(_int(water_only, "days"), 26, "单补淡水时仍受粮食约束")
	var can_load: bool = plan.quote(FleetSupplyPlan.Mode.BOTH, 10).can_load
	assert_false(can_load)
	assert_eq(_int(plan.quote(FleetSupplyPlan.Mode.FOOD, 28), "water"), 0)


func test_multi_ship_carries_for_full_ship_and_excludes_inactive() -> void:
	var ctx: FlowContext = context(
		[{"expect": "harbor.fleet_supply", "choose": FleetSupplySpec.answer(0, 30)}]
	)
	var state: GameState = ctx.state
	state.ship(2000).cargo_capacity = TradeRules.used_space(ShipRules.inventory(state, 2000))
	for uid: int in [9001, 9002]:
		var ship: Ship = Ship.new()
		ship.uid = uid
		ship.cargo_capacity = 100
		state.ships.append(ship)
		var member: FleetShip = FleetShip.new()
		member.ship_uid = uid
		member.ship_link = "ship"
		member.crew = 8
		member.activity = 1 if uid == 9001 else 0
		member.slot = uid - 9000
		state.player_fleet().ships.append(member)
		var inv: ShipInventory = ShipInventory.new()
		inv.ship_uid = uid
		inv.crew_health = 100
		state.inventories.append(inv)
	state.player.money = 10000
	var plan: FleetSupplyPlan = FleetSupplyPlan.capture(state, 30)
	assert_eq(plan.ships.size(), 2)
	assert_eq(plan.maximum(0), 36)
	var rows: Array[Dictionary] = plan.distribute(0, 30)
	assert_eq(rows.size(), 2)
	assert_eq([rows[0].water, rows[0].food], [0, 0])
	assert_eq([rows[1].water, rows[1].food], [42, 32])
	assert_true(await HarborSupplyFlow.quick(ctx, HarborDialog.new(ctx)))
	var carrier: ShipInventory = ShipRules.inventory(state, 9001)
	var inactive: ShipInventory = ShipRules.inventory(state, 9002)
	assert_eq([carrier.water, carrier.food], [420, 320])
	assert_eq([inactive.water, inactive.food], [0, 0])
	assert_eq(state.player.money, 10000 - 32 * ctx.services.economy.supply_price(&"food"))
	ctx.services.fleet.daily_consumption(ctx.rng.main, true)
	assert_eq(SupplyRules.days_left(state, &"water", 100, false), 30)
	assert_eq(SupplyRules.days_left(state, &"food", 100, false), 30)


func test_full_hold_and_u16_limit_never_overfill() -> void:
	var ctx: FlowContext = context()
	var inv: ShipInventory = ShipRules.inventory(ctx.state, 2000)
	inv.water = 65534
	inv.food = 0
	ctx.state.player.money = 1000
	ctx.state.ship(2000).cargo_capacity = TradeRules.used_space(inv) + 8
	var plan: FleetSupplyPlan = FleetSupplyPlan.capture(ctx.state, 30)
	assert_eq(plan.maximum(FleetSupplyPlan.Mode.WATER), FleetSupplyPlan.endurance(65534, 11))
	assert_eq(plan.maximum(FleetSupplyPlan.Mode.BOTH), 6)
	assert_true(plan.distribute(FleetSupplyPlan.Mode.BOTH, 7).is_empty())
	ctx.state.ship(2000).cargo_capacity -= 8
	plan = FleetSupplyPlan.capture(ctx.state, 30)
	assert_eq(plan.maximum(FleetSupplyPlan.Mode.BOTH), 0)


func test_distribute_solves_extreme_u16_water_and_food_capacities() -> void:
	for reverse: bool in [false, true]:
		var ctx: FlowContext = context()
		var state: GameState = ctx.state
		state.player.money = 1000000
		state.party.water_percent = 100
		state.party.food_percent = 100
		var inv_a: ShipInventory = ShipRules.inventory(state, 2000)
		state.player_fleet().ships[0].crew = 1
		inv_a.water = 0 if reverse else 300
		inv_a.food = 300 if reverse else 0
		state.ship(2000).cargo_capacity = TradeRules.used_space(inv_a) + 6
		var specs: Array[Dictionary] = [
			{
				"uid": 9101,
				"crew": 1,
				"water": 0 if reverse else 65535,
				"food": 65535 if reverse else 0,
				"free": 6600
			},
			{
				"uid": 9102,
				"crew": 498,
				"water": 500 if reverse else 0,
				"food": 0 if reverse else 500,
				"free": 0
			},
		]
		for i: int in specs.size():
			var item: Dictionary = specs[i]
			var ship: Ship = Ship.new()
			ship.uid = item.uid
			var inv: ShipInventory = ShipInventory.new()
			inv.ship_uid = item.uid
			inv.water = item.water
			inv.food = item.food
			inv.crew_health = 100
			var free_slots: int = item.free
			ship.cargo_capacity = TradeRules.used_space(inv) + free_slots
			state.ships.append(ship)
			state.inventories.append(inv)
			var member: FleetShip = FleetShip.new()
			member.ship_uid = item.uid
			member.ship_link = "ship"
			member.crew = item.crew
			member.activity = 1
			member.slot = i + 1
			state.player_fleet().ships.append(member)
		var plan: FleetSupplyPlan = FleetSupplyPlan.capture(state, 20)
		var q: Dictionary = plan.quote(FleetSupplyPlan.Mode.BOTH, 130)
		var can_load: bool = q.can_load
		assert_true(can_load, "可行报价应可装载")
		var rows: Array[Dictionary] = plan.distribute(FleetSupplyPlan.Mode.BOTH, 130)
		assert_eq(rows.size(), 3, "可行报价必有分配解")
		if rows.size() == 3:
			if reverse:
				assert_eq([rows[0].water, rows[0].food], [0, 6])
				assert_eq([rows[1].water, rows[1].food], [6540, 0])
			else:
				assert_eq([rows[0].water, rows[0].food], [6, 0])
				assert_eq([rows[1].water, rows[1].food], [0, 6540])
			assert_eq([rows[2].water, rows[2].food], [0, 0])


func test_zero_cash_can_still_fill_water() -> void:
	var ctx: FlowContext = context(
		[{"expect": "harbor.fleet_supply", "choose": FleetSupplySpec.answer(1, 30)}]
	)
	ctx.state.player.money = 0
	ctx.state.ship(2000).cargo_capacity = 160
	var inv: ShipInventory = ShipRules.inventory(ctx.state, 2000)
	inv.food = 0
	var plan: FleetSupplyPlan = FleetSupplyPlan.capture(ctx.state, 30)
	assert_eq(plan.maximum(0), 0)
	assert_true(await HarborSupplyFlow.quick(ctx, HarborDialog.new(ctx)))
	assert_eq([inv.water, inv.food, ctx.state.player.money], [350, 0, 0])


func test_presets_are_ignored_on_dump_tab() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "harbor.supply", "choose": -2},
			{"expect": "harbor.supply", "choose": SupplyTableSpec.QUICK},
			{"expect": "harbor.supply", "cancelled": true},
		]
	)
	var before: int = ShipRules.inventory(ctx.state, 2000).water
	await HarborSupplyFlow.run(ctx, 0)
	assert_eq(scripted.remaining(), 1, "卸下页不认预设值，当作离开")
	assert_eq(ShipRules.inventory(ctx.state, 2000).water, before)
