# #73 / 中文12B5E..12D20、13935；MAIN SHA5854c3fc…。
# 算式/分派见tests/oracles/combat来源说明；只修改战斗快照，持久写回经K09。
class_name DamageRules
extends RefCounted

const R19: Array[int] = [1, 1, 1, 1, 2, 2, 2, 2, 4, 4, 4, 4, 3, 3, 5, 5, 6, 6, 7]
const R7: Array[int] = [3, 3, 5, 5, 6, 6, 7]


static func cannon_amount(unit: BattleUnit, stats: CombatStats, distance: int, rng: GameRng) -> int:
	if distance < 1 or distance > unit.firepower.size():
		Diagnostics.warn(&"combat.damage_distance_invalid", {"distance": distance})
		return 0
	var basis: int = (
		IntOps.div_trunc(stats.leadership * stats.battle_level, 100)
		+ IntOps.div_trunc(stats.leadership, 2)
	)
	var crew: int = IntOps.div_trunc(IntOps.s16(unit.crew) * unit.combat_share, 100)
	var guns: int = mini(IntOps.div_trunc(unit.cannons, 2), IntOps.div_trunc(crew, 2))
	var scaled: int = IntOps.div_trunc(guns * unit.firepower[distance - 1], 10)
	var divisor: int = 20 if stats.gunnery else 40
	var rounded: int = IntOps.div_trunc(scaled + divisor - 1, divisor)
	# 中文12CBB/12CBE Z低WORD且高WORD清零；12CF3 W再次仅保留低WORD。
	var low: int = IntOps.u16(IntOps.div_trunc(basis * rounded, 100))
	var roll: int = rng.roll(IntOps.div_trunc(stats.swordplay, 2), &"combat.cannon.sword")
	var damage: int = IntOps.u16(IntOps.div_trunc(low * (50 + roll), 100))
	var cap: int = 50 + rng.roll(IntOps.div_trunc(stats.own_battle_level, 2), &"combat.cannon.cap")
	return maxi(1, mini(damage, cap))


static func effect_mask(damage: int, rng: GameRng) -> int:
	var mask: int = 0
	if damage >= 10 or rng.roll(5, &"combat.effect.gate") == 0:
		mask = R19[rng.roll(19, &"combat.effect.r19")]
	if damage >= 20:
		mask = R7[rng.roll(7, &"combat.effect.r7")]
	# 不能优化掉前面两次已消费的随机。
	return 7 if damage >= 40 else mask


static func apply_cannon(
	target: BattleUnit, damage: int, base_durability: int, rng: GameRng
) -> void:
	var mask: int = effect_mask(damage, rng)
	target.durability = mini(
		target.max_durability, target.durability - mini(target.durability, damage)
	)
	var casualty: int = IntOps.div_trunc(damage, 2) + rng.roll(3, &"combat.damage.crew")
	target.crew = IntOps.u16(target.crew - mini(target.crew, casualty))
	if mask & 1:
		target.max_durability = maxi(target.max_durability - 1, base_durability >> 2)
	if mask & 2:
		casualty = IntOps.div_trunc(damage, 2) + rng.roll(3, &"combat.damage.sails")
		target.sails -= mini(target.sails, casualty)
	if mask & 4:
		casualty = IntOps.div_trunc(damage, 2) + rng.roll(3, &"combat.damage.rudder")
		target.rudder -= mini(target.rudder, casualty)


## 原版显示兼容抽样归规则主流；新画面不能再消费这些抽样。#76裁决6207122196。
static func hit_animation(
	attacker: BattleUnit, target: BattleUnit, viewport: Rect2i, rng: GameRng
) -> void:
	if not viewport.has_point(target.position):
		return
	rng.roll(2, &"combat.hit_anim.begin")
	if (
		attacker.cannon_range >= 4
		and CombatGeometry.distance(attacker.position, target.position) == attacker.cannon_range
	):
		rng.roll(2, &"combat.hit_anim.middle")
	rng.roll(2, &"combat.hit_anim.end")


static func boarding_amount(unit: BattleUnit, stats: CombatStats, rng: GameRng) -> int:
	var crew: int = IntOps.s16(unit.crew) + rng.roll(10, &"combat.board.crew")
	var force: int = IntOps.div_trunc(crew * unit.combat_share, 100)
	var base: int = IntOps.div_trunc(unit.boarding_factor * force, 100)
	var roll: int = rng.roll(IntOps.div_trunc(stats.swordplay, 2), &"combat.board.sword")
	# 中文12BBD MUL后12BC2清DX：先低16位，再除100，与炮击的截断点不同。
	return maxi(1, mini(50, IntOps.div_trunc(IntOps.u16(base * (50 + roll)), 100)))


static func board(
	attacker: BattleUnit,
	target: BattleUnit,
	attacking: CombatStats,
	defending: CombatStats,
	rng: GameRng
) -> Vector2i:
	var outgoing: int = mini(target.crew, boarding_amount(attacker, attacking, rng))
	target.crew = IntOps.u16(target.crew - outgoing)
	var incoming: int = mini(attacker.crew, boarding_amount(target, defending, rng))
	attacker.crew = IntOps.u16(attacker.crew - incoming)
	return Vector2i(outgoing, incoming)
