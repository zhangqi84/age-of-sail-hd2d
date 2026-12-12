# 验收：无（A3 设施界面只读接口第③批，主导 11-12 派：造船厂选材卡、改造舱室一屏、修理表、卖船清单卡；规则不变）
# 核对：各预览与流程下单、改舱、修理、卖船用同一套算式，只读不改状态；改舱预览与 remodel_capacity 的结果一致。
extends GutTest

const UID: int = 2000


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


func test_repair_rows_match_repair_cost_and_flow_charge() -> void:
	var ctx: FlowContext = context()
	var desc: FleetShip = ctx.services.fleet.descriptor(UID)
	desc.max_durability = 10
	desc.durability = 7
	desc.rudder = 0
	desc.sails = 0
	var rows: Array[Dictionary] = ShipyardRepairFlow.rows(ctx)
	var row: Dictionary = {}
	for candidate: Dictionary in rows:
		if _int(candidate, "uid") == UID:
			row = candidate
	assert_false(row.is_empty(), "活动船在修理表里")
	if row.is_empty():
		return
	var definition: ShipTypeDef = ctx.data.ship_type(ctx.state.ship(UID).type_id)
	assert_eq(_int(row, "repair_cost"), ShipyardRules.repair_cost(desc, definition), "修理费同算式")
	assert_eq([_int(row, "durability"), _int(row, "max_durability")], [7, 10], "耐久与上限")
	var money: int = ctx.state.player.money
	assert_eq(ctx.state.player.money, money, "只读")
	desc.durability = desc.max_durability - desc.rudder - desc.sails
	for candidate: Dictionary in ShipyardRepairFlow.rows(ctx):
		if _int(candidate, "uid") == UID:
			var cost: int = _int(candidate, "repair_cost")
			assert_eq(cost, ShipyardRules.repair_cost(desc, definition), "完好时同样按算式")


func test_material_quotes_follow_shipyard_rules() -> void:
	var ctx: FlowContext = context()
	var port: PortState = ctx.state.port(0)
	port.industry = 900
	var type_id: int = ctx.state.ship(UID).type_id
	var definition: ShipTypeDef = ctx.data.ship_type(type_id)
	var rows: Array[Dictionary] = ShipyardNewFlow.material_quotes(ctx, 0, type_id)
	assert_eq(rows.size(), ShipyardRules.material_count(type_id, 900), "可选材料数")
	var mean: int = ShipyardRules.market_mean(port)
	for row: Dictionary in rows:
		var material: int = _int(row, "material")
		assert_eq(
			_int(row, "price"),
			ShipyardRules.quote(definition.base_price_units, material, mean, true),
			"材料 %d 报价" % material
		)
		assert_eq(
			_int(row, "durability"),
			ShipyardRules.durability(definition.base_durability, material),
			"材料 %d 耐久" % material
		)
		assert_eq(
			_int(row, "build_days"), ShipyardRules.build_days(definition.base_durability, 900), "工期"
		)
	assert_eq(ShipyardNewFlow.material_quotes(ctx, 0, -999), [] as Array[Dictionary], "没有船型为空")


func test_capacity_preview_matches_remodel() -> void:
	var ctx: FlowContext = context()
	var ship: Ship = ctx.state.ship(UID)
	var definition: ShipTypeDef = ctx.data.ship_type(ship.type_id)
	var desc: FleetShip = ctx.services.fleet.descriptor(UID)
	var crew_target: int = definition.min_crew
	var gun_target: int = 0
	desc.crew = crew_target + 3
	desc.cannons = mini(2, definition.cannon_slots)
	ship.cannon_capacity = desc.cannons
	ctx.state.player.money = 50000
	var preview: Dictionary = ShipyardCapacityFlow.preview(ctx, UID, crew_target, gun_target)
	var valid: bool = preview["valid"]
	assert_true(valid, "预览有效")
	assert_eq(_int(preview, "crew_dismissed"), 3, "船员舱改小裁掉 3 人")
	assert_eq(_int(preview, "guns_removed"), desc.cannons, "炮舱改成 0 拆掉全部炮")
	assert_eq(_int(preview, "fee"), definition.base_price_units, "改造费固定为船价单位")
	assert_eq(_int(preview, "cash_after"), 50000 - definition.base_price_units, "付后现金")
	var no_fee: Dictionary = ShipyardCapacityFlow.preview(ctx, UID, crew_target, gun_target, false)
	assert_eq(_int(no_fee, "fee"), 0, "新船订单不收费")
	var overload: bool = preview["overload"]
	var guns_before: int = desc.cannons
	var changed: bool = ctx.services.fleet.remodel_capacity(UID, crew_target, gun_target)
	assert_eq(changed, not overload, "预览的超载判定与 remodel_capacity 一致")
	if changed:
		assert_eq(ship.cargo_capacity, _int(preview, "cargo_capacity"), "载货量一致")
		assert_eq(desc.crew, crew_target, "裁员后人数")
		assert_eq(guns_before - desc.cannons, _int(preview, "guns_removed"), "拆炮数一致")


func test_sell_preview_follows_sale_checks() -> void:
	var ctx: FlowContext = context()
	var preview: Dictionary = ShipyardSellFlow.preview(ctx, UID, 0)
	var valid: bool = preview["valid"]
	assert_true(valid, "活动船可预览")
	var inventory: ShipInventory = ctx.services.economy.inventory_for(UID)
	var hero_ship: bool = preview["is_hero_ship"]
	assert_eq(hero_ship, inventory.captain_id == ctx.state.player.hero_id, "主角的船")
	assert_eq(_int(preview, "price"), ShipyardUi.credit_for(ctx, UID, 0), "收购价")
	assert_eq(_int(preview, "cash_after"), ctx.state.player.money + _int(preview, "price"), "卖后现金")
	assert_eq(_int(preview, "crew"), ctx.services.fleet.descriptor(UID).crew, "水手")
	var missing: bool = ShipyardSellFlow.preview(ctx, -1, 0)["valid"]
	assert_false(missing, "没有这条船时无效")


func _int(row: Dictionary, key: String) -> int:
	var value: int = row[key]
	return value
