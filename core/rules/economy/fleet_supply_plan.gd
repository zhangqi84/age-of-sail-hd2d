# 码头一键补给。快照只持有数字，预览、拖动与取消均不触碰库存。
class_name FleetSupplyPlan
extends RefCounted

enum Mode { BOTH, WATER, FOOD }

const UNIT: int = 10
const LIMIT: int = 65535

var ships: Array[Dictionary] = []
var money: int
var price: int
var crew: int
var free: int
var water: int
var food: int
var daily_water: int
var daily_food: int
var _water_room: int
var _food_room: int
var _both_room: int


static func capture(state: GameState, food_price: int) -> FleetSupplyPlan:
	var plan: FleetSupplyPlan = FleetSupplyPlan.new()
	plan.money = state.player.money
	plan.price = food_price
	for member: FleetShip in SupplyRules.active(state):
		var ship: Ship = state.ship(member.ship_uid)
		if ship == null:
			continue
		var inv: ShipInventory = ShipRules.inventory(state, member.ship_uid)
		var room: int = maxi(0, ship.cargo_capacity - TradeRules.used_space(inv))
		var wr: int = mini(room, IntOps.div_trunc(LIMIT - inv.water, UNIT))
		var fr: int = mini(room, IntOps.div_trunc(LIMIT - inv.food, UNIT))
		var dw: int = SupplyRules.daily_use(member.crew, state.party.water_percent, false)
		var df: int = SupplyRules.daily_use(member.crew, state.party.food_percent, false)
		plan.ships.append(
			{
				"uid": member.ship_uid,
				"type": ship.type_id,
				"crew": member.crew,
				"free": room,
				"water": inv.water,
				"food": inv.food,
				"water_room": wr,
				"food_room": fr,
				"daily_water": dw,
				"daily_food": df
			}
		)
		plan.crew += member.crew
		plan.free += room
		plan.water += inv.water
		plan.food += inv.food
		plan.daily_water += dw
		plan.daily_food += df
		plan._water_room += wr
		plan._food_room += fr
		plan._both_room += mini(room, wr + fr)
	return plan


## 出港当天先日结一遍。沿用海上提示的全船队估算法，按整份向上取整，只买缺口。
static func endurance(stock: int, daily: int) -> int:
	return maxi(0, IntOps.div_trunc(stock, maxi(1, daily)) - 1)


static func _need(stock: int, daily: int, days: int) -> int:
	return IntOps.div_trunc(maxi(0, (days + 1) * daily - stock) + UNIT - 1, UNIT)


func quote(mode: int, days: int) -> Dictionary:
	var w: int = 0 if mode == Mode.FOOD else _need(water, daily_water, days)
	var f: int = 0 if mode == Mode.WATER else _need(food, daily_food, days)
	var problem: String = ""
	if ships.is_empty():
		problem = "empty"
	elif f > 0 and price <= 0:
		problem = "price"
	elif w > _water_room or f > _food_room or w + f > _both_room:
		problem = "space"
	elif f > 0 and f * price > IntOps.s32(money):
		problem = "funds"
	var wd: int = endurance(water + w * UNIT, daily_water)
	var fd: int = endurance(food + f * UNIT, daily_food)
	return {
		"water": w,
		"food": f,
		"cost": f * price,
		"free": free - w - f,
		"water_days": wd,
		"food_days": fd,
		"days": mini(wd, fd),
		"problem": problem,
		"can_load": problem.is_empty() and w + f > 0
	}


func maximum(mode: int) -> int:
	var low: int = 0
	# 每艘船每天至少消耗一个内部单位，故单项上限也限定了全舰队天数。
	var high: int = LIMIT
	while low < high:
		var mid: int = IntOps.div_trunc(low + high + 1, 2)
		if quote(mode, mid).problem == "":
			low = mid
		else:
			high = mid - 1
	return low


## 水粮共享舱位。先用只能装水的余量，再先完成全部淡水分配（各船缺口优先，余下代载），
## 最后同样按缺口优先再代载分配粮食，保证单项和合计三项容量约束通过时一定有可行分配解。
func distribute(mode: int, days: int) -> Array[Dictionary]:
	var q: Dictionary = quote(mode, days)
	var result: Array[Dictionary] = []
	if q.problem != "":
		return result
	var remaining: Dictionary[String, int] = {"water": q.water, "food": q.food}
	for ship: Dictionary in ships:
		var wr: int = ship.water_room
		var room_free: int = ship.free
		var food_room: int = ship.food_room
		var spare: int = maxi(0, room_free - food_room)
		var dedicated: int = mini(wr, spare)
		var count: int = mini(dedicated, remaining.water)
		remaining.water -= count
		result.append({"uid": ship.uid, "water": count, "food": 0, "free": ship.free - count})
	for kind: String in ["water", "food"]:
		for local_only: bool in [true, false]:
			for i: int in ships.size():
				if remaining[kind] <= 0:
					break
				var row: Dictionary = result[i]
				var ship: Dictionary = ships[i]
				var limit: int = ship[kind + "_room"]
				if local_only:
					var stock: int = ship[kind]
					var daily: int = ship["daily_" + kind]
					limit = mini(limit, _need(stock, daily, days))
				var room: int = row.free
				var gap: int = limit - row[kind]
				var count: int = mini(remaining[kind], mini(room, maxi(0, gap)))
				row[kind] += count
				row.free -= count
				remaining[kind] -= count
	return result if remaining.water == 0 and remaining.food == 0 else []
