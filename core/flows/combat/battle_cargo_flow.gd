# #74：复用K09货池提交，取消只丢本地余货，不回滚先前俘获和分配。
class_name BattleCargoFlow
extends RefCounted


static func run(session: BattleSession, pool: ShipCargoPool) -> void:
	if session.services.fleet == null:
		session.warn_once(&"combat.cargo_fleet_unwired")
		return
	while session.owns():
		var options: Array[MenuOption] = []
		for row: FleetShip in SupplyRules.active(session.state):
			options.append(MenuOption.make(row.ship_uid, TextRef.ui("combat.ship", [row.ship_uid])))
		# RC-262：分配菜单加标题（走通用菜单面板，标题由 MenuSpec.title 画）。
		var selected: Choice = await session.choose(
			&"combat.cargo.ship", options, TextRef.ui("battle.hud.spoils.cargo_ship")
		)
		if not session.owns():
			return
		if selected.cancelled:
			# 中文24EF7..24F9C：九WORD相加回绕后判断，不能用无界sum判非零。
			# RC-262（DEC-ORIGINAL-TEXT-FIX 补充）：原版 211“还剩留积载。可以吗？”、219“可以吗？”
			# 改写明剩货会丢弃或已分完；判断条件照原版。
			var empty: bool = IntOps.u16(pool.total()) == 0
			var key: String = "combat.spoils.cargo_done" if empty else "combat.spoils.cargo_left"
			if await session.confirm_ref(TextRef.ui(key)):
				return
			continue
		await allocate(session, pool, selected.value)


static func allocate(session: BattleSession, pool: ShipCargoPool, uid: int) -> void:
	var inventory: ShipInventory = ShipRules.inventory(session.state, uid)
	var ship: Ship = session.state.ship(uid)
	if inventory == null or ship == null:
		return
	if not SupplyRules.active(session.state).has(session.services.fleet.descriptor(uid)):
		return
	while session.owns():
		var aboard: ShipCargoPool = ShipCargoPool.read_inventory(inventory, true)
		var items: Array[ShipCargoAmount] = aboard.items.duplicate()
		for item: ShipCargoAmount in pool.items:
			if aboard.find(item) == null:
				items.append(item)
		var options: Array[MenuOption] = []
		for index: int in items.size():
			options.append(
				MenuOption.make(
					index,
					TextRef.ui("combat.cargo.item", [items[index].kind, items[index].goods_id])
				)
			)
		var choice: Choice = await session.choose(
			&"combat.cargo.item", options, TextRef.ui("battle.hud.spoils.cargo_item")
		)
		if not session.owns() or choice.cancelled:
			return
		if choice.value < 0 or choice.value >= items.size():
			continue
		var item: ShipCargoAmount = items[choice.value]
		var limit: int = pool.limit(aboard, item, ship.cargo_capacity)
		if limit < 0:
			continue
		var quantity: Choice = await session.ctx.ui.input_number(
			TextRef.ui("combat.cargo.quantity"), 0, limit
		)
		if not session.owns():
			return
		if not quantity.cancelled:
			session.services.fleet.assign_cargo_pool(uid, pool, aboard, item, quantity.value)
