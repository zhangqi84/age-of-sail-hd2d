# MOD05:R04继承448520；中文367A2..36869逐指令：每级CWD取低16再有符号除，min均为unsigned（1000:4D7C）。
# 面板另按MOD07:C:DOS-EN:OVERLAY:summary-arithmetic，绝不代替实际航速。
class_name SpeedRules
extends RefCounted


static func actual_speed(ships: Array[SailingShip], wind: int, difference: int) -> int:
	if ships.is_empty() or difference < 0 or difference > 7:
		Diagnostics.warn(&"navigation.invalid_speed_input")
		return -1
	var best: int = 200
	var floor_wind: bool = false
	for ship: SailingShip in ships:
		if not ship.valid():
			Diagnostics.warn(&"navigation.invalid_ship_speed", {"uid": ship.ship_uid})
			return -1
		floor_wind = floor_wind or not ship.wind_floor_disabled
		best = mini(best, actual_ship(ship, wind, difference))
	if wind == 0 and not floor_wind:
		return 0
	return maxi(2, best)


static func actual_ship(ship: SailingShip, wind: int, difference: int) -> int:
	var strength: int = wind if ship.wind_floor_disabled else maxi(3, wind)
	var ratio: int = mini(
		100,
		IntOps.div_trunc(
			IntOps.s16(ship.crew) * IntOps.u8(ship.navigation_percent), IntOps.u8(ship.minimum_crew)
		)
	)
	var load_factor: int = dos_load_factor(ship.load, ship.capacity)
	# 367A2..367AD：u8系数×u8帆MUL，再IMUL风力，CWD丢高16后除150存字节。
	var a: int = IntOps.u8(
		IntOps.div_trunc(
			IntOps.s16(IntOps.u16(IntOps.u8(ship.coefficient) * IntOps.u8(ship.power)) * strength),
			150
		)
	)
	var b: int = IntOps.u8(IntOps.div_trunc(a * IntOps.u8(ratio), 100))
	var c: int = IntOps.u8(IntOps.div_trunc(load_factor * b, 100))
	var leveled: int = mini(30, c + IntOps.div_trunc(IntOps.u8(ship.nav_level) * c, 10))
	var speed: int = mini(40, IntOps.div_trunc(IntOps.u8(ship.seamanship) * IntOps.u8(leveled), 75))
	if difference in [3, 4, 5]:
		speed = IntOps.u8(IntOps.div_trunc(IntOps.u8(ship.tacking) * IntOps.u8(speed), 100))
	return speed


static func dos_load_factor(load_amount: int, capacity: int) -> int:
	# 中文367DE..367F2：100 IMUL载重，CWD取低16，IDIV容量，180-商（16位），unsigned min150。
	var quotient: int = IntOps.div_trunc(IntOps.s16(100 * load_amount), capacity)
	return mini(150, IntOps.u16(180 - quotient))


static func panel_stages(ship: SailingShip) -> Dictionary:
	if not ship.valid():
		Diagnostics.warn(&"navigation.invalid_panel_input")
		return {}
	var ratio: int = mini(
		100, IntOps.u16(IntOps.div_trunc(ship.navigation_percent * ship.crew, ship.minimum_crew))
	)
	var product: int = IntOps.s16(100 * ship.load)
	var quotient: int = IntOps.div_trunc(product, ship.capacity)
	var factor: int = mini(150, IntOps.u16(180 - mini(180, IntOps.u16(quotient))))
	var wp: int = IntOps.u16(ship.coefficient * ship.power)
	var first_product: int = IntOps.s16(ratio * wp)
	var first: int = IntOps.div_trunc(first_product, 100)
	var after_load: int = IntOps.div_trunc(IntOps.u16(IntOps.u16(first) * factor), 100)
	var gain: int = IntOps.div_trunc(IntOps.s16(after_load * ship.nav_level), 10)
	var leveled: int = mini(30, IntOps.u16(after_load + gain))
	var score: int = mini(
		40, IntOps.u16(IntOps.div_trunc(IntOps.s16(leveled * ship.seamanship), 75))
	)
	return {
		"navigation_ratio": ratio,
		"wind": ship.coefficient,
		"load_product_s16": product,
		"load_quotient": quotient,
		"load_factor": factor,
		"wind_power_u16": wp,
		"ratio_product_s16": first_product,
		"first_quotient": first,
		"after_load": after_load,
		"nav_gain": gain,
		"after_nav_cap": leveled,
		"score": score
	}


static func panel_estimate(ships: Array[SailingShip]) -> int:
	var best: int = 32767
	for ship: SailingShip in ships:
		var stages: Dictionary = panel_stages(ship)
		if stages.is_empty():
			return -1
		var score: int = stages["score"]
		if IntOps.s16(score) < best:
			best = score
	return -1 if ships.is_empty() else best
