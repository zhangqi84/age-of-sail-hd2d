# MOD06 services-supplement：live PortState +10h/+17h，不是旧摘要12/19。
# PORT-DEPART-GATE继承已核Windows共用合同；DOS同等链尚未独立补证。
class_name HarborRules
extends RefCounted

const KINDS: Array[StringName] = [&"water", &"food", &"materials", &"ammunition"]


## 价格先截断乘积低16，再IDIV向零截断；例如-28936/100为-289，不是floor(-290)。
static func price(kind: StringName, port: PortState) -> int:
	var food_rate: int = 105 if port == null else IntOps.u8(port.market_rates[2])
	var material_rate: int = 114 if port == null else IntOps.u8(port.market_rates[9])
	match kind:
		&"food":
			return IntOps.div_trunc(IntOps.s16(20 * (food_rate + 50)), 100)
		&"materials":
			return IntOps.div_trunc(IntOps.s16(90 * (material_rate + 50)), 100)
		&"ammunition":
			return IntOps.div_trunc(IntOps.s16(120 * (food_rate + 50)), 100)
	return 0


static func unit(kind: StringName) -> int:
	return 10 if kind in [&"water", &"food"] else 1


## 原码按航行/副职/余数三个累加器分配，不能用crew*比例/100替代。
static func sailing_crew(crew: int, sailing: int, secondary: int) -> int:
	if crew <= 0 or sailing < 0 or secondary < 0 or sailing + secondary > 100:
		return 0
	var ratios: Array[int] = [sailing, secondary, 100 - sailing - secondary]
	var accumulators: Array[int] = [0, 0, 0]
	var assigned: int = 0
	var remaining: int = crew
	while remaining > 0:
		for index: int in 3:
			accumulators[index] += ratios[index]
			if accumulators[index] >= 100:
				accumulators[index] -= 100
				remaining -= 1
				if index == 0:
					assigned += 1
				if remaining == 0:
					return assigned
	return assigned


## RC-035：舰队里开不了船（航海水手为 0 或没有船舱记录）的船，按舰队顺序。
static func crewless_ships(state: GameState) -> Array[int]:
	var result: Array[int] = []
	for ship: FleetShip in SupplyRules.active(state):
		if _crewless(state, ship):
			result.append(ship.ship_uid)
	return result


static func _crewless(state: GameState, ship: FleetShip) -> bool:
	var inventory: ShipInventory = ShipRules.inventory(state, ship.ship_uid)
	return (
		inventory == null
		or (
			sailing_crew(
				ship.crew, inventory.sailing_crew_percent, inventory.secondary_crew_percent
			)
			== 0
		)
	)


## 出航门的食水合计：活动船三项按u16逐船回绕（MOD07:C:DOS-EN:RULE:sail-guard），预计天数 = min(粮,水)÷船员。
## 按全舰队合计，不分船；缺水手的船也照算（A3 出航检查卡要在缺水手时同样显示食水）。
static func totals(state: GameState) -> Dictionary:
	var food: int = 0
	var water: int = 0
	var crew: int = 0
	for ship: FleetShip in SupplyRules.active(state):
		var inventory: ShipInventory = ShipRules.inventory(state, ship.ship_uid)
		if inventory == null:
			continue
		food = IntOps.u16(food + inventory.food)
		water = IntOps.u16(water + inventory.water)
		crew = IntOps.u16(crew + ship.crew)
	return {
		"food": food,
		"water": water,
		"crew": crew,
		"days": IntOps.div_trunc(mini(food, water), maxi(1, crew))
	}


static func departure(state: GameState) -> Dictionary:
	var ships: Array[FleetShip] = SupplyRules.active(state)
	if ships.is_empty():
		return {"message": 0, "allowed": false, "days": 0}
	for ship: FleetShip in ships:
		if _crewless(state, ship):
			# DEC-DEPART-REASON：带上没有水手的船（原版遇到第一艘就拒绝；原因里按舰队顺序列出全部），
			# 店员在原台词后一句说明；判定不变。
			return {
				"message": 0x39,
				"allowed": false,
				"days": 0,
				"ship_uid": ship.ship_uid,
				"ship_uids": crewless_ships(state),
			}
	var total: Dictionary = totals(state)
	var days: int = total["days"]
	var message: int = 0x3a if days > 180 else (0x3d if days >= 10 else 0x3c)
	return {
		"message": 0x3b if days == 0 else message,
		"allowed": days > 0,
		"days": days,
		"food": total["food"],
		"water": total["water"],
		"crew": total["crew"]
	}
