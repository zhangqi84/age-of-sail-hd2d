# 返回映射：原菜单FF→CANCELLED，子类型取消回选船、选船取消回菜单；改舱raw1才收费，raw0不收费。
# COMMAND:04：改造菜单→子流程→改造菜单；每次子命令稀有货随机只抽一次。
# 选船/类型取消逐层返回；购买已提交的钱/炮/像/名字保留，不整体回滚。
class_name ShipyardRemodelFlow
extends RefCounted


static func run(ctx: FlowContext, port_id: int) -> FlowResult:
	var options: Array[MenuOption] = []
	for index: int in 4:
		options.append(MenuOption.make(index, TextRef.ui("shipyard.remodel", [index])))
	var cursor: MenuSpec.Cursor = MenuSpec.Cursor.new()
	while true:
		var choice: Choice = await cursor.choose(ctx, MenuSpec.make(&"shipyard.remodel", options))
		if choice.cancelled:
			return FlowResult.make(FlowResult.Kind.CANCELLED)
		match choice.value:
			0:
				await _figurehead(ctx, port_id)
			1:
				await _guns(ctx, port_id)
			2, 3:
				await _simple(ctx, choice.value)
	return FlowResult.make()


static func _simple(ctx: FlowContext, action: int) -> void:
	var cursor: MenuSpec.Cursor = MenuSpec.Cursor.new()
	while true:
		var choice: Choice = await ShipyardUi.pick_ship(
			ctx, &"shipyard.remodel.ship", -1, {}, -1, cursor
		)
		if choice.cancelled:
			return
		if action == 2:
			await ShipyardCapacityFlow.configure(ctx, choice.value, true)
		else:
			# 中文3181F取消恢复旧名；DEC-SHIP-NAME-DEFAULT：输入框预填当前船名。
			await RenameShipFlow.new().run(
				ctx, ctx.services.fleet, choice.value, _current_name(ctx.state.ship(choice.value))
			)


static func _current_name(ship: Ship) -> TextRef:
	return RenameShipFlow.current_name(ship)


static func _guns(ctx: FlowContext, port_id: int) -> void:
	var count: int = ShipyardRules.gun_count(
		ctx.state.port(port_id), ctx.services.economy.hero().luck, ctx.rng.main
	)
	var prices: Dictionary[int, int] = {}
	for kind: int in count:
		prices[kind + 1] = ShipyardRules.GUN_PRICES[kind]
	var cursor: MenuSpec.Cursor = MenuSpec.Cursor.new()
	while true:
		var choice: Choice = await ShipyardUi.pick_ship(
			ctx, &"shipyard.remodel.ship", -1, {}, -1, cursor
		)
		if choice.cancelled:
			return
		var ship: Ship = ctx.state.ship(choice.value)
		if ship == null:
			continue
		if ship.cannon_capacity == 0:
			await ShipyardUi.message(ctx, 1021)
			continue
		await EquipFlow.new().run(ctx, ctx.services.fleet, choice.value, prices)


static func _figurehead(ctx: FlowContext, port_id: int) -> void:
	var count: int = ShipyardRules.figurehead_count(
		ctx.state.port(port_id), ctx.services.economy.hero().luck, ctx.rng.main
	)
	var options: Array[MenuOption] = []
	for kind: int in range(1, count + 1):
		# FLEET-14：原版中文船首像名（MAIN 0x3D665 起），不用现代“船首像类型N”。
		var label: TextRef = TextRef.ui("shipyard.figurehead", [kind])
		if kind <= InformationText.FIGUREHEAD_NAMES.size():
			label = InformationText.main(InformationText.FIGUREHEAD_NAMES[kind - 1])
		options.append(MenuOption.make(kind, label))
	var cursor: MenuSpec.Cursor = MenuSpec.Cursor.new()
	while true:
		var choice: Choice = await ShipyardUi.pick_ship(
			ctx, &"shipyard.remodel.ship", -1, {}, -1, cursor
		)
		if choice.cancelled:
			return
		await _figurehead_types(ctx, choice.value, options, count)


## A3 船-13（定稿帧 25、26）：船首像名单＋详情卡（图、名字、价格），工匠在对白框问“装哪个船首像？”；
## 选定出购买确认卡“给××装上××？”（价格、付后现金）。价格、扣款、钱不够照原版；经典皮肤退回文字菜单。
static func _figurehead_types(
	ctx: FlowContext, uid: int, options: Array[MenuOption], count: int
) -> void:
	var cursor: MenuSpec.Cursor = MenuSpec.Cursor.new()
	while true:
		var installed: int = _installed_figurehead(ctx, uid)
		await ctx.ui.append_text(TextRef.ui("shipyard.figurehead.ask"))
		var choice: Choice = await cursor.choose(ctx, _figurehead_list(options, installed))
		if choice.cancelled:
			return
		if choice.value < 1 or choice.value > count or choice.value == installed:
			continue
		var price: int = _figurehead_price(choice.value)
		var answer: Choice = await ctx.ui.confirm(
			TextRef.ui("shipyard.figurehead_price", [price]),
			_figurehead_card(ctx, uid, options, choice.value, price)
		)
		if answer.cancelled or answer.value != 1:
			continue
		if not ctx.services.economy.can_pay(price):
			await ShipyardUi.message(ctx, 239)
			continue
		ctx.services.economy.add_money(-price, &"shipyard.figurehead")
		ctx.services.fleet.set_figurehead(uid, choice.value)
		# 用户 11-26 成交卡铺开：只通知。
		(
			ctx
			. events
			. emit(
				&"shipyard.figurehead_fitted",
				{
					"name": InformationText.ship_name(ctx.state.ship(uid)),
					"label": options[choice.value - 1].label,
					"figurehead": choice.value - 1,
					"money": price,
				}
			)
		)


static func _figurehead_price(kind: int) -> int:
	return IntOps.u16(500 * kind * kind)


## DEC-FIGUREHEAD-OWNED（RC-110）：这艘船已装的那一款行尾写“已装备”、灰显不可选；价格与扣款照原版。
## 行字段：value 行尾金额或“已装备”，figurehead 图序号（种类 − 1），price 详情卡价格。
static func _figurehead_list(options: Array[MenuOption], installed: int) -> PickListSpec:
	var entries: Array[MenuOption] = []
	var rows: Array[Dictionary] = []
	for option: MenuOption in options:
		var owned: bool = option.value == installed
		entries.append(MenuOption.make(option.value, option.label, not owned))
		var price: int = _figurehead_price(option.value)
		(
			rows
			. append(
				{
					"value":
					(
						TextRef.ui("shipyard.figurehead.installed")
						if owned
						else TextRef.ui("trade.coins", [price])
					),
					"muted": owned,
					"figurehead": option.value - 1,
					"price": price,
				}
			)
		)
	# 详情卡种类键与 game 侧 FigureheadCard.DETAIL 同值。
	var spec: PickListSpec = PickListSpec.make_pick(&"shipyard.figurehead", entries, &"figurehead")
	spec.rows = rows
	# 定稿帧 26：选定后名单留在购买确认卡下面（详情卡收起）。
	spec.hold_after_pick = true
	return spec


## 购买确认卡（定稿帧 26）：问句作标题，细线下“价格　×× 金币”与“付后现金”。
static func _figurehead_card(
	ctx: FlowContext, uid: int, options: Array[MenuOption], kind: int, price: int
) -> ConfirmCardSpec:
	var label: TextRef = TextRef.ui("shipyard.figurehead", [kind])
	for option: MenuOption in options:
		if option.value == kind:
			label = option.label
	var ship: Variant = InformationText.listed_ship_name(ctx.state, ctx.state.ship(uid))
	return ConfirmCardSpec.purchase(
		TextRef.ui("shipyard.figurehead.confirm", [ship, label]),
		TextRef.ui("shipyard.detail_price"),
		price,
		ctx.services.economy.get_money()
	)


static func _installed_figurehead(ctx: FlowContext, uid: int) -> int:
	var inventory: ShipInventory = ShipRules.inventory(ctx.state, uid)
	return inventory.figurehead if inventory != null else 0
