# 需求：REQ-M10-COMMAND   验收：ACC-M10-COMMAND
# #73：中文12B5E/12BDE/13935位宽与抽样顺序；合成向量，不是原版回合oracle。
extends GutTest


class FixedRng:
	extends GameRng
	var values: Array[int] = []
	var bounds: Array[int] = []
	var tags: Array[StringName] = []

	func roll(bound: int, tag: StringName) -> int:
		bounds.append(bound)
		tags.append(tag)
		return values.pop_front() if not values.is_empty() else 0


## ACC-M10-COMMAND-C38
func test_cannon_rounding_and_low_word_then_bound_draws() -> void:
	var unit: BattleUnit = _boat()
	var stats: CombatStats = _stats()
	var rng: FixedRng = FixedRng.new()
	rng.values = [49, 49]
	assert_eq(DamageRules.cannon_amount(unit, stats, 2, rng), 36)
	assert_eq(rng.bounds, [50, 50])
	stats.gunnery = false
	rng.values = [49, 49]
	assert_eq(DamageRules.cannon_amount(unit, stats, 2, rng), 18)
	unit.crew = 0
	rng.values = [0, 0]
	assert_eq(DamageRules.cannon_amount(unit, stats, 2, rng), 1)


## ACC-M10-COMMAND-C38
func test_r19_every_value_matches_actual_chinese_table() -> void:
	var fixture: Dictionary = JSON.parse_string(
		PackFiles.read_text("res://tests/oracles/combat/zh_tables.json")
	)
	var expected: Array = fixture.r19.masks
	for index: int in 19:
		var rng: FixedRng = FixedRng.new()
		rng.values = [index]
		var mask: int = expected[index]
		assert_eq(DamageRules.effect_mask(10, rng), mask)
		assert_eq(rng.bounds, [19])
	for index: int in 7:
		var rng: FixedRng = FixedRng.new()
		rng.values = [0, index]
		var mask: int = fixture.r7.masks[index]
		assert_eq(DamageRules.effect_mask(20, rng), mask)
		assert_eq(rng.bounds, [19, 7])
	var rng: FixedRng = FixedRng.new()
	rng.values = [1]
	assert_eq(DamageRules.effect_mask(9, rng), 0)
	assert_eq(rng.bounds, [5])
	rng = FixedRng.new()
	rng.values = [0, 3]
	assert_eq(DamageRules.effect_mask(9, rng), 1)
	assert_eq(rng.bounds, [5, 19])
	rng = FixedRng.new()
	rng.values = [18, 0]
	assert_eq(DamageRules.effect_mask(40, rng), 7)
	assert_eq(rng.bounds, [19, 7])


## ACC-M10-COMMAND-C38
func test_damage_order_clamps_current_before_maximum_and_animation_draws() -> void:
	var attacker: BattleUnit = _boat()
	var target: BattleUnit = _boat()
	attacker.position = Vector2i(10, 10)
	target.position = Vector2i(15, 10)
	attacker.cannon_range = 5
	target.durability = 1
	target.max_durability = 100
	var rng: FixedRng = FixedRng.new()
	rng.values = [18, 6, 2, 1, 0, 0, 1, 0]
	DamageRules.apply_cannon(target, 40, 100, rng)
	assert_eq(target.durability, 0)
	assert_eq(target.max_durability, 99)
	assert_eq(target.crew, 78)
	assert_eq(target.sails, 79)
	assert_eq(target.rudder, 80)
	DamageRules.hit_animation(attacker, target, Rect2i(8, 6, 13, 12), rng)
	assert_eq(rng.bounds, [19, 7, 3, 3, 3, 2, 2, 2])
	assert_eq(
		rng.tags.slice(5),
		[&"combat.hit_anim.begin", &"combat.hit_anim.middle", &"combat.hit_anim.end"]
	)
	DamageRules.hit_animation(attacker, target, Rect2i(30, 30, 13, 12), rng)
	assert_eq(rng.bounds.size(), 8)


## ACC-M10-COMMAND-C39
func test_boarding_reduced_zero_target_still_counterattacks_and_no_ammunition() -> void:
	var attacker: BattleUnit = _boat()
	var target: BattleUnit = _boat()
	target.crew = 1
	var rng: FixedRng = FixedRng.new()
	rng.values = [0, 0, 0, 0]
	var result: Vector2i = DamageRules.board(attacker, target, _stats(), _stats(), rng)
	assert_eq(result, Vector2i(1, 1))
	assert_eq(target.crew, 0)
	assert_eq(attacker.crew, 99)
	assert_eq(attacker.ammunition, 5)
	assert_eq(target.ammunition, 5)
	assert_eq(rng.bounds, [10, 50, 10, 50])


## ACC-M10-COMMAND-C39
func test_boarding_product_wraps_before_division() -> void:
	var unit: BattleUnit = _boat()
	unit.crew = 900
	unit.boarding_factor = 150
	var rng: FixedRng = FixedRng.new()
	rng.values = [0, 48]
	# 独立整数向量：450*150/100=675；675*98=66150，低WORD614，/100=6。
	assert_eq(DamageRules.boarding_amount(unit, _stats(), rng), 6)
	assert_eq(rng.bounds, [10, 50])


func _boat() -> BattleUnit:
	var unit: BattleUnit = BattleUnit.new()
	unit.crew = 100
	unit.combat_share = 50
	unit.cannons = 50
	unit.firepower = [0, 200, 180, 160, 140]
	unit.boarding_factor = 100
	unit.durability = 100
	unit.max_durability = 100
	unit.sails = 100
	unit.rudder = 100
	unit.ammunition = 5
	return unit


func _stats() -> CombatStats:
	var result: CombatStats = CombatStats.new()
	result.leadership = 100
	result.battle_level = 100
	result.swordplay = 100
	result.own_battle_level = 100
	result.gunnery = true
	return result


## ACC-M10-COMMAND-C38
func test_original_two_seed_cannon_segments_run_actual_damage_rules() -> void:
	var fixture: Dictionary = JSON.parse_string(
		PackFiles.read_text("res://tests/oracles/combat/zh_tables.json")
	)
	var subpaths: Dictionary = fixture.cannon_subpaths
	var inputs: Dictionary = subpaths.inputs
	# 原观测仅提供连续随机链；以下输入显式合成，绝不冒充原回合战斗初态。
	for row: Dictionary in subpaths.cases:
		var unit: BattleUnit = _boat()
		unit.crew = inputs.crew
		unit.combat_share = inputs.combat_share
		unit.cannons = inputs.cannons
		var power: int = inputs.firepower
		unit.firepower = [power, power, power, power, power]
		var stats: CombatStats = _stats()
		stats.leadership = inputs.leadership
		stats.battle_level = inputs.battle_level
		stats.swordplay = inputs.swordplay
		stats.own_battle_level = inputs.own_battle_level
		stats.gunnery = inputs.gunnery
		var initial: int = row.initial_seed
		var rng: GameRng = GameRng.create_main(initial)
		rng.set_trace(true)
		var amount: int = DamageRules.cannon_amount(unit, stats, 2, rng)
		var expected_damage: int = row.damage
		var label: String = row.source_case
		assert_eq(amount, expected_damage, label)
		var target: BattleUnit = _boat()
		DamageRules.apply_cannon(target, amount, 100, rng)
		var expected_crew: int = row.target_crew
		assert_eq(target.crew, expected_crew)
		assert_eq(target.durability, 99)
		assert_eq(target.sails, 100)
		assert_eq(target.rudder, 100)
		var finish: int = row.final_seed
		assert_eq(rng.seed_state, finish)
		var trace: Array = rng.trace()
		assert_eq(trace.size(), 4)
		for index: int in trace.size():
			var draw: Dictionary = row.draws[index]
			var bound: int = draw.bound
			var value: int = draw.value
			var actual_bound: int = trace[index].bound
			var actual_value: int = trace[index].value
			assert_eq(actual_bound, bound)
			assert_eq(actual_value, value)
			var before: int = draw.before
			var after: int = draw.after
			var actual_before: int = trace[index].before_state
			var actual_after: int = trace[index].after_state
			assert_eq(actual_before, before)
			assert_eq(actual_after, after)
