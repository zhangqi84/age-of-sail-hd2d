# #73 / 中文12945/12992、14222；MOD10:INHERITED:BUDGET_UNDO。
class_name MovementRules
extends RefCounted


static func budget(sails: int, wind: int, seamanship: int, level: int) -> int:
	var base: int = IntOps.div_trunc(sails * wind * 8, 150) + 20
	base = IntOps.div_trunc(seamanship * base, 100)
	return clampi(base + IntOps.div_trunc(level * base, 15), 10, 25)


static func turn_rate(rudder: int, seamanship: int, level: int) -> int:
	var base: int = IntOps.div_trunc(seamanship * rudder, 200)
	return mini(100, base + IntOps.div_trunc(level * base, 15))


static func wind_weights(direction: int) -> PackedByteArray:
	var result: PackedByteArray = [0, 0, 0, 0, 0, 0]
	for index: int in 6:
		result[(direction + index) % 6] = index + 1 if index <= 3 else 7 - index
	return result


static func cost(old_dir: int, new_dir: int, sails: int, rudder: int, weight: int) -> int:
	if old_dir == new_dir:
		return IntOps.u8(IntOps.div_trunc(weight * sails, 100) + 5)
	return 5 if weight < 3 else IntOps.u8(10 - IntOps.div_trunc(rudder * 5, 100))
