# #73 / 中文13CAD..13D21先锁定后两敌队；13C34..13CAC只在同一目标内偏好。
# 射击12A75..12A78排除距离1，接舷129F9..12A07只收距离1，合法目标两方式互斥。
class_name AiRules
extends RefCounted


static func morale(battle: BattleState, unit: BattleUnit, flagship_bunks: int) -> void:
	if battle.sides[unit.side].units.is_empty():
		return
	var head: BattleUnit = battle.sides[unit.side].units[0]
	if not (
		head.crew > IntOps.div_trunc(flagship_bunks * 40, 100)
		and head.durability > IntOps.div_trunc(head.max_durability * 40, 100)
		and (head.orders & 0x40) == 0
	):
		unit.orders |= 8


static func choose_attack(battle: BattleState, unit: BattleUnit, flags: int) -> BattleUnit:
	if not unit.can_act() or (flags & 0x80) == 0:
		return null
	var enemies: Array[BattleUnit] = AiScores.opponents(battle, unit.side)
	if unit.orders & 0x80:
		for enemy: BattleUnit in enemies:
			if enemy.id() == unit.target_uid and can_attack(unit, enemy):
				return enemy
	for enemy: BattleUnit in enemies:
		if can_attack(unit, enemy):
			return enemy
	return null


static func can_attack(unit: BattleUnit, target: BattleUnit) -> bool:
	return (
		target.can_act()
		and (
			CombatGeometry.can_shoot(unit, target.position)
			or CombatGeometry.distance(unit.position, target.position) == 1
		)
	)


static func stationary_direction(unit: BattleUnit, goal: Vector2i, flags: int) -> int:
	if flags & 0x80:
		return flags & 15
	var selected: int = (unit.direction + 5) % 6
	var best: int = 255
	for direction: int in [(unit.direction + 5) % 6, unit.direction, (unit.direction + 1) % 6]:
		var distance: int = CombatGeometry.distance(
			CombatGeometry.neighbor(unit.position, direction), goal
		)
		if distance < best:
			best = distance
			selected = direction
	return selected
