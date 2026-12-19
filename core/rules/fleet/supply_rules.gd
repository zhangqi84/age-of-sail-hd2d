# MOD07:C:DOS-EN:RULE:daily-health / crew-empty-end；donor-width-cases更正。
# 疾病施效复用 MOD08:DOS-EN:WORLD:RULE:rats-scurvy，不包含发生器随机。
class_name SupplyRules
extends RefCounted


## 水、粮食的显示单位：内部 10 单位记作 1（顶栏、确认框同一换算）。
static func shown(units: int) -> int:
	return IntOps.div_trunc(units, 10)


static func active(state: GameState) -> Array[FleetShip]:
	var result: Array[FleetShip] = []
	var fleet: Fleet = state.player_fleet()
	if fleet == null:
		return result
	for desc: FleetShip in fleet.ships:
		if desc.activity == 1 and ShipRules.inventory(state, desc.ship_uid) != null:
			result.append(desc)
	result.sort_custom(func(a: FleetShip, b: FleetShip) -> bool: return a.slot < b.slot)
	return result


static func low_health_loss(health: int, crew: int) -> int:
	var product: int = IntOps.s16((20 - health) * crew)
	return mini(IntOps.u16(crew), IntOps.u16(IntOps.div_trunc(product, 100) + 1))


static func daily_use(crew: int, ration: int, on_land: bool) -> int:
	return IntOps.div_trunc(IntOps.u16(crew * ration), 200 if on_land else 100) + 1


## 返回是否进入全舰无资源分支；两遍资源必须顺序调用，读取前遍已改人数。
static func consume_resource(
	state: GameState, resource: StringName, ration: int, on_land: bool
) -> bool:
	if resource not in [&"food", &"water"]:
		Diagnostics.warn(&"fleet.invalid_resource")
		return false
	var missing: bool = false
	var ships: Array[FleetShip] = active(state)
	for receiver: FleetShip in ships:
		var receiver_inventory: ShipInventory = ShipRules.inventory(state, receiver.ship_uid)
		var donor: ShipInventory = receiver_inventory
		var stock: int = donor.get(resource)
		if stock == 0:
			donor = null
			for candidate: FleetShip in ships:
				var candidate_inventory: ShipInventory = ShipRules.inventory(
					state, candidate.ship_uid
				)
				var available: int = candidate_inventory.get(resource)
				if available > 0:
					donor = candidate_inventory
					stock = available
					break
		if donor == null:
			receiver_inventory.crew_health -= mini(receiver_inventory.crew_health, 16)
			# condition/manifest锁定at-sea.md Running out：仍以减后H<20调用伤亡。
			if receiver_inventory.crew_health < 20:
				receiver.crew -= low_health_loss(receiver_inventory.crew_health, receiver.crew)
			missing = true
			continue
		var consumption: int = mini(stock, daily_use(receiver.crew, ration, on_land))
		donor.set(resource, stock - consumption)
		var captain: Person = state.person(donor.captain_id)
		if captain == null:
			Diagnostics.warn(&"fleet.supply_captain_missing")
			continue
		var change: int = 100 - IntOps.div_trunc(captain.leadership, 5) - ration
		donor.crew_health = clampi(
			donor.crew_health - IntOps.div_trunc(change, 5 if change > 0 else 10), 0, 100
		)
		if donor.crew_health < 20:
			receiver.crew -= low_health_loss(receiver_inventory.crew_health, receiver.crew)
	return missing


## 通知卡片（11-03）：按当前人数与配给估算还够几天（全舰存量 ÷ 每日消耗，取整）；只读。
static func days_left(state: GameState, resource: StringName, ration: int, on_land: bool) -> int:
	var stock: int = 0
	var daily: int = 0
	for desc: FleetShip in active(state):
		var inventory: ShipInventory = ShipRules.inventory(state, desc.ship_uid)
		var amount: int = inventory.get(resource)
		stock += amount
		daily += daily_use(desc.crew, ration, on_land)
	if daily <= 0:
		return 0
	return IntOps.div_trunc(stock, daily)


static func has_resource(state: GameState, resource: StringName) -> bool:
	for desc: FleetShip in active(state):
		var inventory: ShipInventory = ShipRules.inventory(state, desc.ship_uid)
		var stock: int = inventory.get(resource)
		if stock > 0:
			return true
	return false


static func apply_disease(state: GameState, kind: StringName, rng: GameRng) -> void:
	for desc: FleetShip in active(state):
		var inventory: ShipInventory = ShipRules.inventory(state, desc.ship_uid)
		if kind == &"rats":
			inventory.food -= mini(inventory.food, 10)
		elif kind == &"scurvy":
			var random_loss: int = rng.roll(2, &"fleet.scurvy.loss")
			var captain: Person = state.person(inventory.captain_id)
			if captain == null:
				Diagnostics.warn(&"fleet.disease_captain_missing")
				continue
			var loss: int = IntOps.div_trunc(100 - captain.knowledge, 5)
			loss += random_loss
			desc.crew -= mini(IntOps.u16(desc.crew), IntOps.u16(loss))
		else:
			Diagnostics.warn(&"fleet.unknown_disease", {"kind": kind})
			return


static func end_message(state: GameState) -> int:
	var ships: Array[FleetShip] = active(state)
	if ships.is_empty():
		return 577
	for desc: FleetShip in ships:
		if desc.crew > 0:
			return 0
	return 442
