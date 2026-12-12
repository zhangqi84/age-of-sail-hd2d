# 需求：REQ-M08-NATION   验收：ACC-M08-NATION
extends GutTest


## ACC-M08-NATION-C13
func test_chinese_diplomacy_cells_and_conditional_random_draws() -> void:
	assert_true(ResourceLoader.exists("res://core/rules/world/nation_math.gd"))
	if not ResourceLoader.exists("res://core/rules/world/nation_math.gd"):
		return
	var rules: GDScript = rules_script()
	var oracle: Dictionary = JSON.parse_string(
		PackFiles.read_text("res://tests/oracles/world/nation_vectors.json")
	)
	for row: Dictionary in oracle.classifications:
		var seed: int = row.seed
		var rng: GameRng = GameRng.create_main(seed)
		rng.set_trace(true)
		var result: int = rules.call("classify", row.own, row.other, row.relation, row.flags, rng)
		var expected: int = row.result
		var after: int = row.after
		assert_eq(result, expected)
		assert_eq(rng.seed_state, after)
		assert_eq(rng.trace().size(), 0 if row.bound == 0 else 1)
	var rng: GameRng = GameRng.create_main(42)
	var invalid: int = rules.call("classify", 100, 100, 255, 0, rng)
	assert_eq(invalid, -1, "坏关系不夹回表内")
	assert_eq(rng.seed_state, 42)


## ACC-M08-NATION-C27、ACC-M06-BANK-C13
func test_chinese_aid_byte_wrap_before_caps_and_signed_profit() -> void:
	assert_true(ResourceLoader.exists("res://core/rules/world/nation_math.gd"))
	if not ResourceLoader.exists("res://core/rules/world/nation_math.gd"):
		return
	var rules: GDScript = rules_script()
	var oracle: Dictionary = JSON.parse_string(
		PackFiles.read_text("res://tests/oracles/world/nation_vectors.json")
	)
	for row: Dictionary in oracle.aid:
		var old: Vector4i = vector(row.old)
		var result: Vector4i = rules.call("aid", row.friend, row.rank, row.profit, old)
		assert_eq(result, vector(row.result))


func vector(value: Variant) -> Vector4i:
	var raw: Array = value
	var x: int = raw[0]
	var y: int = raw[1]
	var z: int = raw[2]
	var w: int = raw[3]
	return Vector4i(x, y, z, w)


func rules_script() -> GDScript:
	return load("res://core/rules/world/nation_math.gd")


## ACC-M08-NATION-C06
func test_target_scores_ties_and_chinese_friendship_gate() -> void:
	var rules: GDScript = rules_script()
	assert_true(rules.has_method("target"))
	if not rules.has_method("target"):
		return
	var oracle: Dictionary = JSON.parse_string(
		PackFiles.read_text("res://tests/oracles/world/nation_vectors.json")
	)
	for row: Dictionary in oracle.target_vectors:
		var seed: int = row.seed
		var rng: GameRng = GameRng.create_main(seed)
		var nation: NationState = NationState.new()
		nation.id = row.nation
		nation.aggression = 179
		var raw_relations: Array = row.relations
		nation.relations.assign(raw_relations)
		var profits: Array[int] = []
		var raw_profits: Array = row.profits
		profits.assign(raw_profits)
		var result: int = rules.call("target", nation, profits, row.friendship, rng)
		var target: int = row.target
		var after: int = row.after
		assert_eq(result, target)
		assert_eq(rng.seed_state, after)
