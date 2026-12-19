# MOD07:C:DOS-EN:RULE:duty-percent/reassign-health/fleet-summary。
# 分配池属于当前流程，不持久化未提交的UI状态；每次确认直接改船和池。
class_name CrewRules
extends RefCounted

var people: int
var health: int


func _init(count: int = 0, condition: int = 60) -> void:
	people = IntOps.u16(count)
	health = condition if people > 0 else 0


func assign(desc: FleetShip, inventory: ShipInventory, count: int, capacity: int) -> bool:
	if count < 0 or count > capacity or count > desc.crew + people:
		return false
	var previous: int = desc.crew
	if count > previous:
		var increase: int = count - previous
		inventory.crew_health = IntOps.div_trunc(
			IntOps.u32(previous * inventory.crew_health + increase * health), count
		)
		people -= increase
		if people == 0:
			health = 0
	elif count < previous:
		var decrease: int = previous - count
		health = IntOps.div_trunc(
			IntOps.u32(people * health + decrease * inventory.crew_health), people + decrease
		)
		people = IntOps.u16(people + decrease)
		if count == 0:
			inventory.crew_health = 0
	desc.crew = count
	return true


static func ratios(inventory: ShipInventory) -> Array[int]:
	var navigation: int = inventory.sailing_crew_percent
	var lookout: int = inventory.secondary_crew_percent
	return [navigation, lookout, 100 - navigation - lookout]


static func adjust_ratio(inventory: ShipInventory, selected: int, direction: int) -> bool:
	if selected not in [0, 1, 2] or direction not in [-1, 1]:
		return false
	var values: Array[int] = ratios(inventory)
	if values.min() < 0 or values.max() > 100:
		Diagnostics.warn(&"fleet.invalid_crew_ratio")
		return false
	var second: int = (selected + 1) % 3
	var third: int = (selected + 2) % 3
	if direction > 0 and values[selected] < 100:
		values[selected] += 1
		values[second if values[second] > 0 else third] -= 1
	elif direction < 0 and values[selected] > 0:
		values[selected] -= 1
		values[second] += 1
	else:
		return false
	inventory.sailing_crew_percent = values[0]
	inventory.secondary_crew_percent = values[1]
	return true


## 沿用原版 adjust_ratio 的次序（增时先扣下一组、不够再扣第三组；减时补给下一组），一次设到目标百分比。
static func preview_set_ratio(values: Array[int], selected: int, target: int) -> Array[int]:
	var result: Array[int] = values.duplicate()
	if (
		result.size() != 3
		or selected not in [0, 1, 2]
		or result.min() < 0
		or result.max() > 100
		or result[0] + result[1] + result[2] != 100
	):
		return result
	var clamped: int = clampi(target, 0, 100)
	var delta: int = clamped - result[selected]
	if delta == 0:
		return result
	var second: int = (selected + 1) % 3
	var third: int = (selected + 2) % 3
	if delta > 0:
		var take_second: int = mini(delta, result[second])
		var take_third: int = delta - take_second
		result[selected] += delta
		result[second] -= take_second
		result[third] -= take_third
	else:
		var give: int = -delta
		result[selected] -= give
		result[second] += give
	return result


static func set_ratio(inventory: ShipInventory, selected: int, target: int) -> bool:
	if selected not in [0, 1, 2]:
		return false
	var values: Array[int] = ratios(inventory)
	if values.min() < 0 or values.max() > 100:
		Diagnostics.warn(&"fleet.invalid_crew_ratio")
		return false
	var next: Array[int] = preview_set_ratio(values, selected, target)
	if next == values:
		return false
	inventory.sailing_crew_percent = next[0]
	inventory.secondary_crew_percent = next[1]
	return true


static func distribution(crew: int, inventory: ShipInventory) -> Array[int]:
	return split(crew, inventory.sailing_crew_percent, inventory.secondary_crew_percent)


## 中文 2A8EB 面板的三栏人数：驾驶、瞭望取整，甲板拿余数。
static func split(crew: int, sailing_percent: int, secondary_percent: int) -> Array[int]:
	var navigation: int = IntOps.div_trunc(crew * sailing_percent, 100)
	var lookout: int = IntOps.div_trunc(crew * secondary_percent, 100)
	return [navigation, lookout, crew - navigation - lookout]


static func fleet_health(state: GameState) -> int:
	var numerator: int = 0
	var denominator: int = 0
	for desc: FleetShip in SupplyRules.active(state):
		var inventory: ShipInventory = ShipRules.inventory(state, desc.ship_uid)
		numerator = IntOps.u32(numerator + desc.crew * inventory.crew_health)
		denominator = IntOps.u16(denominator + desc.crew)
	return IntOps.div_trunc(numerator, maxi(1, denominator)) if denominator > 0 else 0
