# COMMAND:02：选船→报价→确认→资金检查→扣钱→补耐久/舵帆→选船。
# 拒绝/不足回选船；选船取消CANCELLED，先前维修保留；无本地时间推进。
class_name ShipyardRepairFlow
extends RefCounted


static func run(ctx: FlowContext, _port_id: int) -> FlowResult:
	var last_uid: int = -1
	while true:
		var costs: Dictionary = {}
		for row: Dictionary in rows(ctx):
			costs[row["uid"]] = row["repair_cost"]
		# RC-239：回选船时停在刚点的那条船，不跳回第一条。
		var choice: Choice = await ShipyardUi.pick_ship(
			ctx, &"shipyard.repair.ship", -1, costs, last_uid
		)
		if choice.cancelled:
			return FlowResult.make(FlowResult.Kind.CANCELLED)
		last_uid = choice.value
		var desc: FleetShip = ctx.services.fleet.descriptor(choice.value)
		var ship: Ship = ctx.state.ship(choice.value)
		if desc == null or desc.activity != 1 or ship == null:
			continue
		var definition: ShipTypeDef = ctx.data.ship_type(ship.type_id)
		if definition == null:
			continue
		var cost: int = ShipyardRules.repair_cost(desc, definition)
		if cost < 0:
			# TODO(needs-research): 坏档负损耗未定义正常业务；不付负维修费。
			Diagnostics.warn(&"shipyard.negative_repair_pending")
			continue
		if cost == 0:
			await ShipyardUi.message(ctx, 204)
			continue
		if not await _confirm(ctx, cost):
			await ShipyardUi.message(ctx, 206)
			continue
		if not ctx.services.economy.can_pay(cost):
			await ShipyardUi.message(ctx, 207)
			continue
		ctx.services.economy.add_money(-cost, &"shipyard.repair")
		ctx.services.fleet.repair_full(choice.value)
		# 用户 11-26 成交卡铺开：只通知（原版无完工句，卡片是现代化反馈）。
		ctx.events.emit(
			&"shipyard.repaired", {"name": InformationText.ship_name(ship), "money": cost}
		)
		# 英文版此处显示 MESSAGE2.DAT 第 47 条（合并号 1047）；中文 MAIN.EXE 扣钱补耐久后
		# 只在 0x3122B 刷新、0x31230 直接回选船，不显示完工提示，照中文原版不显示。
	return FlowResult.make()


## A3 修理表（只读）：选船菜单里每条船（活动船）的耐久、水手、已用舱位与修理费；修理费 0 即“完好”（204 句），
## 负数是坏档（流程里跳过，不收费）。与 run 选船后同一算式。
static func rows(ctx: FlowContext) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for desc: FleetShip in SupplyRules.active(ctx.state):
		var ship: Ship = ctx.state.ship(desc.ship_uid)
		var definition: ShipTypeDef = ctx.data.ship_type(ship.type_id) if ship != null else null
		if definition == null:
			continue
		var inventory: ShipInventory = ShipRules.inventory(ctx.state, desc.ship_uid)
		result.append(
			{
				"uid": desc.ship_uid,
				"type_id": ship.type_id,
				"durability": desc.durability,
				"max_durability": desc.max_durability,
				"crew": desc.crew,
				"used_space": TradeRules.used_space(inventory) if inventory != null else 0,
				"repair_cost": ShipyardRules.repair_cost(desc, definition)
			}
		)
	return result


static func _confirm(ctx: FlowContext, cost: int) -> bool:
	var card: ConfirmCardSpec = ConfirmCardSpec.quote(ctx.services.economy, "repair", cost)
	return await ShipyardUi.confirm(ctx, 205, [cost], null, card)
