# MOD06:SHIPYARD:DOS-EN:price-negotiation/new-order/repair/capacity。
class_name ShipyardRules
extends RefCounted

const GUN_PRICES: Array[int] = [360, 80, 40, 250, 40, 5, 600]


static func material_base(base_tens: int, material: int) -> int:
	var base: int = IntOps.s16(base_tens)
	return IntOps.div_trunc(4 * base, 5) + IntOps.div_trunc(material * base, 10)


static func market_mean(port: PortState) -> int:
	var total: int = 0
	for rate: int in port.market_rates:
		total += rate
	return IntOps.div_trunc(total, 10)


static func quote(base_tens: int, material: int, mean: int, new_ship: bool) -> int:
	var base: int = material_base(base_tens, material) if new_ship else base_tens
	return 10 * IntOps.div_trunc(IntOps.u16(base) * (50 + IntOps.u8(mean)), 100)


static func credit(base_tens: int, material: int, mean: int) -> int:
	var estimate: int = 10 * IntOps.div_trunc(material_base(base_tens, material) * (50 + mean), 100)
	return IntOps.div_trunc(estimate, 2)


static func minimum_offer(asking: int, charm: int) -> int:
	return IntOps.div_trunc(asking * (500 - charm), 500)


static func material_count(type_id: int, industry: int) -> int:
	# 特殊原船型由业务调用者识别original ID；扩展类型不能借数字碰撞伪装。
	return 6 if type_id == 22 else 3 + IntOps.div_trunc(industry - mini(industry, 500), 200)


static func durability(base: int, material: int) -> int:
	return mini(100, IntOps.div_trunc((material + 8) * base, 10))


static func used_durability(base: int) -> int:
	var initial: int = IntOps.div_trunc(9 * base, 10)
	return initial - IntOps.div_trunc(initial, 15)


static func build_days(base_durability: int, industry: int) -> int:
	return IntOps.u8(
		IntOps.div_trunc((100 - IntOps.div_trunc(industry, 50)) * base_durability, 100)
	)


static func repair_cost(desc: FleetShip, definition: ShipTypeDef) -> int:
	var units: int = IntOps.s16(
		(
			desc.max_durability
			- desc.durability
			- desc.rudder
			- desc.sails
			+ definition.base_rudder
			+ definition.base_sails
		)
	)
	return IntOps.s16(20 * units)


static func figurehead_count(port: PortState, luck: int, rng: GameRng) -> int:
	var count: int = mini(IntOps.div_trunc(port.commerce, 100) + 1, 8)
	if port.commerce > 800 and port.industry > 800 and luck > 80:
		if rng.roll(20, &"shipyard.figurehead.rare") == 0:
			count += 1
			if rng.roll(luck, &"shipyard.figurehead.extra") >= 90:
				count += 1
	return count


static func gun_count(port: PortState, luck: int, rng: GameRng) -> int:
	var count: int = mini(IntOps.div_trunc(port.industry + port.commerce, 200) + 1, 6)
	if port.commerce > 900 and port.industry > 900 and luck > 90:
		if rng.roll(20, &"shipyard.guns.rare") == 0:
			count += 1
	return count
