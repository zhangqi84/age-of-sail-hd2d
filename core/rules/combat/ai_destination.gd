# #73 / 中文F438/DS8C96：16分派；阈值按逐格旧最优值计算，不能用sort重写。
class_name AiDestination
extends RefCounted

const RETREAT: Array[Vector2i] = [
	Vector2i(0, 0),
	Vector2i(51, 0),
	Vector2i(0, 47),
	Vector2i(51, 47),
	Vector2i(25, 0),
	Vector2i(26, 0),
	Vector2i(0, 23),
	Vector2i(0, 24),
	Vector2i(51, 23),
	Vector2i(51, 24),
	Vector2i(25, 47),
	Vector2i(26, 47)
]


static func select(battle: BattleState, unit: BattleUnit, scores: AiScores) -> Vector2i:
	var mode: int = unit.orders & 15
	if mode >= 8:
		return _retreat(battle, unit, scores)
	var target: BattleUnit = null
	if mode in [2, 3]:
		for enemy: BattleUnit in AiScores.opponents(battle, unit.side):
			if target == null:
				target = enemy
			if (unit.orders & 0x80) and enemy.id() == unit.target_uid:
				target = enemy
				break
	elif mode >= 4 and not battle.sides[unit.side].units.is_empty():
		target = battle.sides[unit.side].units[0]
	if mode >= 2 and target == null:
		Diagnostics.warn(&"combat.ai_missing_head")
		return unit.position
	var selected: Vector2i = Vector2i.ZERO
	var best_distance: int = 255
	var best_score: int = 255 if mode in [0, 1, 4, 5] else 0
	var best_self: int = 0
	for y: int in 48:
		for x: int in 52:
			var point: Vector2i = Vector2i(x, y)
			var slot: int = AiScores.index(point)
			if (scores.flags[slot] & 0x10) == 0:
				continue
			var self_distance: int = CombatGeometry.distance(unit.position, point)
			var distance: int = 0 if mode < 2 else CombatGeometry.distance(point, target.position)
			if mode in [2, 3, 6, 7]:
				distance = maxi(distance, unit.cannon_range)
			var score: int = scores.threat[slot] if mode in [0, 1, 4, 5] else scores.attack[slot]
			var better: bool
			if mode < 2:
				better = score < best_score or (score == best_score and self_distance > best_self)
			else:
				var factor: int = mini(distance, 10) if mode in [4, 5] else 12 - mini(distance, 10)
				var threshold: int = IntOps.u8(
					(
						IntOps.div_trunc(
							IntOps.u8(IntOps.div_trunc(factor * best_score * 10, 100)) + 9, 10
						)
						* 10
					)
				)
				var score_better: bool = score < threshold if mode in [4, 5] else score > threshold
				better = (
					distance < best_distance
					or (
						distance == best_distance
						and (score_better or (score == threshold and self_distance > best_self))
					)
				)
			if better:
				selected = point
				best_distance = distance
				best_self = self_distance
				best_score = score
	return selected


static func _retreat(battle: BattleState, unit: BattleUnit, scores: AiScores) -> Vector2i:
	if (
		CombatGeometry.edge(unit.position)
		and (battle.map.tiles[AiScores.index(unit.position)] & 0x80) == 0
	):
		return unit.position
	var selected: Vector2i = Vector2i.ZERO
	var farthest: int = 0
	var fallback_state: Vector3i = Vector3i(0, 0, 255)
	# 中文F02D..F08D：每个可达非出口候选调用ED4D，共享严格最短距离。
	for y: int in BattleMap.HEIGHT:
		for x: int in BattleMap.WIDTH:
			var point: Vector2i = Vector2i(x, y)
			if (scores.flags[AiScores.index(point)] & 0x10) == 0:
				continue
			if CombatGeometry.edge(point) and (battle.map.tiles[AiScores.index(point)] & 0x80) == 0:
				var distance: int = CombatGeometry.distance(unit.position, point)
				if distance > farthest:
					farthest = distance
					selected = point
			else:
				fallback_state = retreat_candidate(battle.map, point, fallback_state)
	return selected if farthest > 0 else Vector2i(fallback_state.x, fallback_state.y)


static func fallback(map: BattleMap, point: Vector2i) -> Vector2i:
	var result: Vector3i = retreat_candidate(map, point, Vector3i(0, 0, 255))
	return Vector2i(result.x, result.y)


## state=(既有候选x,y,最短距离)；中文ED4D..EFC9/已核40A0A0写入传入候选。
static func retreat_candidate(map: BattleMap, point: Vector2i, state: Vector3i) -> Vector3i:
	var selected: Vector3i = state
	for edge_point: Vector2i in RETREAT:
		var transposed: int = edge_point.x * BattleMap.WIDTH + edge_point.y
		if transposed >= map.tiles.size():
			if not map.retreat_warning_emitted:
				# #76 comment6207122196批准：保留界内转置，不读取四个越界候选。
				Diagnostics.warn(&"combat.retreat_transposed_oob")
				map.retreat_warning_emitted = true
			continue
		var distance: int = CombatGeometry.distance(point, edge_point)
		if (map.tiles[transposed] & 0x80) == 0 and distance < selected.z:
			selected = Vector3i(point.x, point.y, distance)
	return selected
