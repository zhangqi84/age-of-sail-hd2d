# 需求：REQ-M10-INIT   验收：ACC-M10-INIT、ACC-M10-COMMAND
# 原版冻结随机链与独立地形合同向量分开标识，不能合称完整AI原版回放。
extends GutTest


func read_fixture(name: String) -> Dictionary:
	return JSON.parse_string(PackFiles.read_text("res://tests/oracles/combat/" + name))


## ACC-M10-COMMAND-C42
func test_all_eight_original_observed_random_chains() -> void:
	var fixture: Dictionary = read_fixture("rng_vectors.json")
	var cases: Array = fixture.cases
	assert_eq(cases.size(), 8)
	for row: Dictionary in cases:
		var start: int = row.initial_seed
		var label: String = row.id
		var rng: GameRng = GameRng.create_main(start)
		for draw: Dictionary in row.draws:
			var before: int = draw.before
			var bound: int = draw.bound
			var value: int = draw.value
			var after: int = draw.after
			assert_eq(rng.seed_state, before, label)
			assert_eq(rng.roll(bound, &"oracle"), value, label)
			assert_eq(rng.seed_state, after, label)
		var finish: int = row.final_seed
		assert_eq(rng.seed_state, finish, label)


## ACC-M10-INIT-C03
func test_chinese_static_gun_and_extracted_numeric_tables() -> void:
	var fixture: Dictionary = read_fixture("zh_tables.json")
	for index: int in 8:
		var reach: int = fixture.ranges[index]
		var strength: int = fixture.strengths[index]
		assert_eq(CombatCoefficients.RANGES[index], reach)
		assert_eq(CombatCoefficients.STRENGTHS[index], strength)
	var r19: Array = fixture.r19.masks
	var r7: Array = fixture.r7.masks
	for index: int in r19.size():
		var mask: int = r19[index]
		assert_eq(DamageRules.R19[index], mask)
	for index: int in r7.size():
		var mask: int = r7[index]
		assert_eq(DamageRules.R7[index], mask)
	for index: int in 6:
		var values: Array = fixture.neighbors[index]
		var x: int = values[0]
		var even_y: int = values[1]
		var odd_y: int = values[2]
		assert_eq(CombatGeometry.NEIGHBORS[index], Vector3i(x, even_y, odd_y))
	# 风权重是原公式派生数值，不冒充EXE静态表。
	for direction: int in 6:
		var weights: PackedByteArray = MovementRules.wind_weights(direction)
		for index: int in 6:
			var expected: int = fixture.wind.weights[index]
			assert_eq(weights[(direction + index) % 6], expected)


## ACC-M10-COMMAND-C41
func test_ai16_source_dispatch_groups_share_actual_destination_behavior() -> void:
	var fixture: Dictionary = read_fixture("zh_tables.json")
	# 不把源near地址作为运行时地址；以原表相同目标划分等价组，实调选择器。
	for reverse_scores: bool in [false, true]:
		var battle: BattleState = BattleState.new()
		battle.map = BattleMap.new()
		var unit: BattleUnit = BattleUnit.new()
		unit.side = 0
		unit.position = Vector2i(10, 10)
		battle.sides[0].units.append(unit)
		var enemy: BattleUnit = BattleUnit.new()
		enemy.position = Vector2i(20, 10)
		battle.sides[1].units.append(enemy)
		var scores: AiScores = AiScores.new()
		var points: Array[Vector2i] = [Vector2i(0, 10), Vector2i(10, 9), Vector2i(19, 10)]
		for index: int in points.size():
			var slot: int = AiScores.index(points[index])
			scores.flags[slot] = 0x10
			scores.threat[slot] = index if reverse_scores else 2 - index
			scores.attack[slot] = 2 - index if reverse_scores else index
		var grouped: Dictionary = {}
		for mode: int in 16:
			unit.orders = mode
			var target: int = fixture.ai16.targets[mode]
			var selected: Vector2i = AiDestination.select(battle, unit, scores)
			if grouped.has(target):
				var expected: Vector2i = grouped[target]
				assert_eq(selected, expected, "source AI16 target %x mode %d" % [target, mode])
			else:
				grouped[target] = selected
		assert_eq(grouped.size(), 5)


## ACC-M10-INIT-C11
func test_mixed_land_sea_full_map_and_repeated_random_overwrites() -> void:
	var fixture: Dictionary = read_fixture("mixed_terrain.json")
	for row: Dictionary in fixture.cases:
		var sample_array: Array = row.samples
		var expected_tiles: Array = row.tiles
		var initial: int = row.seed
		var draws: int = row.draws
		var finish: int = row.seed_after
		var label: String = row.id
		var samples: PackedByteArray = PackedByteArray(sample_array)
		var rng: GameRng = GameRng.create_main(initial)
		rng.set_trace(true)
		var map: BattleMap = BattleMap.from_samples(samples, rng)
		assert_eq(map.tiles, PackedByteArray(expected_tiles), label)
		assert_eq(rng.trace().size(), draws, label)
		assert_eq(rng.seed_state, finish, label)
