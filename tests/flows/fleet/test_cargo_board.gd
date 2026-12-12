# 验收：无（A3 舰-07 积载分配工作台，定稿帧 19；“全部装上”是现代化便利项，不改数值与公式）
# 核对：工作台逐行搬运与数量框同一写回；全部装上按行序、装满即停、与逐笔搬到上限结果一致；经典选船作答不变。
extends GutTest

var data: GameData


func before_each() -> void:
	data = GameData.load_from(SyntheticData.write_package())


## 主角船 2000 加一条活动船；两船货舱清空，只留淡水 50 份（500）。
func port_state(capacity: int = 500) -> GameState:
	var state: GameState = GameState.from_dict(data.initial_state())
	state.world.current_port_id = 0
	var uid: int = ShipRules.acquire(state, data, 0)
	ShipRules.descriptor(state, uid).activity = 1
	for desc: FleetShip in SupplyRules.active(state):
		var inventory: ShipInventory = ShipRules.inventory(state, desc.ship_uid)
		inventory.water = 500
		inventory.food = 0
		inventory.materials = 0
		inventory.ammunition = 0
		inventory.cargo_goods_ids.fill(-1)
		inventory.cargo_amounts.fill(0)
		state.ship(desc.ship_uid).cargo_capacity = capacity
	return state


func context(state: GameState, answers: Array[Dictionary] = []) -> FlowContext:
	var events: EventBus = EventBus.new()
	return FlowContext.new(
		state,
		data,
		ScriptedInteraction.new(answers, fail_test),
		events,
		Services.for_state(state, data, events)
	)


## 暂存：商品 5 ×10、商品 6 ×10、炮弹 ×4。
func pool_of() -> ShipCargoPool:
	var pool: ShipCargoPool = ShipCargoPool.new()
	pool.items.append(ShipCargoAmount.new(&"goods", 5, 10))
	pool.items.append(ShipCargoAmount.new(&"goods", 6, 10))
	pool.items.append(ShipCargoAmount.new(&"ammunition", -1, 4))
	return pool


func _rows(board: Dictionary, ship: int) -> Array:
	var ships: Array = board["ships"]
	var entry: Dictionary = ships[ship]
	var rows: Array = entry["rows"]
	return rows


func _int(row: Dictionary, key: String) -> int:
	var value: int = row[key]
	return value


func _pool_amount(pool: ShipCargoPool, kind: StringName, goods_id: int) -> int:
	var found: ShipCargoAmount = pool.find(ShipCargoAmount.new(kind, goods_id, 0))
	return found.amount if found != null else 0


func test_board_rows_carry_pending_and_spec_names() -> void:
	var state: GameState = port_state()
	var ctx: FlowContext = context(state)
	var pool: ShipCargoPool = pool_of()
	var spec: CargoBoardSpec = ShipCargoAllocateFlow.board_spec(ctx, pool, 1)
	assert_eq(spec.ship, 1)
	assert_eq(spec.id, &"shipyard.cargo.ship", "与原选船同 id")
	assert_eq(spec.options.size(), 2, "选项照旧是活动船")
	var second: int = SupplyRules.active(state)[1].ship_uid
	assert_eq(spec.ship_uid(), second)
	assert_eq(spec.focus_value, second, "名单预选当前船")
	assert_eq(spec.ship_names.size(), 2)
	var rows: Array = _rows(spec.board, 1)
	assert_eq(spec.item_names.size(), rows.size(), "货名与当前船行同序")
	var pendings: Array[int] = []
	for row: Dictionary in rows:
		pendings.append(_int(row, "pending"))
	# 行：淡水、食物、资材、炮弹（船上四项）在前，商品 5、商品 6（暂存独有）接后。
	assert_eq(pendings, [0, 0, 0, 4, 10, 10] as Array[int])
	var over: CargoBoardSpec = ShipCargoAllocateFlow.board_spec(ctx, pool, 9)
	assert_eq(over.ship, 1, "越界下标夹回")


func test_set_row_matches_quantity_box_and_clamps() -> void:
	var state: GameState = port_state()
	var ctx: FlowContext = context(state)
	var pool: ShipCargoPool = pool_of()
	var twin_state: GameState = GameState.from_dict(state.to_dict())
	var twin_ctx: FlowContext = context(twin_state)
	var twin_pool: ShipCargoPool = pool_of()
	assert_true(ShipCargoAllocateFlow.set_row(ctx, pool, 2000, 4, 6), "商品 5 装到 6")
	# 对照：数量框路线（选货 4、数量 6）同一写回。
	var inventory: ShipInventory = ShipRules.inventory(twin_state, 2000)
	var aboard: ShipCargoPool = ShipCargoPool.read_inventory(inventory, true)
	var item: ShipCargoAmount = ShipCargoAllocateFlow._choices(aboard, twin_pool)[4]
	twin_ctx.services.fleet.assign_cargo_pool(2000, twin_pool, aboard, item, 6)
	assert_eq(state.to_dict(), twin_state.to_dict(), "与数量框成交同一结果")
	assert_eq(_pool_amount(pool, &"goods", 5), 4)
	assert_true(ShipCargoAllocateFlow.set_row(ctx, pool, 2000, 4, 99), "超上限夹到 limit")
	assert_eq(_pool_amount(pool, &"goods", 5), 0, "上限是暂存加已装")
	assert_false(ShipCargoAllocateFlow.set_row(ctx, pool, 2000, 20, 1), "行号越界不动")


func test_load_all_follows_row_order_and_stops_when_full() -> void:
	# 舱位 70：淡水已占 50 份，只剩 20；行序炮弹（4）→ 商品 5（10）→ 商品 6（只装得下 6）。
	var state: GameState = port_state(70)
	var ctx: FlowContext = context(state)
	var pool: ShipCargoPool = pool_of()
	var moved: int = ShipCargoAllocateFlow.load_all(ctx, pool, 2000)
	assert_eq(moved, 20, "装满即停")
	var inventory: ShipInventory = ShipRules.inventory(state, 2000)
	assert_eq(inventory.ammunition, 4)
	assert_eq([inventory.cargo_goods_ids[0], inventory.cargo_amounts[0]], [5, 10])
	assert_eq([inventory.cargo_goods_ids[1], inventory.cargo_amounts[1]], [6, 6])
	assert_eq(_pool_amount(pool, &"goods", 6), 4, "装不下的留在暂存")
	assert_eq(ShipCargoAllocateFlow.load_all(ctx, pool, 2000), 0, "舱满再按一件也装不上")
	assert_eq(_pool_amount(pool, &"goods", 6), 4)


func test_load_all_equals_stepwise_max() -> void:
	var state: GameState = port_state(70)
	var ctx: FlowContext = context(state)
	var pool: ShipCargoPool = pool_of()
	var twin_state: GameState = GameState.from_dict(state.to_dict())
	var twin_ctx: FlowContext = context(twin_state)
	var twin_pool: ShipCargoPool = pool_of()
	ShipCargoAllocateFlow.load_all(ctx, pool, 2000)
	# 对照：逐行（board 行序）各搬到当时的上限。
	for row: int in 6:
		var rows: Array = _rows(ShipCargoAllocateFlow.board(twin_ctx, twin_pool), 0)
		var entry: Dictionary = rows[row]
		if _int(entry, "pending") > 0:
			ShipCargoAllocateFlow.set_row(twin_ctx, twin_pool, 2000, row, _int(entry, "limit"))
	assert_eq(state.to_dict(), twin_state.to_dict(), "与逐笔搬运结果一致")
	assert_eq(pool.total(), twin_pool.total())


func test_flow_answers_workbench_commands_then_classic_pick() -> void:
	var state: GameState = port_state()
	var second: int = SupplyRules.active(state)[1].ship_uid
	var answers: Array[Dictionary] = [
		{"expect": "shipyard.cargo.ship", "text": CargoBoardSpec.tab(1).text},
		{"expect": "shipyard.cargo.ship", "text": CargoBoardSpec.set_amount(3, 2).text},
		{"expect": "shipyard.cargo.ship", "text": CargoBoardSpec.load_all().text},
		{"expect": "shipyard.cargo.ship", "choose": 2000},
		{"expect": "shipyard.cargo.item", "cancelled": true},
		{"expect": "shipyard.cargo.ship", "cancelled": true},
		{"expect": "confirm:ui:shipyard.confirm", "choose": 1},
	]
	var ctx: FlowContext = context(state, answers)
	var pool: ShipCargoPool = pool_of()
	await ShipCargoAllocateFlow.run(ctx, pool)
	var input: ScriptedInteraction = ctx.ui._interaction
	assert_eq(input.remaining(), 0)
	var specs: Array[CargoBoardSpec] = []
	for menu: MenuSpec in input.menus:
		if menu is CargoBoardSpec:
			specs.append(menu as CargoBoardSpec)
	assert_eq(specs.size(), 5)
	assert_eq([specs[0].ship, specs[1].ship, specs[2].ship, specs[3].ship], [0, 1, 1, 1])
	assert_eq(ShipRules.inventory(state, second).ammunition, 4, "‹ › 先搬 2，全部装上补满 4")
	assert_eq(pool.total(), 0, "全部装上把暂存装完")
	assert_eq(specs[4].ship, 0, "经典选船 2000 后回来停在这条船")
	# 主导 11-22：顶栏写“港名－来源”，船厂交付进来默认“造船厂”。
	assert_eq(specs[0].section.id, &"ui:facility.name.shipyard", "船厂交付顶栏来源")


func test_command_decoding() -> void:
	var set_choice: Choice = CargoBoardSpec.set_amount(2, 15)
	assert_eq(CargoBoardSpec.command(set_choice), CargoBoardSpec.Command.SET)
	assert_eq(CargoBoardSpec.numbers(set_choice), [2, 15] as Array[int])
	assert_eq(CargoBoardSpec.numbers(CargoBoardSpec.tab(3)), [3] as Array[int])
	assert_eq(CargoBoardSpec.command(CargoBoardSpec.load_all()), CargoBoardSpec.Command.LOAD_ALL)
	assert_eq(CargoBoardSpec.command(Choice.answer(2000)), CargoBoardSpec.Command.NONE, "名单答船 uid")
	assert_eq(CargoBoardSpec.command(Choice.cancel()), CargoBoardSpec.Command.NONE)
