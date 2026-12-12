# 需求：REQ-M10-COMMAND   验收：ACC-M10-COMMAND
# #73：扫描次序、BYTE阈值、评分父格/叶格和保留转置；合成夹具。
extends GutTest


## ACC-M10-COMMAND-C41
func test_destination_ties_keep_first_y_then_x_and_empty_is_zero() -> void:
	var battle: BattleState = _battle()
	var unit: BattleUnit = battle.sides[0].units[0]
	var scores: AiScores = AiScores.new()
	assert_eq(AiDestination.select(battle, unit, scores), Vector2i.ZERO)
	scores.flags[8 * 52 + 10] = 0x10
	scores.flags[12 * 52 + 10] = 0x10
	assert_eq(AiDestination.select(battle, unit, scores), Vector2i(10, 8))
	scores.threat[8 * 52 + 10] = 1
	assert_eq(AiDestination.select(battle, unit, scores), Vector2i(10, 12))


## ACC-M10-COMMAND-C41
func test_retreat_preserves_in_bounds_transposition_and_skips_invalid_four() -> void:
	var map: BattleMap = BattleMap.new()
	map.tiles.fill(0x80)
	# 候选(25,0)转置位置为(0,25)，正常位置仍是陆地。
	map.tiles[25 * 52] = 1
	assert_eq(AiDestination.fallback(map, Vector2i(25, 5)), Vector2i(25, 5))


## ACC-M10-COMMAND-C41
func test_reachable_leaf_lacks_bit10_and_actor_front_is_filtered() -> void:
	var battle: BattleState = _battle()
	var unit: BattleUnit = battle.sides[0].units[0]
	battle.map.tiles.fill(0x80)
	for y: int in range(8, 11):
		battle.map.tiles[y * 52 + 10] = 1
	battle.map.tiles[10 * 52 + 10] = 0x21
	var scores: AiScores = AiScores.new()
	var stats: CombatStats = CombatStats.new()  # 预算10；直行两次后无后继。
	scores.calculate(battle, unit, stats)
	assert_eq(scores.flags[10 * 52 + 10], 0x1f)
	assert_eq(scores.flags[9 * 52 + 10], 0x0f)  # 当前船也参与友船正前过滤。
	assert_eq(scores.flags[8 * 52 + 10], 0x0f)


## ACC-M10-COMMAND-C41
func test_inactive_enemy_contributes_threat_and_later_equal_direction_overwrites() -> void:
	var battle: BattleState = _battle()
	var unit: BattleUnit = battle.sides[0].units[0]
	unit.orders = 3
	var enemy: BattleUnit = BattleUnit.new()
	enemy.position = Vector2i(10, 9)
	enemy.side = 1
	enemy.boarding_factor = 80
	enemy.crew = 0  # 威胁与进攻评分不提前过滤失能船。
	enemy.durability = 0
	battle.sides[1].units.append(enemy)
	battle.map.tiles.fill(0x80)
	var scores: AiScores = AiScores.new()
	scores.calculate(battle, unit, CombatStats.new())
	assert_eq(scores.threat[10 * 52 + 10], 80)
	assert_eq(scores.attack[10 * 52 + 10], 160)
	assert_eq(scores.flags[10 * 52 + 10], 0x81)  # 最后右方向1覆盖80且清10。


func _battle() -> BattleState:
	var result: BattleState = BattleState.new()
	result.map = BattleMap.new()
	result.wind_strength = 1
	var unit: BattleUnit = BattleUnit.new()
	unit.side = 0
	unit.position = Vector2i(10, 10)
	unit.crew = 20
	unit.durability = 20
	result.sides[0].units.append(unit)
	return result


## ACC-M10-COMMAND-C41
func test_retreat_fallback_keeps_equal_and_all_blocked_outputs() -> void:
	var map: BattleMap = BattleMap.new()
	map.tiles.fill(0x80)
	var previous: Vector3i = Vector3i(12, 13, 5)
	assert_eq(AiDestination.retreat_candidate(map, Vector2i(25, 5), previous), previous)
	map.tiles[25 * 52] = 1
	assert_eq(AiDestination.retreat_candidate(map, Vector2i(25, 5), previous), previous)
	assert_eq(AiDestination.retreat_candidate(map, Vector2i(25, 4), previous), Vector3i(25, 4, 4))


## ACC-M10-COMMAND-C41
func test_retreat_scans_reachable_candidates_and_prefers_reachable_exit() -> void:
	var battle: BattleState = _battle()
	var unit: BattleUnit = battle.sides[0].units[0]
	unit.orders = 8
	battle.map.tiles.fill(0x80)
	battle.map.tiles[25 * 52] = 1
	var scores: AiScores = AiScores.new()
	scores.flags[AiScores.index(Vector2i(25, 5))] = 0x10
	scores.flags[AiScores.index(Vector2i(25, 4))] = 0x10
	assert_eq(AiDestination.select(battle, unit, scores), Vector2i(25, 4))
	battle.map.tiles[0] = 1
	scores.flags[0] = 0x10
	assert_eq(AiDestination.select(battle, unit, scores), Vector2i.ZERO)


## ACC-M10-COMMAND-C41
func test_reachable_child_scores_only_arrival_heading() -> void:
	var battle: BattleState = _battle()
	var unit: BattleUnit = battle.sides[0].units[0]
	unit.orders = 3
	battle.map.tiles.fill(0x80)
	battle.map.tiles[AiScores.index(Vector2i(10, 9))] = 1
	battle.map.tiles[AiScores.index(Vector2i(10, 8))] = 1
	var enemy: BattleUnit = BattleUnit.new()
	enemy.position = Vector2i(11, 7)
	enemy.boarding_factor = 80
	battle.sides[1].units.append(enemy)
	var scores: AiScores = AiScores.new()
	scores.calculate(battle, unit, CombatStats.new())
	assert_eq(scores.attack[AiScores.index(Vector2i(10, 8))], 160)
	assert_eq(scores.flags[AiScores.index(Vector2i(10, 8))], 0x80)
