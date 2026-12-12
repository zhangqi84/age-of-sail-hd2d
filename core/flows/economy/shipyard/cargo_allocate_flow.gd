# B06/4477C0：逐船逐项新总量提交；退出确认D3/DB，只丢弃本流程余量，不自动装货。
# 数字/条目取消返回上层，已提交的新船、船名、货物均保留。
# #317 中文24E43（港内MENU27第5项）与船厂24EF7共用24D6E：城市版从空暂存区开始。
class_name ShipCargoAllocateFlow
extends RefCounted

const DISCARD_ROWS_PER_PAGE: int = 5


## section：顶栏来源名（A3 舰-07 顶栏写“港名－来源”）；船厂交付默认“造船厂”。
static func run(
	ctx: FlowContext, pool: ShipCargoPool, section: TextRef = TextRef.ui("facility.name.shipyard")
) -> void:
	if pool.items.is_empty():
		return
	await _run(ctx, pool, section)


## #317 中文24E43：空暂存区也进入，船间搬运；读档使旧owner失效时返回LOAD_REQUESTED。
static func run_city(ctx: FlowContext, section: TextRef = null) -> FlowResult:
	var owner: GameState = ctx.state
	await _run(ctx, ShipCargoPool.new(), section)
	if ctx.state != owner:
		return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
	return FlowResult.make()


static func _run(ctx: FlowContext, pool: ShipCargoPool, section: TextRef = null) -> void:
	var owner: GameState = ctx.state
	var current: int = 0
	while ctx.state == owner:
		# A3 舰-07：选船名单兼积载工作台（CargoBoardSpec）；经典皮肤照旧答船 uid，下面三层不变。
		var spec: CargoBoardSpec = board_spec(ctx, pool, current)
		spec.section = section
		var ship: Choice = Choice.cancel()
		if not spec.options.is_empty():
			ship = await ctx.ui.choose(spec)
		if ctx.state != owner:
			return
		var numbers: Array[int] = CargoBoardSpec.numbers(ship)
		match CargoBoardSpec.command(ship):
			CargoBoardSpec.Command.TAB:
				if numbers.size() == 1:
					current = clampi(numbers[0], 0, maxi(0, spec.options.size() - 1))
				continue
			CargoBoardSpec.Command.SET:
				if numbers.size() == 2:
					set_row(ctx, pool, spec.ship_uid(), numbers[0], numbers[1])
				continue
			CargoBoardSpec.Command.LOAD_ALL:
				load_all(ctx, pool, spec.ship_uid())
				continue
		if ship.cancelled:
			if pool.total() > 0:
				# D3 要丢弃余货：取消仍按“否”回到选船，免得误按 Esc 把货丢掉。
				var notes: Array[TextRef] = _discard_notes(ctx, pool)
				for page: int in notes.size() - 1:
					await ctx.ui.show_text(notes[page])
				if await ShipyardUi.confirm(ctx, 0xd3, [], notes[-1]):
					return
				continue
			# DEC-MODERNIZE（RC-101）：DB“可以吗？”上按 Esc、右键、返回直接离开；答“否”照原版回选船。
			var leave: Choice = await ctx.ui.confirm_cancellable(
				TextRef.ui("shipyard.confirm", [0xdb])
			)
			if leave.cancelled or leave.value == 1:
				return
			continue
		for index: int in spec.options.size():
			if spec.options[index].value == ship.value:
				current = index
		await _ship(ctx, pool, ship.value)


## A3 舰-07 积载工作台的说明：选船名单＋船况卡（与原选船同 id、同选项），另带 board、货名与船名。
## current 为选中船的下标（越界夹回）；名单预选这条船。
static func board_spec(ctx: FlowContext, pool: ShipCargoPool, current: int) -> CargoBoardSpec:
	var spec: CargoBoardSpec = CargoBoardSpec.new()
	spec.board = board(ctx, pool)
	var ships: Array = spec.board["ships"]
	spec.ship = clampi(current, 0, maxi(0, ships.size() - 1))
	var uid: int = spec.ship_uid()
	ShipyardUi.fill_ship_list(ctx, &"shipyard.cargo.ship", spec, uid)
	for entry: Dictionary in ships:
		var ship_uid: int = entry["uid"]
		spec.ship_names.append(TextRef.ui("fleet.ship", [ship_uid]))
	if uid >= 0:
		var selected: Dictionary = ships[spec.ship]
		for row: Dictionary in selected["rows"]:
			var kind: StringName = row["kind"]
			var goods_id: int = row["goods_id"]
			spec.item_names.append(_item_name(ctx, ShipCargoAmount.new(kind, goods_id, 0)))
	return spec


## 工作台“‹ ›”：uid 船第 row 行（与 board 行同序）装到 amount（这艘船上该货调整后的总量），夹在
## 0..limit，与数量框同一写回（assign_cargo_pool；不成交也照 24E26 写回船行）。返回是否成交。
static func set_row(ctx: FlowContext, pool: ShipCargoPool, uid: int, row: int, amount: int) -> bool:
	var inventory: ShipInventory = ctx.services.economy.inventory_for(uid)
	var model: Ship = ctx.state.ship(uid)
	if inventory == null or model == null:
		return false
	var aboard: ShipCargoPool = ShipCargoPool.read_inventory(inventory, true)
	var choices: Array[ShipCargoAmount] = _choices(aboard, pool)
	if row < 0 or row >= choices.size():
		return false
	var item: ShipCargoAmount = choices[row]
	var upper: int = pool.limit(aboard, item, model.cargo_capacity)
	var committed: bool = false
	if upper >= 0:
		committed = ctx.services.fleet.assign_cargo_pool(
			uid, pool, aboard, item, clampi(amount, 0, upper)
		)
	if not committed:
		ctx.services.fleet.rewrite_cargo(uid, aboard)
	return committed


## 工作台“全部装上”（现代化便利项，定稿帧 19；不改数值与公式）：暂存货物按 uid 船的行序（与 board 行同序）
## 自上而下逐行装到上限；上限与逐笔搬运同一算式（ShipCargoPool.limit：舱位、满 9 项），装不下的留在暂存。
## 返回装上的总量（0 为一件也没装上）。
static func load_all(ctx: FlowContext, pool: ShipCargoPool, uid: int) -> int:
	var inventory: ShipInventory = ctx.services.economy.inventory_for(uid)
	var model: Ship = ctx.state.ship(uid)
	if inventory == null or model == null:
		return 0
	var order: Array[ShipCargoAmount] = _choices(
		ShipCargoPool.read_inventory(inventory, true), pool
	)
	var moved: int = 0
	for item: ShipCargoAmount in order:
		if pool.find(item) == null:
			continue
		var aboard: ShipCargoPool = ShipCargoPool.read_inventory(inventory, true)
		var held: ShipCargoAmount = aboard.find(item)
		var before: int = held.amount if held != null else 0
		var upper: int = pool.limit(aboard, item, model.cargo_capacity)
		if upper <= before:
			continue
		if ctx.services.fleet.assign_cargo_pool(uid, pool, aboard, item, upper):
			moved += upper - before
	return moved


## A3 积载工作台（只读）：暂存区，各活动船（与选船菜单同序）的条目、已装与舱位。
## 条目与选船后菜单同序（船上已有的在前，暂存区独有的接后）；limit 与数量框上限同一算式，-1 为满 9 项不能放；
## pending 为暂存区里同一种货的数量（没有为 0）。
static func board(ctx: FlowContext, pool: ShipCargoPool) -> Dictionary:
	var ships: Array[Dictionary] = []
	for desc: FleetShip in SupplyRules.active(ctx.state):
		var inventory: ShipInventory = ctx.services.economy.inventory_for(desc.ship_uid)
		var model: Ship = ctx.state.ship(desc.ship_uid)
		if inventory == null or model == null:
			continue
		var aboard: ShipCargoPool = ShipCargoPool.read_inventory(inventory, true)
		var rows: Array[Dictionary] = []
		for item: ShipCargoAmount in _choices(aboard, pool):
			var held: ShipCargoAmount = aboard.find(item)
			var stored: ShipCargoAmount = pool.find(item)
			rows.append(
				{
					"kind": item.kind,
					"goods_id": item.goods_id,
					"amount": held.amount if held != null else 0,
					"limit": pool.limit(aboard, item, model.cargo_capacity),
					"pending": stored.amount if stored != null else 0
				}
			)
		ships.append(
			{
				"uid": desc.ship_uid,
				"rows": rows,
				"used": aboard.total(),
				"capacity": model.cargo_capacity
			}
		)
	var pending: Array[Dictionary] = []
	for item: ShipCargoAmount in pool.items:
		pending.append({"kind": item.kind, "goods_id": item.goods_id, "amount": item.amount})
	return {"pool": pending, "ships": ships}


static func _choices(aboard: ShipCargoPool, pool: ShipCargoPool) -> Array[ShipCargoAmount]:
	var choices: Array[ShipCargoAmount] = aboard.items.duplicate()
	for item: ShipCargoAmount in pool.items:
		if aboard.find(item) == null:
			choices.append(item)
	return choices


static func _ship(ctx: FlowContext, pool: ShipCargoPool, uid: int) -> void:
	var owner: GameState = ctx.state
	var inventory: ShipInventory = ctx.services.economy.inventory_for(uid)
	var model: Ship = ctx.state.ship(uid)
	if inventory == null or model == null:
		return
	while ctx.state == owner:
		var aboard: ShipCargoPool = ShipCargoPool.read_inventory(inventory, true)
		var choices: Array[ShipCargoAmount] = _choices(aboard, pool)
		var options: Array[MenuOption] = []
		for index: int in choices.size():
			options.append(
				MenuOption.make(
					index,
					TextRef.ui(
						"shipyard.cargo.item", [choices[index].kind, choices[index].goods_id]
					)
				)
			)
		var selected: Choice = await ctx.ui.choose(MenuSpec.make(&"shipyard.cargo.item", options))
		if ctx.state != owner or selected.cancelled:
			return
		if selected.value < 0 or selected.value >= choices.size():
			continue
		var item: ShipCargoAmount = choices[selected.value]
		var upper: int = pool.limit(aboard, item, model.cargo_capacity)
		var committed: bool = false
		if upper >= 0:
			# 现代化改动（DEC-MODERNIZE，RC-222）：数量是这艘船调整后的总量，默认当前量，提示写明现有多少。
			var held: ShipCargoAmount = aboard.find(item)
			var current: int = held.amount if held != null else 0
			var key: String = (
				"shipyard.cargo.quantity_supply"
				if item.kind in [&"water", &"food"]
				else "shipyard.cargo.quantity"
			)
			var name: TextRef = _item_name(ctx, item)
			var count: Choice = await ctx.ui.input_number(
				TextRef.ui(key, [name, current]),
				0,
				upper,
				0,
				mini(current, upper),
				null,
				name,
				TextRef.ui("number.have", [current])
			)
			if ctx.state != owner:
				return
			if not count.cancelled:
				committed = ctx.services.fleet.assign_cargo_pool(
					uid, pool, aboard, item, count.value
				)
		# 24E26：24B3D之后无条件调用24A51写回船行并重算载重缓存（RC-222 起保留水粮个位）。
		if not committed:
			ctx.services.fleet.rewrite_cargo(uid, aboard)


static func _item_name(ctx: FlowContext, item: ShipCargoAmount) -> TextRef:
	if item.kind != &"goods":
		return TextRef.ui("supply." + String(item.kind))
	var goods: GoodsDef = ctx.data.goods(item.goods_id)
	return goods.name if goods != null else TextRef.ui("modern.goods_unavailable")


## 现代化改动（RC-222）：D3 前列明要丢弃什么。水粮与数量框同口径，按份显示。
## 一船最多 9 项，文本框两行放不下；分页列全，最后一页留在确认框下方。
static func _discard_notes(ctx: FlowContext, pool: ShipCargoPool) -> Array[TextRef]:
	var notes: Array[TextRef] = []
	var rows: TextRef = null
	for index: int in pool.items.size():
		var item: ShipCargoAmount = pool.items[index]
		var key: String = (
			"shipyard.cargo.discard_row_supply"
			if item.kind in [&"water", &"food"]
			else "shipyard.cargo.discard_row"
		)
		var row: TextRef = TextRef.ui(key, [_item_name(ctx, item), item.amount])
		rows = row if rows == null else ItemUseRules.concat(rows, row)
		if (index + 1) % DISCARD_ROWS_PER_PAGE == 0 or index == pool.items.size() - 1:
			notes.append(TextRef.ui("shipyard.cargo.discard", [rows]))
			rows = null
	return notes
