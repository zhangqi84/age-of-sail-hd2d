# #72 / 中文MAIN 14459；SHA5854c3fc…；中文炮表3DB3C/3DB4C共32字节与EN一致。
class_name CombatCoefficients
extends RefCounted

const RANGES: Array[int] = [0, 3, 2, 2, 5, 5, 2, 5]
const STRENGTHS: Array[int] = [0, 20, 14, 10, 10, 4, 4, 20]


static func firepower(gun_type: int) -> PackedByteArray:
	var result: PackedByteArray = [0, 0, 0, 0, 0]
	for distance: int in range(2, RANGES[gun_type & 7] + 1):
		# 中文14466..144BA栈矩阵：d2..5倍数10/9/8/7；d1恒0。
		result[distance - 1] = IntOps.u8(STRENGTHS[gun_type & 7] * (12 - distance))
	return result


static func boarding(swordplay: int, level: int, first_or_player: bool) -> int:
	# 中文145B4..145D4：每步无符号除法，最终BYTE；k3先于旗舰重选。
	var basis: int = IntOps.div_trunc(swordplay * level, 100) + IntOps.div_trunc(swordplay, 2)
	return IntOps.u8(IntOps.div_trunc(basis * (3 if first_or_player else 2), 3))


static func ammunition(max_guns: int, sail: bool, fleet_slot: int, rng: GameRng) -> int:
	var bound: int = IntOps.div_trunc(max_guns, 5)
	var base: int = bound if sail and not BattleFleetRoles.merchant(fleet_slot) else 0
	# 中文14544无条件调包装；中文9FC4 R0返回0且不推进。
	return IntOps.u16(base + rng.roll(bound, &"combat.initial_ammunition"))
