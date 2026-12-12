# 返回映射：原库存-1→CANCELLED，报价0拒绝→CANCELLED/原因，报价1并建船→OK(uid)；命名取消重问。
# COMMAND:01：选目标→选库存原槽→确认→报价→现金提交→替换/命名→船长→清库存。
# 名称取消必须重试，不退钱；后续配货取消保留新船。旧实例保留，不调用release。
class_name ShipyardUsedFlow
extends RefCounted


static func run(ctx: FlowContext, port_id: int) -> FlowResult:
	var stock: UsedShipStock = ctx.services.fleet.visit_shipyard(port_id)
	if stock == null:
		return FlowResult.make(FlowResult.Kind.CANCELLED)
	var gate: ShipyardPurchaseGate = await ShipyardPurchaseGate.current(ctx)
	if gate.slot < 0:
		return FlowResult.make(FlowResult.Kind.CANCELLED)
	var types: Array[int] = []
	var slots: Array[int] = []
	var stock_nos: Array[int] = []
	for index: int in stock.ship_type_ids.size():
		if (
			stock.ship_type_ids[index] >= 0
			and ctx.data.ship_type(stock.ship_type_ids[index]) != null
		):
			types.append(stock.ship_type_ids[index])
			slots.append(index)
			stock_nos.append(index + 1)
	if types.is_empty():
		return FlowResult.make()
	# RC-156：单件画面翻页取代选单 0x8E、面板 30130、介绍与 193 确认（中文 310AC..310F8）。
	var page: int = await ShipyardUi.browse(ctx, types, stock_nos, port_id, false)
	if page < 0:
		return FlowResult.make(FlowResult.Kind.CANCELLED)
	var type_id: int = types[page]
	var definition: ShipTypeDef = ctx.data.ship_type(type_id)
	var price: int = ShipyardRules.quote(
		definition.base_price_units, 0, ShipyardRules.market_mean(ctx.state.port(port_id)), false
	)
	var cash: int = IntOps.s32(ctx.services.economy.get_money())
	var uid: int = await purchase(ctx, gate, type_id, price, port_id)
	if uid < 0:
		var failed: FlowResult = FlowResult.make(FlowResult.Kind.CANCELLED)
		failed.data["shipyard_expelled"] = not ctx.services.economy.can_enter_shipyard()
		return failed
	ctx.services.fleet.prepare_ship(
		uid, definition.template_material, ShipyardRules.used_durability(definition.base_durability)
	)
	ctx.services.fleet.assign_post(gate.captain_id, Person.Post.CAPTAIN, uid)
	ctx.services.fleet.consume_shipyard_stock(stock, slots[page])
	# 用户 11-26 成交卡铺开：命名、搬货、任命船长都结束后才通知；金额按实付（含旧船折价）。
	ShipyardDeals.acquired(
		ctx, uid, type_id, cash - IntOps.s32(ctx.services.economy.get_money()), true
	)
	return FlowResult.make(FlowResult.Kind.OK, uid)


static func purchase(
	ctx: FlowContext,
	gate: ShipyardPurchaseGate,
	type_id: int,
	price: int,
	port_id: int,
	new_ship: bool = false
) -> int:
	# DEC-DEFECTS：实例全满先拒绝，不再复现原版覆盖实例0，也不扣无交付能力的钱。
	if ShipRules.free_instance(ctx.state) < 0:
		Diagnostics.warn(&"shipyard.instance_capacity_rejected")
		return -1
	var credit: int = ShipyardUi.credit_for(ctx, gate.old_uid, port_id) if gate.old_uid >= 0 else 0
	var name: TextRef = TextRef.of(StringName(ctx.data.ship_type(type_id).name_text_id))
	# A3 船-05（定稿帧 23、24）：议价卡写船图、船型与“新造　交期 N 天”或“中古”，开价卡写旧船折价。
	var definition_now: ShipTypeDef = ctx.data.ship_type(type_id)
	var sub: TextRef = TextRef.ui("shipyard.deal.used")
	if new_ship and definition_now != null:
		var days: int = ShipyardRules.build_days(
			definition_now.base_durability, ctx.state.port(port_id).industry
		)
		sub = TextRef.ui("shipyard.deal.new", [days])
	var deal: Dictionary = {"type_id": type_id, "sub": sub, "old_uid": gate.old_uid}
	var quote: FlowResult = await ShipyardUi.negotiate(ctx, price, credit, new_ship, name, deal)
	if quote.kind != FlowResult.Kind.OK:
		return -1
	ctx.services.economy.add_money(credit - quote.value, &"shipyard.purchase")
	var pool: ShipCargoPool = ctx.services.fleet.extract_cargo(gate.old_uid)
	var uid: int = ctx.services.fleet.acquire_ship_at(type_id, gate.slot, gate.old_uid >= 0)
	if uid < 0:
		Diagnostics.error(&"shipyard.allocation_after_payment_failed")
		return -1
	# 中文300A7强制命名循环；DEC-SHIP-NAME-DEFAULT：输入框预填船型名，可直接确认。
	# 用户 11-13 定（RC-305 跟进）：有预填名时“返回”（含右键、Esc）也沿用预填名进入下一步，不再问一次。
	var definition: ShipTypeDef = ctx.data.ship_type(type_id)
	var initial: TextRef = (
		TextRef.of(StringName(definition.template_name_text_id))
		if definition != null and not definition.template_name_text_id.is_empty()
		else null
	)
	while true:
		var renamed: FlowResult = await RenameShipFlow.new().run(
			ctx, ctx.services.fleet, uid, initial
		)
		if renamed.kind == FlowResult.Kind.OK:
			break
		if initial != null and renamed.kind == FlowResult.Kind.CANCELLED:
			break
	await ShipCargoAllocateFlow.run(ctx, pool)
	return uid
