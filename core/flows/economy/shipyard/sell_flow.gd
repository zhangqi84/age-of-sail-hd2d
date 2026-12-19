# 返回映射：原选船-1→CANCELLED（可已成交），确认否回选船；无可售船→OK，取消不撤销先前成交。
# COMMAND:03：选船→船确认→主角旗舰替换确认→物资/人数确认→半价确认→提交。A3 船-11（用户 11-21 批）：
# 五次确认并成一张清单卡（sell_card），旗舰先选新旗舰；任一取消回选船且不提交；确认后改船长/加钱/释放，
# 不自动搬货或退水夫钱（货物与水手随船没了）。
class_name ShipyardSellFlow
extends RefCounted


static func run(ctx: FlowContext, port_id: int) -> FlowResult:
	# 主导 11-26：成交卡不压在含已卖船的旧名单上。还能再卖时与刷新过的选船名单同一帧发；
	# 只剩一艘时 208 句不收起旧名单，先说完 208、回到造船厂菜单再发。
	var sold: Dictionary = {}
	var cursor: MenuSpec.Cursor = MenuSpec.Cursor.new()
	while true:
		var active: Array[FleetShip] = SupplyRules.active(ctx.state)
		if active.size() <= 1:
			if active.size() == 1:
				await ShipyardUi.message(ctx, 208)
			_announce(ctx, sold)
			return FlowResult.make()
		_announce(ctx, sold)
		var prices: Dictionary = {}
		for desc: FleetShip in active:
			prices[desc.ship_uid] = ShipyardUi.credit_for(ctx, desc.ship_uid, port_id)
		var choice: Choice = await ShipyardUi.pick_ship(
			ctx, &"shipyard.sell.ship", -1, prices, -1, cursor
		)
		if choice.cancelled:
			return FlowResult.make(FlowResult.Kind.CANCELLED)
		sold = await _sell_one(ctx, choice.value, port_id)
	return FlowResult.make()


## 发上一笔卖船的成交通知（只通知）；没有成交时不发。
static func _announce(ctx: FlowContext, sold: Dictionary) -> void:
	if not sold.is_empty():
		ctx.events.emit(&"shipyard.ship_sold", sold.duplicate())
		sold.clear()


## A3 卖船清单卡（只读）：与 _sell_one 同一组判定——是否主角的船（209 要先换旗舰）、有无货（211）、
## 有无水手（212）、收购价（213，ShipyardUi.credit_for）与卖后现金。卖船不进货物分配，货与水手随船没了。
static func preview(ctx: FlowContext, uid: int, port_id: int) -> Dictionary:
	var desc: FleetShip = ctx.services.fleet.descriptor(uid)
	var inventory: ShipInventory = ctx.services.economy.inventory_for(uid)
	if desc == null or desc.activity != 1 or inventory == null:
		return {"valid": false}
	var price: int = ShipyardUi.credit_for(ctx, uid, port_id)
	return {
		"valid": true,
		"is_hero_ship": inventory.captain_id == ctx.state.player.hero_id,
		"used_space": TradeRules.used_space(inventory),
		"crew": desc.crew,
		"price": price,
		"cash_after": IntOps.s32(ctx.services.economy.get_money()) + price
	}


## 成交时返回卖船通知的内容（船名在释放前取），没成交返回空。
static func _sell_one(ctx: FlowContext, uid: int, port_id: int) -> Dictionary:
	var desc: FleetShip = ctx.services.fleet.descriptor(uid)
	var inventory: ShipInventory = ctx.services.economy.inventory_for(uid)
	if desc == null or desc.activity != 1 or inventory == null:
		return {}
	var hero_ship: bool = inventory.captain_id == ctx.state.player.hero_id
	var replacement: int = -1
	if hero_ship:
		# A3 船-11（定稿帧 22，用户 11-21 批）：卖的是旗舰时，确认前先选新旗舰；取消回选船。
		var choice: Choice = await ShipyardUi.pick_ship(ctx, &"shipyard.sell.flagship", uid)
		if choice.cancelled:
			return {}
		replacement = choice.value
	var price: int = ShipyardUi.credit_for(ctx, uid, port_id)
	var card: ConfirmCardSpec = sell_card(ctx, uid, price, replacement)
	if not await ShipyardUi.confirm(ctx, 213, [price], null, card):
		return {}
	if replacement >= 0:
		if not ctx.services.fleet.assign_post(
			ctx.state.player.hero_id, Person.Post.CAPTAIN, replacement
		):
			return {}
	var current: int = ctx.services.economy.get_money()
	var gained: int = mini(600000000, IntOps.s32(current) + price) - current
	ctx.services.economy.add_money(gained, &"shipyard.sell")
	# 用户 11-26 成交卡铺开：船名在释放前取，通知由 run 在下一个画面建好时发。
	var ship: Ship = ctx.state.ship(uid)
	var sold: Dictionary = {
		"name": InformationText.ship_name(ship), "type_id": ship.type_id, "money": gained
	}
	ctx.services.fleet.release_ship(uid)
	return sold


## A3 船-11 卖船清单确认卡（定稿帧 22）：原版 201、209、211、212、213 五次连续确认并成一张卡——
## 标题“卖掉××号？”，后果行（旗舰、货物、水手，各按原版判定出现），底部收购价，是／否。
## 只是界面合并：判定与原版相同，任一项答否都不成交；成交后的提交顺序不变（换旗舰→加钱→释放船）。
## replacement：卖旗舰时刚选的新旗舰（旗舰行写“改由××担任旗舰”）。
static func sell_card(
	ctx: FlowContext, uid: int, price: int, replacement: int = -1
) -> ConfirmCardSpec:
	var desc: FleetShip = ctx.services.fleet.descriptor(uid)
	var inventory: ShipInventory = ctx.services.economy.inventory_for(uid)
	var rows: Array[Dictionary] = []
	if inventory != null and inventory.captain_id == ctx.state.player.hero_id:
		rows.append(
			ConfirmCardSpec.check(
				ConfirmCardSpec.MARK_FAIL,
				TextRef.ui("shipyard.sell.flagship", [TextRef.ui("fleet.ship", [replacement])])
			)
		)
	var used: int = TradeRules.used_space(inventory) if inventory != null else 0
	if used != 0:
		rows.append(
			ConfirmCardSpec.check(
				ConfirmCardSpec.MARK_FAIL, TextRef.ui("shipyard.sell.cargo", [used])
			)
		)
	if desc != null and desc.crew != 0:
		rows.append(
			ConfirmCardSpec.check(
				ConfirmCardSpec.MARK_FAIL, TextRef.ui("shipyard.sell.crew", [desc.crew])
			)
		)
	var card: ConfirmCardSpec = ConfirmCardSpec.checklist(
		TextRef.ui("shipyard.sell.title", [TextRef.ui("fleet.ship", [uid])]), rows, null
	)
	card.caption = TextRef.ui("shipyard.sell.price")
	card.amount = price
	return card
