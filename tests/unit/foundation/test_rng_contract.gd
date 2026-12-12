# 需求：REQ-M03-RNG   验收：ACC-M03-RNG、ACC-X-RNG-BOUND
# M3-A：期望值抄自研究 state-catalog/dos-v1/rng 的独立数学向量，不由被测代码生成。
extends GutTest

# math-reference-vectors.json sequences：[bound, value, after]，起点 seed 0。
const MAIN_SEQUENCE: Array = [
	[0, 0, 0],
	[1, 0, 12345],
	[2, 0, 3554416254],
	[100, 88, 2802067423],
	[1, 0, 3596950572],
	[0, 0, 3596950572],
	[65535, 3498, 229283573],
	[3, 1, 3256818826]
]
const STORY_SEQUENCE: Array = [
	[0, 0, 0],
	[1, 0, 1],
	[2, 1, 1566083942],
	[100, 29, 3769590079],
	[1, 0, 799445724],
	[0, 0, 799445724],
	[65535, 5476, 2786419917],
	[3, 1, 1134826466]
]
# math-reference-vectors.json vectors：[seed, bound_u16, result, post_state]。
const MAIN_LARGE_BOUNDS: Array = [
	[1, 32768, 16838, 1103527590],
	[32767, 65535, 25968, 3849347532],
	[65535, 32768, 3238, 212263372],
	[2147483648, 65535, 0, 2147495993],
	[4294967295, 32767, 15929, 3191464396],
	[4294967295, 32768, 15929, 3191464396]
]
const STORY_LARGE_BOUNDS: Array = [
	[1, 32768, 22667, 1566083942],
	[32768, 65535, 12928, 1169326081],
	[2147483648, 32768, 0, 2147483649],
	[4294967295, 3, 2, 2728883356]
]
# seed-interface-reference-vectors.json ED_then_EC：[before, saved_u16, restored]。
const SEED_FRAGMENTS: Array = [
	[0, 0, 0],
	[1, 0, 0],
	[255, 0, 0],
	[256, 1, 256],
	[8388607, 32767, 8388352],
	[8388608, 32768, 4286578688],
	[2147483904, 1, 256],
	[4294967295, 65535, 4294967040]
]


func _story_context() -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	return FlowContext.new(
		state,
		data,
		ScriptedInteraction.new([], fail_test),
		events,
		Services.for_state(state, data, events)
	)


func _entry() -> Dictionary:
	return {"id": "test", "scope": "personal", "start": "a", "chapter": 0, "section": 0}


func _seeds(state: GameState) -> Dictionary:
	var seeds: Dictionary = state.to_dict()["rng"]
	return seeds


func _check_sequence(rng: GameRng, sequence: Array) -> void:
	for row: Array in sequence:
		var bound: int = row[0]
		var expected_value: int = row[1]
		var expected_after: int = row[2]
		assert_eq(rng.roll(bound, &"test.research_sequence"), expected_value)
		assert_eq(rng.seed_state, expected_after)


## ACC-M03-RNG-C01、ACC-M03-RNG-C02、ACC-M03-RNG-C03、ACC-X-RNG-BOUND-C17
func test_research_sequences_for_both_lcg_families() -> void:
	_check_sequence(GameRng.create_main(0), MAIN_SEQUENCE)
	_check_sequence(GameRng.create_story(0), STORY_SEQUENCE)


## ACC-M03-RNG-C04
func test_large_and_negative_bounds_use_u16_and_fifteen_bit_sample() -> void:
	for source: String in ["main", "story"]:
		var rows: Array = MAIN_LARGE_BOUNDS if source == "main" else STORY_LARGE_BOUNDS
		for row: Array in rows:
			var seed: int = row[0]
			var rng: GameRng = (
				GameRng.create_main(seed) if source == "main" else GameRng.create_story(seed)
			)
			var bound: int = row[1]
			var expected_value: int = row[2]
			var expected_after: int = row[3]
			assert_eq(rng.roll(bound, &"test.large_bound"), expected_value)
			assert_eq(rng.seed_state, expected_after)
	# AX负位型按u16解释：-1即65535，-65536即0且不推进。
	var negative: GameRng = GameRng.create_main(3596950572)
	assert_eq(negative.roll(-1, &"test.negative_bound"), 3498)
	assert_eq(negative.seed_state, 229283573)
	assert_eq(negative.roll(-65536, &"test.negative_zero"), 0)
	assert_eq(negative.seed_state, 229283573)
	# 上界超过32767时结果仍在0..32767，不是全域均匀。
	var wide: GameRng = GameRng.create_main(12345)
	for index: int in 200:
		assert_lt(wide.roll(60000, &"test.wide"), 32768)


## ACC-M03-RNG-C07
func test_ed_saves_u16_fragment_and_ec_restores_sign_extended_without_roll() -> void:
	for row: Array in SEED_FRAGMENTS:
		var ctx: FlowContext = _story_context()
		var before: int = row[0]
		var saved: int = row[1]
		var restored: int = row[2]
		ctx.rng.story.seed_state = before
		ctx.rng.story.set_trace(true)
		var main_before: int = ctx.rng.main.seed_state
		var nodes: Dictionary = {
			"a":
			{
				"op": "native",
				"command": "ed",
				"args": {"destination": {"kind": "variable", "name": "v5"}},
				"successors": ["b"]
			},
			"b":
			{
				"op": "native",
				"command": "ec",
				"args": {"value": {"kind": "variable", "name": "v5"}},
				"successors": []
			}
		}
		await EventRunner.new().run(ctx, {"nodes": nodes}, _entry())
		assert_eq(ctx.state.story.personal_values[5], saved, "ED %d" % before)
		assert_eq(ctx.rng.story.seed_state, restored, "EC %d" % before)
		assert_eq(ctx.rng.story.trace().size(), 0)
		assert_eq(ctx.rng.main.seed_state, main_before)


## ACC-M03-RNG-C08、ACC-X-RNG-BOUND-C18
func test_story_eb_uses_story_domain_zero_writes_zero_without_advance() -> void:
	var ctx: FlowContext = _story_context()
	ctx.rng.story.seed_state = 0
	ctx.rng.main.seed_state = 77
	ctx.state.story.personal_values[0] = 9
	var nodes: Dictionary = {
		"a":
		{
			"op": "native",
			"command": "eb",
			"args": {"destination": {"kind": "variable", "name": "v0"}, "upper_bound": 0},
			"successors": ["b"]
		},
		"b":
		{
			"op": "native",
			"command": "eb",
			"args": {"destination": {"kind": "variable", "name": "v1"}, "upper_bound": 1},
			"successors": ["c"]
		},
		"c":
		{
			"op": "native",
			"command": "eb",
			"args": {"destination": {"kind": "variable", "name": "v2"}, "upper_bound": 2},
			"successors": []
		}
	}
	await EventRunner.new().run(ctx, {"nodes": nodes}, _entry())
	assert_eq(ctx.state.story.personal_values[0], 0)
	assert_eq(ctx.state.story.personal_values[1], 0)
	assert_eq(ctx.state.story.personal_values[2], 1)
	# 剧情序列：0 -R1-> 1 -R2-> 1566083942；一般域不变。
	assert_eq(ctx.rng.story.seed_state, 1566083942)
	assert_eq(ctx.rng.main.seed_state, 77)


## ACC-M03-RNG-C05、ACC-M03-RNG-C14
func test_ext_follows_main_algorithm_with_independent_state_and_trace_source() -> void:
	var rngs: RngSet = RngSet.new()
	rngs.main = GameRng.create_main(0)
	rngs.story = GameRng.create_story(0)
	rngs.ext = GameRng.create_ext(0)
	rngs.ext.set_trace(true)
	_check_sequence(rngs.ext, MAIN_SEQUENCE)
	assert_eq(rngs.main.seed_state, 0)
	assert_eq(rngs.story.seed_state, 0)
	assert_eq(rngs.ext.trace()[1].source, &"ext")
	rngs.story.roll(100, &"test.story_only")
	assert_eq(rngs.main.seed_state, 0)
	assert_eq(rngs.ext.seed_state, 3256818826)


## ACC-M03-RNG-C10
func test_session_starts_main_zero_story_one_and_keeps_ext_persistent() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	# BSS清零BD88；B890文件初值01000000。
	assert_eq(session.session_rng.main.seed_state, 0)
	assert_eq(session.session_rng.story.seed_state, 1)
	assert_true(session.reset_title())
	assert_eq(session.ctx.rng.main.seed_state, 0)
	assert_eq(session.ctx.rng.story.seed_state, 1)
	assert_true(_seeds(session.ctx.state).has("ext"))


## ACC-M03-RNG-C11、ACC-X-RNG-BOUND-C20
func test_saved_seeds_continue_identically_after_load() -> void:
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	state.rng.main.seed_state = 2802067423
	state.rng.story.seed_state = 3769590079
	state.rng.ext.seed_state = 229283573
	state.rng.persist_ext = true
	state.rng.main.idle_draws(3)
	var loaded: GameState = GameState.from_dict(state.to_dict())
	assert_not_null(loaded)
	if loaded == null:
		return
	for index: int in 20:
		var bound: int = [0, 1, 100, 65535][index % 4]
		assert_eq(
			loaded.rng.main.roll(bound, &"test.loaded"), state.rng.main.roll(bound, &"test.live")
		)
		assert_eq(
			loaded.rng.story.roll(bound, &"test.loaded"), state.rng.story.roll(bound, &"test.live")
		)
		assert_eq(
			loaded.rng.ext.roll(bound, &"test.loaded"), state.rng.ext.roll(bound, &"test.live")
		)
	assert_eq(loaded.rng.main.seed_state, state.rng.main.seed_state)
	# 旧档缺ext时按main派生，并在下一次保存中固定（#119）。
	var legacy: Dictionary = state.to_dict()
	var legacy_seeds: Dictionary = legacy["rng"]
	legacy_seeds.erase("ext")
	var derived: GameState = GameState.from_dict(legacy)
	assert_eq(derived.rng.ext.seed_state, IntOps.u32(state.rng.main.seed_state ^ 0x5A5A5A5A))
	assert_false(_seeds(derived).has("ext"))
	derived.rng.ext.roll(10, &"test.ext_moved")
	assert_true(_seeds(derived).has("ext"))
