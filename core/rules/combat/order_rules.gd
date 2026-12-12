# #72 / MOD10:PREBATTLE:ORDERS/FLAGSHIP，中文142C6、1433F。
class_name OrderRules
extends RefCounted


static func initial(courage: int, shots: int, sail: bool, fleet_slot: int, rng: GameRng) -> int:
	var order: int = 3 if courage >= rng.roll(50, &"combat.initial_order") else 2
	if shots != 0 and sail:
		order |= 0x10
	if not BattleFleetRoles.pirate(fleet_slot) and BattleFleetRoles.merchant(fleet_slot):
		order |= 8
	return order


## 原活动槽升序传入；电脑只按最大耐久严格>，玩家按主角船长，保持真实槽与uid。
static func selected_index(side: BattleSide, hero_id: int = -1) -> int:
	var selected: int = -1
	# 缺省链头为原槽0（中文14359），不是活动列表的第一项。
	for index: int in side.units.size():
		if side.units[index].original_slot == 0:
			selected = index
	var best: int = 0
	for index: int in side.units.size():
		var unit: BattleUnit = side.units[index]
		if hero_id >= 0:
			if unit.captain_id == hero_id:
				selected = index
				break
		elif unit.max_durability > best:
			best = unit.max_durability
			selected = index
	return selected


static func reorder(side: BattleSide, hero_id: int = -1) -> void:
	if side.units.is_empty():
		return
	var selected: int = selected_index(side, hero_id)
	if selected < 0:
		# TODO(needs-research): 原槽0不活动且未选出旗舰的损坏数据不能伪选活动首船。
		Diagnostics.warn(&"combat.flagship_unprojectable")
		return
	var flagship: BattleUnit = side.units[selected]
	side.units.remove_at(selected)
	side.units.push_front(flagship)
	flagship.orders = 0x22
	for index: int in side.units.size():
		side.units[index].ordinal = index
