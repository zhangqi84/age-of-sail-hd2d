# 验收：无（A3 设施界面只读接口第④批，主导 11-12 派：码头出航检查卡、补给表；规则不变）
# 核对：出航检查卡与出航门同一结果，缺水手时食水也照算；补给表每格的单价与上限与选格后数量框同一算式，只读。
extends GutTest


func context() -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	var services: Services = Services.for_state(state, data, events)
	var ctx: FlowContext = FlowContext.new(
		state, data, ScriptedInteraction.new([], fail_test), events, services
	)
	state.world.current_port_id = 0
	services.economy.begin_harbor_supply(0)
	state.player_fleet().ships[0].crew = 10
	var inv: ShipInventory = ShipRules.inventory(state, 2000)
	inv.sailing_crew_percent = 50
	inv.secondary_crew_percent = 50
	inv.crew_health = 100
	inv.food = 300
	inv.water = 200
	return ctx


func test_checklist_matches_departure_gate() -> void:
	var ctx: FlowContext = context()
	var gate: Dictionary = HarborRules.departure(ctx.state)
	var card: Dictionary = HarborSailFlow.checklist(ctx)
	var allowed: bool = card["allowed"]
	var gate_allowed: bool = gate["allowed"]
	assert_eq(allowed, gate_allowed, "能否出航同出航门")
	assert_eq(_int(card, "message"), _int(gate, "message"), "句号同出航门")
	assert_eq(_int(card, "days"), 20, "天数 = min(粮 300, 水 200) ÷ 船员 10")
	assert_eq(
		[_int(card, "food"), _int(card, "water"), _int(card, "crew")], [300, 200, 10], "全舰队合计"
	)
	var crewless: Array = card["crewless_uids"]
	assert_true(crewless.is_empty(), "都有水手")


func test_checklist_keeps_supplies_when_crewless() -> void:
	var ctx: FlowContext = context()
	ctx.state.player_fleet().ships[0].crew = 0
	var card: Dictionary = HarborSailFlow.checklist(ctx)
	var allowed: bool = card["allowed"]
	assert_false(allowed, "缺水手不能出航")
	assert_eq(_int(card, "message"), 0x39, "57 句")
	var crewless: Array = card["crewless_uids"]
	assert_true(2000 in crewless, "列出缺水手的船")
	assert_eq([_int(card, "food"), _int(card, "water")], [300, 200], "缺水手时食水照算")


func test_supply_table_matches_number_box_limits() -> void:
	var ctx: FlowContext = context()
	var economy: EconomyService = ctx.services.economy
	ctx.state.player.money = 1000
	var rows: Array[Dictionary] = HarborSupplyFlow.table(ctx)
	assert_eq(rows.size(), economy.cargo_ships().size() * HarborRules.KINDS.size(), "船×四项")
	for row: Dictionary in rows:
		var uid: int = row["uid"]
		var kind: StringName = row["kind"]
		var quote: Dictionary = HarborSupplyFlow.limit(economy, uid, kind, false)
		assert_eq(_int(row, "price"), economy.supply_price(kind), "%s 单价" % kind)
		assert_eq(_int(row, "max_count"), _int(quote, "max_count"), "%s 上限同数量框" % kind)
		assert_eq(_int(row, "free_space"), economy.free_space(uid), "舱位余量")
		var unit: int = HarborRules.unit(kind)
		var stock: int = economy.inventory_for(uid).get(kind)
		assert_eq(_int(row, "stock_units"), IntOps.div_trunc(stock, unit), "%s 存量（份）" % kind)
	var water: Dictionary = rows[0]
	var kind: StringName = water["kind"]
	assert_eq(kind, &"water", "第一格是淡水")
	assert_eq(_int(water, "price"), 0, "淡水免费")
	assert_eq(_int(water, "crew"), 10, "带上该船水手（预设钮用）")
	assert_eq(ctx.state.player.money, 1000, "只读")


func test_dump_table_counts_existing_units() -> void:
	var ctx: FlowContext = context()
	for row: Dictionary in HarborSupplyFlow.table(ctx, true):
		assert_eq(_int(row, "price"), 0, "丢弃不收钱")
		assert_eq(_int(row, "max_count"), _int(row, "stock_units"), "丢弃上限是现有份数")


func _int(row: Dictionary, key: String) -> int:
	var value: int = row[key]
	return value
