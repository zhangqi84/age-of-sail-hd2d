# #74 MOD10 M10-B-LOOT；中文154D8同族，MUL后清DX再DIV，不能套Windows溢出公式。
class_name LootRules
extends RefCounted


static func gold(hundreds: int) -> int:
	return IntOps.u16(hundreds + 1) * 100


static func goods_total(quantity: int, visible: int, total: int) -> int:
	return IntOps.s16(IntOps.div_trunc(IntOps.s16(quantity) * visible, total))


static func goods_each(quantity: int, visible: int) -> int:
	return IntOps.div_trunc(IntOps.s16(quantity), visible)


static func supply(free: int, factor: int) -> int:
	return IntOps.div_trunc(IntOps.u16(factor * IntOps.u16(free)), 100)


static func total_survivors(side: BattleSide) -> int:
	var count: int = 0
	for unit: BattleUnit in side.units:
		if unit.durability != 0:
			count += 1
	return count


static func candidates(side: BattleSide, viewport: Rect2i) -> Array[BattleUnit]:
	var result: Array[BattleUnit] = []
	for unit: BattleUnit in side.units:
		if unit.durability != 0 and viewport.has_point(unit.position):
			result.append(unit)
	return result
