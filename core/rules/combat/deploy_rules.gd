# #72 / 中文1483B..149E3；失败无限重抽，先x后y，先旗舰再原槽链。
class_name DeployRules
extends RefCounted


static func place(side: BattleSide, defender: Vector2i, map: BattleMap, rng: GameRng) -> void:
	if side.units.is_empty():
		return
	var delta: Vector2i = side.world_position - defender
	var target: Vector2i = Vector2i(
		8 * clampi(delta.x + 2, 0, 4) + 10, 8 * (clampi(delta.y + 2, 0, 4) + 1)
	)
	var point: Vector2i = target
	while not map.available(point):
		point.x = target.x + rng.roll(16, &"combat.deploy_flagship_x") - 8
		point.y = target.y + rng.roll(16, &"combat.deploy_flagship_y") - 8
	var flagship: Vector2i = point
	for index: int in side.units.size():
		if index > 0:
			while true:
				point.x = flagship.x + rng.roll(8, &"combat.deploy_escort_x") - 4
				point.y = flagship.y + rng.roll(8, &"combat.deploy_escort_y") - 4
				if map.available(point):
					break
		var unit: BattleUnit = side.units[index]
		unit.position = point
		unit.direction = IntOps.div_trunc(side.heading * 5, 7) % 6
		map.tiles[point.y * BattleMap.WIDTH + point.x] |= 0x20 << (side.index & 1)
