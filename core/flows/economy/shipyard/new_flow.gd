# 返回映射：型号取消→CANCELLED；原报价0拒绝/1已付款→失败/OK(uid)。改舱raw0取消仍写工期并OK，不回滚订单。
# COMMAND:00：既有订单先交付；无订单先工业/首型安全门→储备槽→型号→材质→报价/付款/命名→pending→改舱→计时。
# 材质取消回船型选择（DEC-SHIPYARD-MATERIAL-BACK）、设计否重选；改舱取消保留付款和默认船，仍提交订单天数。交付前不任命船长。
class_name ShipyardNewFlow
extends RefCounted

## RC-106：船体材质名取原版 hull_materials 表（中文 MAIN 0x3D644..0x3D65F，调用 106149），
## 材质号 0..5 为柚木、杉木、山毛榉、橡木、铜皮、铁皮（material_count 最多 6）；原先显示占位“材料选项N”。
const HULL_MATERIALS: Array[int] = [0x3d644, 0x3d649, 0x3d64e, 0x3d655, 0x3d65a, 0x3d65f]


## A3 选材卡（只读）：本港这型船可选的各材料，报价、造好后的耐久与工期，与 _material 下单时同一套算式。
static func material_quotes(ctx: FlowContext, port_id: int, type_id: int) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var port: PortState = ctx.state.port(port_id)
	var definition: ShipTypeDef = ctx.data.ship_type(type_id)
	if port == null or definition == null:
		return rows
	var mean: int = ShipyardRules.market_mean(port)
	var days: int = ShipyardRules.build_days(definition.base_durability, port.industry)
	for index: int in ShipyardRules.material_count(type_id, port.industry):
		rows.append(
			{
				"material": index,
				"name": material_name(index),
				"price": ShipyardRules.quote(definition.base_price_units, index, mean, true),
				"durability": ShipyardRules.durability(definition.base_durability, index),
				"build_days": days
			}
		)
	return rows


static func material_name(index: int) -> TextRef:
	if index < 0 or index >= HULL_MATERIALS.size():
		return TextRef.ui("modern.goods_unavailable")
	return TextRef.of(StringName("dos-zh:MAIN.EXE:byte:%08X" % HULL_MATERIALS[index]))


static func run(ctx: FlowContext, port_id: int) -> FlowResult:
	var port: PortState = ctx.state.port(port_id)
	if port.order_days != 255:
		return await ShipyardDeliveryFlow.run(ctx, port_id)
	# PR61评审：31D34..31D65工业门先于31D66空槽；首FF是现代安全适配。
	var models: Array[int] = ctx.data.build_models(port.id, port.ship_stock_selector)
	if (
		models.is_empty()
		or models[0] == 255
		or ctx.data.ship_type(models[0]) == null
		or ctx.data.ship_type(models[0]).industry_requirement_factor * 10 > port.industry
	):
		await ShipyardUi.message(ctx, 251)
		return FlowResult.make()
	var gate: ShipyardPurchaseGate = await ShipyardPurchaseGate.reserve(ctx)
	if gate.slot < 0:
		return FlowResult.make(FlowResult.Kind.CANCELLED)
	var types: Array[int] = []
	var stock_nos: Array[int] = []
	for identifier: int in models:
		if (
			identifier != 255
			and ctx.data.ship_type(identifier).industry_requirement_factor * 10 <= port.industry
		):
			types.append(identifier)
			stock_nos.append(0)
	var page: int = 0
	while true:
		# RC-156：单件画面翻页取代选单 0x8F、面板 30130、介绍与 253 确认（中文 30DE8..30E38）。
		page = await ShipyardUi.browse(ctx, types, stock_nos, port_id, true, page)
		if page < 0:
			return FlowResult.make(FlowResult.Kind.CANCELLED)
		# DEC-SHIPYARD-MATERIAL-BACK：选材页取消回到单件画面。
		var bought: FlowResult = await _material(ctx, port, gate, types[page])
		if bought != null:
			return bought
	return FlowResult.make()


## 返回 null 表示玩家从选材页返回，调用方回到船型选择。
static func _material(
	ctx: FlowContext, port: PortState, gate: ShipyardPurchaseGate, type_id: int
) -> FlowResult:
	var definition: ShipTypeDef = ctx.data.ship_type(type_id)
	var materials: Array[MenuOption] = []
	for index: int in ShipyardRules.material_count(type_id, port.industry):
		materials.append(MenuOption.make(index, material_name(index)))
	var menu: MaterialPickSpec = _material_menu(ctx, port, definition, materials)
	# DEC-SHIPYARD-MATERIAL-BACK（产品差异，RC-152，用户选 B）：原版材质菜单取消原地重选
	# （contracts.json new-order：material cancel repeats material），确认船型后退不出来。
	# 现改为返回键、取消键都回到船型选择；付款前没写任何船、人物、现金、订单，丢掉这次预留即释放船位。
	# 木材确认答“否”仍回选材页，与原版一致。
	while true:
		var material: Choice = await ctx.ui.choose(menu)
		if material.cancelled:
			return null
		if material.value < 0 or material.value >= materials.size():
			continue
		menu.initial_focus = material.value
		var quote: int = ShipyardRules.quote(
			definition.base_price_units, material.value, ShipyardRules.market_mean(port), true
		)
		var card: ConfirmCardSpec = ConfirmCardSpec.quote(ctx.services.economy, "build", quote)
		if not await ShipyardUi.confirm(ctx, 260, [type_id, material.value, quote], null, card):
			continue
		var uid: int = await ShipyardUsedFlow.purchase(ctx, gate, type_id, quote, port.id, true)
		if uid < 0:
			var failed: FlowResult = FlowResult.make(FlowResult.Kind.CANCELLED)
			failed.data["shipyard_expelled"] = not ctx.services.economy.can_enter_shipyard()
			return failed
		ctx.services.fleet.prepare_ship(
			uid,
			material.value,
			ShipyardRules.durability(definition.base_durability, material.value),
			port.id
		)
		await ShipyardCapacityFlow.configure(ctx, uid, false)
		var days: int = ShipyardRules.build_days(definition.base_durability, port.industry)
		ctx.services.economy.set_order_days(port.id, days)
		# RC-107：中文 31CF1..31D04 写入订单天数（港口记录 +23h）后以该天数发 MESSAGE262“造船完毕还需%d天。”
		await ShipyardUi.message(ctx, 262, [port.order_days])
		return FlowResult.make(FlowResult.Kind.OK, uid)
	return FlowResult.make()


## 定稿帧 11 选材一屏的展示数据：船型、载货、船员范围、炮门，各材料报价与耐久（同 material_quotes）。
static func _material_menu(
	ctx: FlowContext, port: PortState, definition: ShipTypeDef, materials: Array[MenuOption]
) -> MaterialPickSpec:
	var menu: MaterialPickSpec = MaterialPickSpec.make_materials(
		materials, TextRef.ui("facility.shipyard.new_ship")
	)
	menu.ship_type = definition.id
	menu.ship_name = TextRef.of(StringName(definition.name_text_id))
	menu.cargo = definition.capacity
	menu.crew_min = definition.min_crew
	menu.crew_max = definition.max_crew_count()
	menu.cannons = definition.cannon_slots
	for row: Dictionary in material_quotes(ctx, port.id, definition.id):
		var price: int = row["price"]
		var durability: int = row["durability"]
		menu.prices.append(price)
		menu.durabilities.append(durability)
	return menu
