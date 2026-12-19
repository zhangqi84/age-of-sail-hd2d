# #74 中文15338..15549、15749；只读敌主队，先池再配额，不回滚已提交的奖励。
class_name LootFlow
extends RefCounted


static func build_pool(
	session: BattleSession, side: BattleSide, selected: Array[BattleUnit]
) -> ShipCargoPool:
	var pool: ShipCargoPool = ShipCargoPool.new()
	if selected.is_empty():
		return pool
	var fleet: Fleet = session.state.fleet(side.fleet_uid)
	if fleet == null or not session.services.world is WorldService:
		session.warn_once(&"combat.loot_world_unwired")
		return pool
	var capacity: int = 0
	for unit: BattleUnit in selected:
		var ship: Ship = session.state.ship(unit.ship_uid)
		if ship == null:
			session.warn_once(&"combat.loot_ship_missing")
			return pool
		capacity = IntOps.u16(capacity + ship.cargo_capacity)
	var goods: int = fleet.goods_id
	var total: int = 0
	if goods >= 0:
		total = LootRules.goods_total(
			fleet.goods_amount, selected.size(), LootRules.total_survivors(side)
		)
	else:
		# 中文15406先R2，1才进类别门；1543E的R10=0才是稀有。
		var create: int = session.ctx.rng.main.roll(2, &"combat.loot.generate")
		if create == 1 and BattleFleetRoles.merchant(fleet.slot):
			var rare: bool = session.ctx.rng.main.roll(10, &"combat.loot.rare") == 0
			var original: int = (
				session.ctx.rng.main.roll(7 if rare else 6, &"combat.loot.goods")
				+ (26 if rare else 10)
			)
			goods = session.ctx.data.id_of(StringName("original:goods:%d" % original))
			if goods < 0:
				session.warn_once(&"combat.loot_original_goods_missing")
				return pool
			total = IntOps.s16(capacity)
			if rare:
				total = IntOps.div_trunc(total, 4)
			total = IntOps.div_trunc(total, 5)
	if not (session.services.world as WorldService).commit_battle_fleet(
		fleet.uid, {"goods_id": goods, "goods_amount": IntOps.s16(total)}
	):
		session.warn_once(&"combat.loot_goods_rejected")
		return pool
	var share: int = LootRules.goods_each(total, selected.size())
	for unit: BattleUnit in selected:
		var ship: Ship = session.state.ship(unit.ship_uid)
		var free: int = IntOps.u16(ship.cargo_capacity - unit.ammunition - share)
		add(
			pool,
			&"water",
			-1,
			LootRules.supply(free, 30 + session.ctx.rng.main.roll(5, &"combat.loot.water"))
		)
		add(
			pool,
			&"food",
			-1,
			LootRules.supply(free, 30 + session.ctx.rng.main.roll(5, &"combat.loot.food"))
		)
		add(
			pool,
			&"materials",
			-1,
			LootRules.supply(free, 2 + session.ctx.rng.main.roll(2, &"combat.loot.materials"))
		)
		add(pool, &"ammunition", -1, unit.ammunition)
		if goods >= 0:
			add(pool, &"goods", goods, share)
	return pool


static func add(pool: ShipCargoPool, kind: StringName, goods: int, amount: int) -> void:
	var value: ShipCargoAmount = ShipCargoAmount.new(kind, goods, 0)
	var old: ShipCargoAmount = pool.find(value)
	if old == null:
		pool.items.append(value)
		old = value
	old.amount = IntOps.u16(old.amount + amount)


static func run(session: BattleSession) -> void:
	var side: BattleSide = DiplomacyFlow.opponent(session)
	var fleet: Fleet = session.state.fleet(side.fleet_uid)
	if fleet == null or side.units.is_empty():
		return
	if session.services.economy == null:
		session.warn_once(&"combat.loot_economy_unwired")
		return
	var prize: TextRef = null
	if (side.units[0].role & 0x80) == 0 and not fleet.item_ids.is_empty():
		var item: int = fleet.item_ids[0]
		if item >= 0 and session.services.economy.add_battle_item(item):
			session.ctx.events.emit(&"combat.loot", {"item_id": item, "money": 0})
			if not session.owns():
				return
			var definition: ItemDef = session.ctx.data.item(item)
			if definition != null and not definition.name_text_id.is_empty():
				prize = definition.name
	var money: int = LootRules.gold(fleet.money_hundreds)
	session.services.economy.add_money(money, &"combat.loot")
	session.ctx.events.emit(&"combat.loot", {"item_id": -1, "money": money})
	var selected: Array[BattleUnit] = LootRules.candidates(side, session.battle.viewport)
	# RC-262：HD 皮肤用战利品清单，金币写在总览上，不再单独提示一句。
	var desk: bool = (
		session.ctx.ui.loot_desk() and not selected.is_empty() and session.services.fleet != null
	)
	if not session.owns():
		return
	# RCW-0283：道具与金币合报一次，未入袋或缺名时只报金币。无道具沿用 560 消息契约。
	if not desk:
		var reward: TextRef = (
			CombatText.message(560, [money])
			if prize == null
			else TextRef.ui("combat.loot.reward", [money, prize])
		)
		if not await session.message(reward):
			return
	if selected.is_empty():
		return
	if session.services.fleet == null:
		session.warn_once(&"combat.loot_fleet_unwired")
		return
	var pool: ShipCargoPool = build_pool(session, side, selected)
	if not session.owns():
		return
	session.battle.spoils = true
	if desk:
		await LootDeskFlow.run(session, money, selected, pool, prize)
		return
	await CaptureFlow.run(session, selected)
	for note: TextRef in session.capture_notes:
		if not session.owns():
			return
		session.battle.log.append(note)
		session.ctx.events.emit(&"combat.log", {"text": note})
	if session.owns() and IntOps.u16(pool.total()) != 0:
		await BattleCargoFlow.run(session, pool)
