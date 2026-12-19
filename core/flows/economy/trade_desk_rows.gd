# 单货柜台的数据：按当前港口和存档填货单与船，不改状态、不取随机。
class_name TradeDeskRows
extends RefCounted

## 原版 ITEM.MES 里写着“备用”或错位的序号，这些说明不显示（线 3 核对）。
const NO_ORIGINAL_DESC: Array[int] = [27, 28, 45, 46, 47, 48, 49, 79, 89]


static func market_buy(ctx: FlowContext, port_id: int, desk: TradeDeskSpec) -> void:
	var service: EconomyService = ctx.services.economy
	var keep: TradeDeskRow = desk.row()
	var port: PortState = ctx.state.port(port_id)
	desk.money = service.get_money()
	desk.rows.clear()
	for offer: MarketOffer in service.offers(port_id):
		var line: TradeDeskRow = TradeDeskRow.new()
		line.key = offer.goods_id
		line.goods_id = offer.goods_id
		line.name = ctx.data.goods(offer.goods_id).name
		line.price = desk.agreed.get(offer.goods_id, offer.price)
		line.can_haggle = not desk.agreed.has(offer.goods_id)
		line.rate = port.market_rates[offer.category]
		line.base_price = TradeRules.buy_price(
			offer.base_price, TradeDeskSpec.NORMAL_RATE, service.has_permit(port_id)
		)
		line.held = _held(service, offer.goods_id)
		# 中文MESSAGE22：现金不足半价时不能买也不能讲价。
		if not service.can_pay(IntOps.div_trunc(offer.price, 2)):
			line.enabled = false
			line.reason = TextRef.ui("market.insufficient_price")
		desk.rows.append(line)
	_ships(ctx, desk, true)
	desk.note.clear()
	if not service.has_permit(port_id):
		desk.note.append(TextRef.ui("trade.no_permit"))
	var message: int = service.specialty_message(port_id)
	if message != 0:
		# 中文MESSAGE 4/5：商品名占位在选择号之后。
		var text_args: Array = [message]
		if message == 4 or message == 5:
			text_args.append(port.specialty_goods_id)
		desk.note.append(TextRef.ui("market.specialty", text_args))
	if keep != null:
		desk.reselect(keep.key)


static func market_sell(ctx: FlowContext, port_id: int, desk: TradeDeskSpec) -> void:
	var service: EconomyService = ctx.services.economy
	var keep: TradeDeskRow = desk.row()
	var port: PortState = ctx.state.port(port_id)
	desk.money = service.get_money()
	desk.rows.clear()
	_ships(ctx, desk, false)
	var last_ship: int = -1
	for entry: CargoEntry in service.list_cargo():
		var goods: GoodsDef = ctx.data.goods(entry.goods_id)
		var line: TradeDeskRow = TradeDeskRow.new()
		line.key = entry.goods_id
		line.goods_id = entry.goods_id
		line.name = goods.name
		line.price = service.get_price(port_id, entry.goods_id)
		line.rate = port.market_rates[goods.category]
		line.base_price = service.get_price(port_id, entry.goods_id, TradeDeskSpec.NORMAL_RATE)
		line.amount = entry.amount
		line.ship_uid = entry.ship_uid
		line.slot = entry.slot
		if entry.ship_uid != last_ship:
			last_ship = entry.ship_uid
			line.group = TextRef.ui("ship.name", [entry.ship_uid])
			line.group_free = service.free_space(entry.ship_uid)
		desk.rows.append(line)
	desk.note.clear()
	if keep != null:
		desk.reselect(keep.key, keep.ship_uid)


static func shop_buy(ctx: FlowContext, port_id: int, desk: TradeDeskSpec) -> void:
	var economy: EconomyService = ctx.services.economy
	var keep: TradeDeskRow = desk.row()
	desk.money = economy.get_money()
	desk.rows.clear()
	_bag(ctx, desk)
	for identifier: int in economy.item_shop_offers(port_id):
		var item: ItemDef = ctx.data.item(identifier)
		var line: TradeDeskRow = _item_row(ctx, item)
		line.price = IntOps.s16(item.price_hundreds) * 100
		match economy.item_purchase_failure(identifier):
			&"duplicate":
				line.enabled = false
				line.tag = TextRef.ui("trade.owned")
				line.reason = FacilityText.message(332)
			&"money":
				line.enabled = false
				line.reason = FacilityText.message(239)
		desk.rows.append(line)
	if keep != null:
		desk.reselect(keep.key)


static func shop_sell(ctx: FlowContext, desk: TradeDeskSpec) -> void:
	var economy: EconomyService = ctx.services.economy
	var keep: TradeDeskRow = desk.row()
	desk.money = economy.get_money()
	desk.rows.clear()
	_bag(ctx, desk)
	for identifier: int in economy.bag_items():
		var item: ItemDef = ctx.data.item(identifier)
		var state: ItemState = economy.item_state(identifier)
		var line: TradeDeskRow = _item_row(ctx, item)
		line.price = desk.agreed.get(identifier, FacilityRules.sale_quote(item.price_hundreds))
		line.can_haggle = not desk.agreed.has(identifier)
		if state != null and state.equipped:
			line.enabled = false
			line.tag = TextRef.ui("trade.equipped")
			line.tag_good = true
			line.reason = FacilityText.message(333)
		elif state != null and state.rating_or_discovery == 0:
			line.enabled = false
			line.tag = TextRef.ui("trade.not_for_sale")
			line.tag_warn = true
			line.reason = FacilityText.message(929)
		desk.rows.append(line)
	if keep != null:
		desk.reselect(keep.key)


static func _item_row(ctx: FlowContext, item: ItemDef) -> TradeDeskRow:
	var line: TradeDeskRow = TradeDeskRow.new()
	line.key = item.id
	line.name = item.name
	line.category = ItemUseRules.category_text(item.category)
	_equipment(ctx, item, line)
	line.desc_key = "item.desc." + item.key
	line.image_selector = item.image_selector
	if item.key.begins_with("original:item:"):
		var ordinal: int = item.key.trim_prefix("original:item:").to_int()
		if not NO_ORIGINAL_DESC.has(ordinal):
			line.desc = TextRef.of(StringName("dos-zh:ITEM.MES:byte:%08X" % (ordinal * 0x91)))
	return line


## UX-051：品级同背包。单挑取实际攻防值，同级的两把剑仍可能有强弱之分。
static func _equipment(ctx: FlowContext, item: ItemDef, line: TradeDeskRow) -> void:
	var state: ItemState = ItemUseRules.item_state(ctx.state, item.id)
	if state == null:
		return
	var grade: int = ItemUseRules.grade(item.category, state.rating_or_discovery)
	if grade < 0:
		return
	line.grade = ItemUseRules.grade_text(grade)
	if state.equipped:
		return  # 保留品级，不与自身比较。
	line.comparison = TextRef.ui("trade.unequipped")
	var group: int = ItemUseRules.equipment_group(item.category)
	for id: int in ctx.state.party.item_ids:
		if id < 0:
			continue
		var worn: ItemState = ItemUseRules.item_state(ctx.state, id)
		if worn == null or not worn.equipped:
			continue
		var definition: ItemDef = ctx.data.item(id)
		if definition == null or ItemUseRules.equipment_group(definition.category) != group:
			continue
		var rank: int = ItemUseRules.grade(definition.category, worn.rating_or_discovery)
		line.current = TextRef.ui(
			"trade.current_gear", [definition.name, ItemUseRules.grade_text(rank)]
		)
		if state.rating_or_discovery > worn.rating_or_discovery:
			line.comparison = TextRef.ui("trade.stronger")
		elif state.rating_or_discovery < worn.rating_or_discovery:
			line.comparison = TextRef.ui("trade.weaker")
		else:
			line.comparison = TextRef.ui("trade.equal")


static func _bag(ctx: FlowContext, desk: TradeDeskSpec) -> void:
	var slots: Array[int] = ctx.state.party.item_ids
	desk.bag_size = slots.size()
	desk.bag_used = slots.size() - slots.count(-1)


static func _held(service: EconomyService, goods_id: int) -> int:
	var total: int = 0
	for entry: CargoEntry in service.list_cargo():
		if entry.goods_id == goods_id:
			total += entry.amount
	return total


static func _ships(ctx: FlowContext, desk: TradeDeskSpec, buying: bool) -> void:
	var service: EconomyService = ctx.services.economy
	desk.ships.clear()
	for inventory: ShipInventory in service.cargo_ships():
		var ship: Ship = ctx.state.ship(inventory.ship_uid)
		var line: TradeDeskShip = TradeDeskShip.new()
		line.uid = inventory.ship_uid
		line.name = TextRef.ui("ship.name", [inventory.ship_uid])
		line.capacity = ship.cargo_capacity
		line.free = service.free_space(inventory.ship_uid)
		line.slots = inventory.cargo_goods_ids.size()
		var loaded: int = 0
		for index: int in line.slots:
			if inventory.cargo_goods_ids[index] >= 0:
				line.goods.append(
					[inventory.cargo_goods_ids[index], inventory.cargo_amounts[index]]
				)
				loaded += inventory.cargo_amounts[index]
		line.supplies = maxi(0, TradeRules.used_space(inventory) - loaded)
		# EN 29FA5：舱位和空货槽都要有。
		line.enabled = not buying or service.purchase_flags(inventory) == 3
		desk.ships.append(line)
	if desk.find_ship(desk.ship) == null or not desk.find_ship(desk.ship).enabled:
		desk.ship = -1
		for line: TradeDeskShip in desk.ships:
			if line.enabled:
				desk.ship = line.uid
				break
