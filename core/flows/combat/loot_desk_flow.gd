# RC-262 战利品清单流程（HD 皮肤，用户 2026-11-10 选 A2）：同一套俘获、分货规则收进一屏。
# 顺序照原版：金币已入账 → 俘获（可连续，名额受空闲船位与可派船长限制）→ 分货（可反复换船）→ 结束。
# 提交点和各服务调用与逐层流程相同（CaptureFlow.take、assign_cargo_pool），每步写回不回滚；
# 结束俘获、结束分货仍问原来的两句（capture_done、cargo_left/cargo_done）。
class_name LootDeskFlow
extends RefCounted


static func run(
	session: BattleSession,
	money: int,
	candidates: Array[BattleUnit],
	pool: ShipCargoPool,
	prize: TextRef = null
) -> void:
	var desk: LootDeskSpec = LootDeskSpec.start()
	desk.money = money
	desk.prize = prize
	var before: Dictionary[int, ShipCargoPool] = _snapshot(session)
	var remaining: Array[BattleUnit] = candidates.duplicate()
	refresh(session, desk, remaining, pool)
	# 帧 1：战果总览。
	desk.stage = &"summary"
	await session.ctx.ui.choose(desk)
	if not session.owns():
		return
	# 帧 2、3：俘获。
	desk.stage = &"capture"
	while session.owns() and _can_capture(session, remaining):
		refresh(session, desk, remaining, pool)
		var answer: Choice = await session.ctx.ui.choose(desk)
		if not session.owns():
			return
		if answer.cancelled or answer.value == LootDeskSpec.FINISH:
			if await ask(session, desk, TextRef.ui("combat.spoils.capture_done")):
				break
			continue
		if answer.value != LootDeskSpec.CAPTURE:
			continue
		var picked: BattleUnit = null
		for unit: BattleUnit in remaining:
			if unit.id() == desk.target:
				picked = unit
		if picked == null:
			continue
		remaining.erase(picked)
		var known: Array[int] = _fleet_uids(session)
		var going: bool = await CaptureFlow.take(session, picked)
		for uid: int in _fleet_uids(session):
			if uid not in known:
				desk.captured.append(TextRef.ui("combat.ship", [uid]))
		if not going:
			break
	if not session.owns():
		return
	# 帧 4、5、6：分货。
	if session.services.fleet != null and IntOps.u16(pool.total()) != 0:
		desk.stage = &"cargo"
		desk.ship = -1
		while session.owns():
			refresh(session, desk, remaining, pool)
			var answer: Choice = await session.ctx.ui.choose(desk)
			if not session.owns():
				return
			if answer.cancelled or answer.value == LootDeskSpec.FINISH:
				var empty: bool = IntOps.u16(pool.total()) == 0
				var key: String = (
					"combat.spoils.cargo_done" if empty else "combat.spoils.cargo_left"
				)
				if await ask(session, desk, TextRef.ui(key)):
					break
				continue
			if answer.value == LootDeskSpec.LOAD:
				stow(session, pool, desk)
	if not session.owns():
		return
	# 帧 7：分配结果。
	desk.stage = &"result"
	refresh(session, desk, remaining, pool)
	desk.discarded.clear()
	for line: LootDeskRow in desk.rows:
		if line.amount != 0:
			desk.discarded.append(line)
	desk.loaded = _loaded(session, before)
	desk.capture_notes = session.capture_notes
	await session.ctx.ui.choose(desk)


## 在清单上问一句（11-10 主导：确认叠在清单之上，不收起清单）；“是”返回 true。
static func ask(session: BattleSession, desk: LootDeskSpec, question: TextRef) -> bool:
	desk.ask = question
	var answer: Choice = await session.ctx.ui.choose(desk)
	desk.ask = null
	return session.owns() and not answer.cancelled and answer.value == LootDeskSpec.YES


## 把 selected 那种货在 ship 上增减 quantity；超出上限按上限，船上不足按清空。
static func stow(session: BattleSession, pool: ShipCargoPool, desk: LootDeskSpec) -> bool:
	var uid: int = desk.ship
	var inventory: ShipInventory = ShipRules.inventory(session.state, uid)
	var ship: Ship = session.state.ship(uid)
	if inventory == null or ship == null or desk.find_ship(uid) == null:
		return false
	var line: LootDeskRow = desk.row()
	if line == null or desk.quantity == 0:
		return false
	var aboard: ShipCargoPool = ShipCargoPool.read_inventory(inventory, true)
	var item: ShipCargoAmount = ShipCargoAmount.new(line.kind, line.goods_id, 0)
	var limit: int = pool.limit(aboard, item, ship.cargo_capacity)
	if limit < 0:
		return false
	var held: ShipCargoAmount = aboard.find(item)
	var old: int = held.amount if held != null else 0
	var amount: int = clampi(old + desk.quantity, 0, limit)
	if amount == old:
		return false
	var done: bool = session.services.fleet.assign_cargo_pool(uid, pool, aboard, item, amount)
	if done:
		desk.quantity = 0
	return done


## 按当前状态重填货池、船队、敌船与名额；保留界面选中的货和船。
static func refresh(
	session: BattleSession, desk: LootDeskSpec, remaining: Array[BattleUnit], pool: ShipCargoPool
) -> void:
	var state: GameState = session.state
	# 出现过的货一直留在清单上（分完记 0），选中它才能把船上的卸回货池。
	for line: LootDeskRow in desk.rows:
		var left: ShipCargoAmount = pool.find(ShipCargoAmount.new(line.kind, line.goods_id, 0))
		line.amount = left.amount if left != null else 0
	for item: ShipCargoAmount in pool.items:
		var known: bool = false
		for line: LootDeskRow in desk.rows:
			known = known or line.matches(item)
		if not known and item.amount != 0:
			desk.rows.append(LootDeskRow.of(item))
	desk.selected = clampi(desk.selected, 0, maxi(0, desk.rows.size() - 1))
	desk.ships.clear()
	for row: FleetShip in SupplyRules.active(state):
		var line: LootDeskShip = _ship(session, row.ship_uid)
		if line != null:
			desk.ships.append(line)
	if desk.find_ship(desk.ship) == null:
		desk.ship = desk.ships[0].uid if not desk.ships.is_empty() else -1
	desk.targets.clear()
	for unit: BattleUnit in remaining:
		desk.targets.append(_target(session, unit))
	desk.free_slots = _free_slots(state)
	desk.free_captains = RosterRules.auto_captain_candidates(state).size()
	desk.capture_left = mini(mini(desk.free_slots, desk.free_captains), remaining.size())
	if ShipRules.free_instance(state) < 0:
		desk.capture_left = 0


static func _can_capture(session: BattleSession, remaining: Array[BattleUnit]) -> bool:
	if session.services.fleet == null or remaining.is_empty():
		return false
	if CaptureFlow.captain(session.state) == null or CaptureFlow.free_slot(session.state) < 0:
		return false
	if ShipRules.free_instance(session.state) < 0:
		session.warn_once(&"combat.capture_instance_full")
		return false
	return true


static func _free_slots(state: GameState) -> int:
	var count: int = 0
	for slot: int in ShipRules.ACTIVE_CAPACITY:
		var row: FleetShip = ShipSlotRules.at_slot(state, slot)
		if row == null or row.activity not in [1, 2]:
			count += 1
	return count


static func _ship(session: BattleSession, uid: int) -> LootDeskShip:
	var ship: Ship = session.state.ship(uid)
	var inventory: ShipInventory = ShipRules.inventory(session.state, uid)
	if ship == null or inventory == null:
		return null
	var line: LootDeskShip = LootDeskShip.new()
	line.uid = uid
	line.name = TextRef.ui("combat.ship", [uid])
	line.type_name = _type_name(session, ship.type_id)
	line.capacity = ship.cargo_capacity
	var aboard: ShipCargoPool = ShipCargoPool.read_inventory(inventory, false)
	line.used = aboard.total()
	for side: BattleSide in session.battle.sides:
		for unit: BattleUnit in side.units:
			if unit.ship_uid == uid:
				line.durability = unit.durability
				line.max_durability = unit.max_durability
				line.crew = unit.crew
	for item: ShipCargoAmount in aboard.items:
		line.cargo.append(LootDeskRow.of(item))
	return line


static func _target(session: BattleSession, unit: BattleUnit) -> LootDeskTarget:
	var line: LootDeskTarget = LootDeskTarget.new()
	line.id = unit.id()
	line.ship_uid = unit.ship_uid
	line.name = TextRef.ui("combat.ship", [unit.ship_uid])
	var ship: Ship = session.state.ship(unit.ship_uid)
	if ship != null:
		line.type_name = _type_name(session, ship.type_id)
	line.durability = unit.durability
	line.max_durability = unit.max_durability
	line.crew = unit.crew
	return line


static func _type_name(session: BattleSession, type_id: int) -> TextRef:
	var kind: ShipTypeDef = session.ctx.data.ship_type(type_id)
	return TextRef.of(StringName(kind.name_text_id)) if kind != null else null


static func _fleet_uids(session: BattleSession) -> Array[int]:
	var result: Array[int] = []
	var fleet: Fleet = session.state.player_fleet()
	if fleet != null:
		for row: FleetShip in fleet.ships:
			result.append(row.ship_uid)
	return result


static func _snapshot(session: BattleSession) -> Dictionary[int, ShipCargoPool]:
	var result: Dictionary[int, ShipCargoPool] = {}
	for row: FleetShip in SupplyRules.active(session.state):
		var inventory: ShipInventory = ShipRules.inventory(session.state, row.ship_uid)
		if inventory != null:
			result[row.ship_uid] = ShipCargoPool.read_inventory(inventory, true)
	return result


## 各船比分货前多出来的货：[船 uid, 货名, 数量]。
static func _loaded(session: BattleSession, before: Dictionary[int, ShipCargoPool]) -> Array[Array]:
	var result: Array[Array] = []
	for row: FleetShip in SupplyRules.active(session.state):
		var inventory: ShipInventory = ShipRules.inventory(session.state, row.ship_uid)
		if inventory == null:
			continue
		var now: ShipCargoPool = ShipCargoPool.read_inventory(inventory, true)
		var old: ShipCargoPool = before.get(row.ship_uid, ShipCargoPool.new())
		for item: ShipCargoAmount in now.items:
			var was: ShipCargoAmount = old.find(item)
			var gained: int = item.amount - (was.amount if was != null else 0)
			if gained > 0:
				result.append(
					[
						row.ship_uid,
						TextRef.ui("combat.loot.item", [item.kind, item.goods_id]),
						gained
					]
				)
	return result
