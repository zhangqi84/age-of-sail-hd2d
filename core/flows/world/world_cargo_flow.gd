# MOD08 loot-load复用MOD07公共资源池。与船厂同一容量/写回算法，增加世界流程读档守卫。
class_name WorldCargoFlow
extends RefCounted


static func ships(ctx: FlowContext) -> Array[MenuOption]:
	var result: Array[MenuOption] = []
	for ship: FleetShip in SupplyRules.active(ctx.state):
		result.append(MenuOption.make(ship.ship_uid, TextRef.ui("world.ship", [ship.ship_uid])))
	return result


static func run(dialog: WorldDialog, pool: ShipCargoPool) -> void:
	var last: int = -1
	while dialog.valid():
		var ctx: FlowContext = dialog.ctx
		var menu: LedgerSpec = _board(ctx, LedgerSpec.SHIPS)
		menu.options = menu.ships
		menu.initial_focus = last
		for option: MenuOption in menu.ships:
			var inventory: ShipInventory = ShipRules.inventory(ctx.state, option.value)
			var aboard: ShipCargoPool = ShipCargoPool.read_inventory(inventory, true)
			_manifest(ctx.data, menu, option.value, _items(aboard, pool), aboard, pool)
		var selected: Choice = await ctx.ui.choose(menu)
		if not dialog.valid():
			return
		if selected.cancelled:
			if await dialog.confirm(0xdb if pool.total() == 0 else 0xd3):
				return
			continue
		last = selected.value
		await allocate_ship(dialog, pool, selected.value)


static func allocate_ship(dialog: WorldDialog, pool: ShipCargoPool, uid: int) -> void:
	var ctx: FlowContext = dialog.ctx
	var inventory: ShipInventory = ShipRules.inventory(ctx.state, uid)
	var ship: Ship = ctx.state.ship(uid)
	if (
		inventory == null
		or ship == null
		or not SupplyRules.active(ctx.state).has(ctx.services.fleet.descriptor(uid))
	):
		return
	var last: ShipCargoAmount
	while dialog.valid():
		var aboard: ShipCargoPool = ShipCargoPool.read_inventory(inventory, true)
		var choices: Array[ShipCargoAmount] = _items(aboard, pool)
		var menu: LedgerSpec = _board(ctx, LedgerSpec.ITEMS)
		menu.selected_ship = uid
		_manifest(ctx.data, menu, uid, choices, aboard, pool)
		for index: int in choices.size():
			var cargo: ShipCargoAmount = choices[index]
			var label: TextRef = TextRef.ui("world.cargo.item", [cargo.kind, cargo.goods_id])
			menu.options.append(MenuOption.make(index, label))
			if last != null and choices[index].matches(last) and menu.initial_focus < 0:
				menu.initial_focus = index
		var choice: Choice = await ctx.ui.choose(menu)
		if not dialog.valid() or choice.cancelled:
			return
		if choice.value < 0 or choice.value >= choices.size():
			continue
		var item: ShipCargoAmount = choices[choice.value]
		last = item
		var limit: int = pool.limit(aboard, item, ship.cargo_capacity)
		if limit < 0:
			continue
		# 0xd4 不调用参谋。保留原问句、缺省初值和范围，标题下补充船上现有量。
		var row: LedgerSpec.Line = menu.manifests[uid][choice.value]
		var count: Choice = await ctx.ui.input_number(
			TextRef.ui("world.number", [0xd4]),
			0,
			limit,
			0,
			-1,
			null,
			row.label,
			TextRef.ui("number.have", [row.first])
		)
		if not dialog.valid():
			return
		if not count.cancelled and count.value >= 0 and count.value <= limit:
			ctx.services.fleet.assign_cargo_pool(uid, pool, aboard, item, count.value)


static func _board(ctx: FlowContext, key: StringName) -> LedgerSpec:
	var menu: LedgerSpec = LedgerSpec.new(key, [])
	menu.ships = ships(ctx)
	for option: MenuOption in menu.ships:
		var ship: Ship = ctx.state.ship(option.value)
		if ship != null:
			menu.ship_types[option.value] = ship.type_id
	return menu


## 保留原船上顺序和零量补给，末尾追加仅在池中的货物。
static func _items(aboard: ShipCargoPool, pool: ShipCargoPool) -> Array[ShipCargoAmount]:
	var result: Array[ShipCargoAmount] = aboard.items.duplicate()
	for item: ShipCargoAmount in pool.items:
		if aboard.find(item) == null:
			result.append(item)
	return result


## 用与数量上限相同的库存快照和单位，绝不把可写的货池交给界面。
static func _manifest(
	data: GameData,
	menu: LedgerSpec,
	uid: int,
	choices: Array[ShipCargoAmount],
	aboard: ShipCargoPool,
	pool: ShipCargoPool
) -> void:
	var lines: Array[LedgerSpec.Line] = []
	for item: ShipCargoAmount in choices:
		var pending: ShipCargoAmount = pool.find(item)
		var held: ShipCargoAmount = aboard.find(item)
		var label: TextRef
		if item.kind == &"goods":
			var goods: GoodsDef = data.goods(item.goods_id)
			label = goods.name if goods != null else TextRef.ui("modern.goods_unavailable")
		else:
			label = TextRef.ui("supply." + String(item.kind))
		lines.append(
			LedgerSpec.Line.new(
				label,
				item.kind,
				item.goods_id,
				held.amount if held != null else 0,
				pending.amount if pending != null else 0
			)
		)
	menu.manifests[uid] = lines
