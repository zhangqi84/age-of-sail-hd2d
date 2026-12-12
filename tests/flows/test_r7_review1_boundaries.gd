# 需求：REQ-M05-NAV、REQ-M06-SERVICE   验收：ACC-M05-NAV、ACC-M06-DISPATCH、ACC-X-SAVE-RECOVER
extends GutTest


func context(port_id: int = 1) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var raw: PackedByteArray = []
	raw.resize(10000)
	raw[40 * 100 + 42] = 0x74 if port_id == 1 else 0x78
	data._world_map = WorldMapDef.new(100, 100, raw)
	data.rows_for_test(&"ports")[port_id]["world_x"] = 42
	data.rows_for_test(&"ports")[port_id]["world_y"] = 40
	state.port_locations[port_id].known = true
	state.player_fleet().world_x = 40
	state.player_fleet().world_y = 40
	state.world.current_port_id = -1
	state.party.person_ids.fill(-1)
	state.person(0).nav_level = 100
	state.person(0).nav_exp = 0
	state.party.days_at_sea = 2
	state.rng.main.set_trace(true)
	var events: EventBus = EventBus.new()
	return FlowContext.new(
		state,
		data,
		ScriptedInteraction.new(
			[{"expect": "confirm:ui:voyage.enter_port", "choose": 1}], fail_test
		),
		events,
		Services.for_state(state, data, events)
	)


func diagnostic_count(code: StringName) -> int:
	var count: int = 0
	for row: Dictionary in Diagnostics.history():
		if row.code == code:
			count += 1
	return count


## R7:M05-NAV-REVIEW1-01：命中库存不生成、不取随机，只把这条移到 LRU 队首。
func test_cached_arrival_has_no_stock_miss_diagnostic() -> void:
	var ctx: FlowContext = context()
	ctx.state.used_ship_stock.clear()
	for port_id: int in [0, 1, 2]:
		var stock: UsedShipStock = UsedShipStock.new()
		stock.id = port_id
		stock.port_id = port_id
		stock.ship_type_ids.assign([0, -1, -1, -1, -1])
		ctx.state.used_ship_stock.append(stock)
	var cached: UsedShipStock = ctx.state.used_ship_stock[1]
	Diagnostics.clear()
	assert_eq(await ctx.services.voyage.port_call(ctx), 1)
	assert_same(ctx.state.used_ship_stock[0], cached)
	assert_eq(cached.ship_type_ids, [0, -1, -1, -1, -1])
	assert_eq(diagnostic_count(&"voyage.arrival_stock_adaptation_pending"), 0)
	assert_eq(ctx.rng.main.trace().size(), 0)


## RC-326（DOS-EN 21070..211BB、buildings.md Used Ship）：普通港 miss 在进港时就生成 3 本地 + 2 共享并进 LRU 队首。
func test_uncached_normal_arrival_generates_stock_and_evicts_oldest() -> void:
	var ctx: FlowContext = context()
	ctx.data._facilities["used"] = [{"id": 0, "values": [0, 0, 0, 0, 0, 0, 0, 0]}]
	ctx.data._facilities["shared"] = [
		{"id": 0, "values": [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]}
	]
	ctx.state.port(1).ship_stock_selector = 0
	ctx.state.port(1).industry = 1000
	ctx.state.used_ship_stock.clear()
	for port_id: int in [2, 3, 4]:
		var stock: UsedShipStock = UsedShipStock.new()
		stock.id = ctx.state.used_ship_stock.size()
		stock.port_id = port_id
		stock.ship_type_ids.assign([0, -1, -1, -1, -1])
		ctx.state.used_ship_stock.append(stock)
	Diagnostics.clear()
	assert_eq(await ctx.services.voyage.port_call(ctx), 1)
	var ports: Array[int] = []
	for stock: UsedShipStock in ctx.state.used_ship_stock:
		ports.append(stock.port_id)
	assert_eq(ports, [1, 2, 3], "进港即进队首，挤掉最久未访问的 4 号港")
	assert_eq(ctx.state.used_ship_stock[0].ship_type_ids, [0, 0, 0, 0, 0])
	assert_eq(diagnostic_count(&"voyage.arrival_stock_adaptation_pending"), 0)


## R7:M05-NAV-REVIEW1-03：补给港无PortState也奖励；库存对象、顺序和内容不变。
func test_supply_port_awards_experience_without_touching_stock() -> void:
	var ctx: FlowContext = context(100)
	assert_null(ctx.state.port(100), "补给港不能误用普通港状态")
	ctx.state.used_ship_stock.clear()
	var stock: UsedShipStock = UsedShipStock.new()
	stock.id = 0
	stock.port_id = 1
	stock.ship_type_ids.assign([0, -1, -1, -1, -1])
	ctx.state.used_ship_stock.append(stock)
	var before: Dictionary = stock.to_dict()
	Diagnostics.clear()
	assert_eq(await ctx.services.voyage.port_call(ctx), 100)
	assert_eq(ctx.state.person(0).nav_exp, 8)
	assert_eq(ctx.state.used_ship_stock.size(), 1)
	assert_same(ctx.state.used_ship_stock[0], stock)
	assert_eq(stock.to_dict(), before)
	assert_eq(diagnostic_count(&"voyage.arrival_stock_adaptation_pending"), 0)
	assert_eq(ctx.rng.main.trace().size(), 0)


## R7:X-SAVE-RECOVER-REVIEW1-01：缺voyage的旧档迁移必须将默认地点实际写回state。
func test_missing_voyage_migration_attaches_default_to_state() -> void:
	var original: Dictionary = {"save_version": 2, "state": {"sentinel": 7}}
	var migrated: Dictionary = SaveMigrations.new().migrate(original, 2)
	var version: int = migrated.get("save_version", -1)
	# 迁移链一路升到当前版本（#321 起为4）。
	assert_eq(version, SaveData.SAVE_VERSION)
	var fields: Dictionary = migrated.get("state", {})
	assert_true(fields.has("voyage"))
	var voyage: Dictionary = fields.get("voyage", {})
	var site_id: int = voyage.get("current_landing_site_id", -99)
	var sentinel: int = fields.get("sentinel", -1)
	var original_state: Dictionary = original["state"]
	assert_eq(site_id, -1)
	assert_eq(sentinel, 7)
	assert_false(original_state.has("voyage"), "迁移不改输入文档")


## R7:M06-DISPATCH-REVIEW1-01：父层mask刷新只读，不重算AEEE；进酒馆才改写旧指针（中文2C885）。
func test_waitress_mask_is_read_only_and_entry_updates_pointer() -> void:
	var ctx: FlowContext = context()
	ctx.state.person(0).national_command_modifier = true
	PubWaitressRules.previous_id = -1
	var ui: FacilityInteraction = FacilityInteraction.new()
	ui.choices = [Choice.cancel()]
	ctx.ui = UiPort.new(ui, ctx.rng)
	await FacilityMenuFlow.run(ctx, &"pub", 1)
	var expected: PubNpc = PubWaitressRules.first(ctx.state, 1)
	var entered: int = PubWaitressRules.previous_id
	assert_eq(entered, expected.id if expected != null else -1)
	for index: int in 5:
		FacilityMenuFlow.command_enabled(ctx, &"pub", &"waitress", 1)
	assert_eq(PubWaitressRules.previous_id, entered, "mask查询不改写AEEE")
	PubWaitressRules.previous_id = -1
