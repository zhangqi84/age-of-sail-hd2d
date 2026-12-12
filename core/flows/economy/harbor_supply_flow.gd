# harbor.supply：网格逐笔提交，取消返回保留已补/已丢；不退款，不取业务随机。
# 先库存再资金；补给港仅传supply=true，沿用既存普通港live行情。
class_name HarborSupplyFlow
extends RefCounted


static func run(ctx: FlowContext, port_id: int, supply: bool = false) -> FlowResult:
	var dialog: HarborDialog = HarborDialog.new(ctx)
	var economy: EconomyService = ctx.services.economy
	if not supply:
		economy.begin_harbor_supply(port_id)
	var dumping: bool = false
	# A3 码-04：本次花费按进场现金做差（卸下不退钱）。
	var entry_money: int = economy.get_money()
	var focus: int = -1
	# 用户 11-26 成交卡铺开：离开补给表时补过就合并出一张卡（只通知），只卸没补不出。
	var loaded: bool = false
	while dialog.valid():
		var options: Array[MenuOption] = [
			MenuOption.make(-2, TextRef.ui("harbor.toggle", [dumping]))
		]
		var cells: Array[Dictionary] = []
		for inventory: ShipInventory in economy.cargo_ships():
			for kind: StringName in HarborRules.KINDS:
				options.append(
					MenuOption.make(
						cells.size(), TextRef.ui("harbor.cell", [inventory.ship_uid, kind])
					)
				)
				cells.append({"uid": inventory.ship_uid, "kind": kind})
		var choice: Choice = await ctx.ui.choose(
			_table_spec(ctx, options, dumping, entry_money, focus)
		)
		if not dialog.valid():
			choice.cancelled = true
		if choice.cancelled:
			break
		if choice.value == -2:
			dumping = not dumping
			continue
		if (
			not dumping
			and choice.value in [SupplyTableSpec.PRESET_WATER, SupplyTableSpec.PRESET_FOOD]
		):
			loaded = apply_preset(ctx, choice.value == SupplyTableSpec.PRESET_FOOD) or loaded
			continue
		if choice.value < 0 or choice.value >= cells.size():
			break
		focus = choice.value
		var cell: Dictionary = cells[choice.value]
		var uid: int = cell.uid
		var kind: StringName = cell.kind
		var quote: Dictionary = limit(economy, uid, kind, dumping)
		var unit: int = quote["unit"]
		var stock: int = quote["stock"]
		var price: int = quote["price"]
		var maximum: int = quote["max_count"]
		if not dumping:
			if kind != &"water" and price <= 0:
				# TODO(needs-research): 异常行情低16乘积转负后的数量窗边界未发布；不伪造免费或倒贴。
				Diagnostics.warn(&"harbor.nonpositive_supply_price", {"price": price})
				continue
			if price > 0 and not economy.can_pay(price):
				await _cannot_afford(ctx, dialog, kind, price)
				continue
		# RC-074：上限为 0 时写明原因：补给是舱位已满，丢弃是船上没有这一项。
		var note: TextRef = TextRef.ui("harbor.limit_empty" if dumping else "harbor.limit_full")
		# A3 码-04（定稿帧 15）：数量卡标题“{船名}　{项}”，下写“现有 ××　最多可补（可卸）××”。
		var count: Choice = await ctx.ui.input_number(
			TextRef.ui("harbor.quantity", [cell.uid, kind, dumping]),
			0,
			maximum,
			price,
			-1,
			note,
			TextRef.ui(
				"harbor.cell_head", [TextRef.ui("ship.name", [uid]), TextRef.ui("supply." + kind)]
			),
			TextRef.ui(
				"harbor.cell_dump" if dumping else "harbor.cell_load",
				[IntOps.div_trunc(stock, unit), maximum]
			)
		)
		if not dialog.valid():
			break
		if count.cancelled or count.value <= 0 or count.value > maximum:
			continue
		if ctx.services.fleet.set_supply(
			uid, kind, stock + count.value * unit * (-1 if dumping else 1)
		):
			if not dumping:
				economy.add_money(-count.value * price, &"harbor.supply")
				loaded = true
	if loaded:
		ctx.events.emit(
			&"economy.supplied", {"money": maxi(0, IntOps.s32(entry_money - economy.get_money()))}
		)
	return dialog.result()


## A3 码-04 补给表一屏的说明（只读）：格子数据、各船舱位、本次花费与现金；作答仍是原文字菜单的值。
static func _table_spec(
	ctx: FlowContext, options: Array[MenuOption], dumping: bool, entry_money: int, focus: int
) -> SupplyTableSpec:
	var economy: EconomyService = ctx.services.economy
	var spec: SupplyTableSpec = SupplyTableSpec.make_table(options)
	spec.dumping = dumping
	spec.cells = table(ctx, dumping)
	spec.focus = focus
	var money: int = economy.get_money()
	spec.money = money
	spec.spent = maxi(0, entry_money - money)
	for inventory: ShipInventory in economy.cargo_ships():
		var ship: Ship = ctx.state.ship(inventory.ship_uid)
		var row: Dictionary = {"uid": inventory.ship_uid, "ship_type": -1, "used": 0, "capacity": 0}
		if ship != null:
			row["ship_type"] = ship.type_id
			row["capacity"] = ship.cargo_capacity
			row["used"] = maxi(0, ship.cargo_capacity - economy.free_space(inventory.ship_uid))
			var definition: ShipTypeDef = ctx.data.ship_type(ship.type_id)
			# 没取名的船，船名就是船型，不另写一行（同改造舱室一屏）。
			if definition != null and not ship.custom_name.is_empty():
				row["type_name"] = TextRef.of(StringName(definition.name_text_id))
		spec.ships.append(row)
	return spec


## A3 码-04 预设钮（DEC-MODERNIZE，分镜问题 7 用户选 A）：只是代填数字，逐船按选格同一上限（舱位、65535、现金）
## 逐笔成交。淡水补满：每船补到上限。食物补到同天数：每船食物补到与该船淡水同份数（同船同人数即同天数），
## 已够的不卸。单价非正（异常行情）时食物不动，同选格时的处理。
## 返回是否真补了（有船补进至少一份）。
static func apply_preset(ctx: FlowContext, food: bool) -> bool:
	var economy: EconomyService = ctx.services.economy
	var kind: StringName = &"food" if food else &"water"
	var loaded: bool = false
	for inventory: ShipInventory in economy.cargo_ships():
		var uid: int = inventory.ship_uid
		var quote: Dictionary = limit(economy, uid, kind, false)
		var unit: int = quote["unit"]
		var stock: int = quote["stock"]
		var price: int = quote["price"]
		var count: int = quote["max_count"]
		if food:
			if price <= 0:
				continue
			var water: int = IntOps.div_trunc(inventory.water, HarborRules.unit(&"water"))
			count = mini(count, water - IntOps.div_trunc(stock, unit))
		if count <= 0:
			continue
		if ctx.services.fleet.set_supply(uid, kind, stock + count * unit):
			loaded = true
			if price > 0:
				economy.add_money(-count * price, &"harbor.supply")
	return loaded


## 一格（某船、某项）的存量、单价与这次最多补或丢几份；补给时受舱位、65535 上限与现金限制，丢弃时为现有份数。
## 单价非正（异常行情）或买不起一份时由调用方处理；这里照算，不改规则。
static func limit(economy: EconomyService, uid: int, kind: StringName, dumping: bool) -> Dictionary:
	var inventory: ShipInventory = economy.inventory_for(uid)
	var unit: int = HarborRules.unit(kind)
	var stock: int = inventory.get(kind) if inventory != null else 0
	var price: int = 0
	var maximum: int = IntOps.div_trunc(stock, unit)
	if not dumping:
		price = economy.supply_price(kind)
		maximum = maxi(0, economy.free_space(uid))
		maximum = mini(maximum, IntOps.div_trunc(65535 - stock, unit))
		if price > 0:
			maximum = mini(maximum, IntOps.div_trunc(IntOps.s32(economy.get_money()), price))
	return {"stock": stock, "unit": unit, "price": price, "max_count": maximum}


## A3 补给表（只读）：网格里每格（船×淡水/食物/资材/炮弹）的存量（份）、单位、单价、这次最多几份、
## 舱位余量与该船水手（两个预设钮用）。与 run 选格后同一算式；本次花费由界面拿进场时现金做差。
static func table(ctx: FlowContext, dumping: bool = false) -> Array[Dictionary]:
	var economy: EconomyService = ctx.services.economy
	var rows: Array[Dictionary] = []
	for inventory: ShipInventory in economy.cargo_ships():
		var desc: FleetShip = ctx.services.fleet.descriptor(inventory.ship_uid)
		for kind: StringName in HarborRules.KINDS:
			var quote: Dictionary = limit(economy, inventory.ship_uid, kind, dumping)
			var stock: int = quote["stock"]
			var unit: int = quote["unit"]
			rows.append(
				{
					"uid": inventory.ship_uid,
					"kind": kind,
					"stock_units": IntOps.div_trunc(stock, unit),
					"unit": unit,
					"price": quote["price"],
					"max_count": quote["max_count"],
					"free_space": economy.free_space(inventory.ship_uid),
					"crew": desc.crew if desc != null else 0
				}
			)
	return rows


## RC-164 现代化改动（DEC-MODERNIZE）：原版买不起一份就说 28“金币用完了”；
## 改为只有身上一个金币都没有时才这么说，还有钱但不够一份时说明单价。判断条件不变。
static func _cannot_afford(
	ctx: FlowContext, dialog: HarborDialog, kind: StringName, price: int
) -> void:
	if IntOps.s32(ctx.services.economy.get_money()) <= 0:
		await dialog.show(28)
		return
	await ctx.ui.show_text(
		TextRef.ui("harbor.cannot_afford", [TextRef.ui("supply." + String(kind)), price])
	)
