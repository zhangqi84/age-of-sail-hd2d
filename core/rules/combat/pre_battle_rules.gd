# #74 中文14A9E..14EF9：严格比较、有符号商品与无符号现金分开。
class_name PreBattleRules
extends RefCounted


static func strength(fleet: Fleet) -> int:
	var total: int = 0
	for row: FleetShip in fleet.ships:
		if row.activity == 1:
			total = IntOps.u16(total + row.durability)
	# 中文1D4B5 ADD DI、1D4C0 LEA AX,+4、1D4C7 IDIV、1D4CC AL。
	return IntOps.u8(IntOps.div_trunc(IntOps.s16(IntOps.u16(total + 4)), 5))


static func surrender_money(money: int, pirate: bool) -> int:
	if not pirate:
		return IntOps.div_trunc(IntOps.u32(money * 2), 3)
	if money < 1000:
		return money + 1000
	return 5000 if money >= 10000 else money


static func surrender_goods(amount: int, pirate: bool) -> int:
	return 0 if pirate else IntOps.u16(IntOps.div_trunc(IntOps.s16(amount) * 2, 3))


static func experience_basis(battle: BattleState) -> int:
	var total: int = 0
	for side: BattleSide in battle.sides:
		for unit: BattleUnit in side.units:
			if (unit.role & 0x80) == 0:
				total = IntOps.u16(total + unit.max_durability)
	return total
