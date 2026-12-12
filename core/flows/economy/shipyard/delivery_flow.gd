# 返回映射：拒领/交换取消→CANCELLED并保留pending/timer0；成功→OK(uid)，逐步激活/计时FF/搬货，不整体回滚。
# MOD07 B04/B06/B07：确认→资格→激活/计时FF→交换压紧→搬货/旧船半价释放。
# DEC-DEFECTS按UID追踪旧船，修复原saved-slot压紧失效；拒绝保留pending和timer0。
class_name ShipyardDeliveryFlow
extends RefCounted


## A3 船-01：本港订的船已造好、可以领取（订单天数为 0，同 run 进交付确认的条件）。只读。
static func ready(ctx: FlowContext, port_id: int) -> bool:
	var port: PortState = ctx.state.port(port_id)
	return port != null and port.order_days == 0


static func run(ctx: FlowContext, port_id: int) -> FlowResult:
	var port: PortState = ctx.state.port(port_id)
	if port.order_days > 0:
		await ShipyardUi.message(ctx, 261, [port.order_days])
		return FlowResult.make()
	var pending: FleetShip = null
	var pending_slot: int = -1
	for slot: int in ShipRules.INSTANCE_CAPACITY:
		var row: FleetShip = ShipSlotRules.at_slot(ctx.state, slot)
		if row != null and row.activity == 2:
			var inventory: ShipInventory = ShipRules.inventory(ctx.state, row.ship_uid)
			if inventory != null and inventory.delivery_port_id == port_id:
				pending = row
				pending_slot = slot
				break
	if pending == null:
		# TODO(needs-research): timer0无匹配pending的坏档，不虚构船也不清订单。
		Diagnostics.warn(&"shipyard.pending_order_missing")
		return FlowResult.make(FlowResult.Kind.CANCELLED)
	# A3 船-09：交付确认用羊皮纸问句卡（同码-03 那套），作答仍是是／否。
	var asked: TextRef = TextRef.ui("shipyard.finished", [pending.ship_uid])
	var finished: Choice = await ctx.ui.confirm(asked, ConfirmCardSpec.question(asked))
	if finished.value != 1:
		await ShipyardUi.message(ctx, 265)
		return FlowResult.make(FlowResult.Kind.CANCELLED)
	var gate: ShipyardPurchaseGate = await ShipyardPurchaseGate.current(ctx)
	if gate.slot < 0:
		return FlowResult.make(FlowResult.Kind.CANCELLED)
	var uid: int = pending.ship_uid
	var cash: int = IntOps.s32(ctx.services.economy.get_money())
	ctx.services.fleet.activate_order(uid)
	ctx.services.economy.set_order_days(port_id, 255)
	ctx.services.fleet.swap_slots(pending_slot, gate.slot)
	ctx.services.fleet.assign_post(gate.captain_id, Person.Post.CAPTAIN, uid)
	ctx.services.fleet.compact_slots()
	if gate.old_uid >= 0:
		var pool: ShipCargoPool = ctx.services.fleet.transfer_for_delivery(gate.old_uid, uid)
		var credit: int = ShipyardUi.credit_for(ctx, gate.old_uid, port_id)
		var money: int = ctx.services.economy.get_money()
		ctx.services.economy.add_money(
			mini(600000000, IntOps.s32(money) + credit) - money, &"shipyard.delivery_trade"
		)
		ctx.services.fleet.release_ship(gate.old_uid)
		ctx.services.fleet.assign_post(gate.captain_id, Person.Post.CAPTAIN, uid)
		await ShipCargoAllocateFlow.run(ctx, pool)
	# 用户 11-26 成交卡铺开：领船（含搬货）结束后通知；旧船折价所得记为负的实付。
	var ship: Ship = ctx.state.ship(uid)
	ShipyardDeals.acquired(
		ctx,
		uid,
		ship.type_id if ship != null else -1,
		cash - IntOps.s32(ctx.services.economy.get_money()),
		false
	)
	return FlowResult.make(FlowResult.Kind.OK, uid)
