# 需求：REQ-M03-RNG   验收：ACC-M03-RNG、ACC-X-RNG-BOUND
# K01 F-2：REQ-M03-RNG；期望序列由独立 Python 合同实现生成。
extends GutTest


## ACC-M03-RNG-C01
func test_main_reference_sequence() -> void:
	_check_reference("main")


## ACC-M03-RNG-C02
func test_story_reference_sequence() -> void:
	_check_reference("story")


## ACC-M03-RNG-C03、ACC-M03-RNG-C15、ACC-X-RNG-BOUND-C06、ACC-X-RNG-BOUND-C17
func test_zero_one_and_u16_bounds() -> void:
	for rng: GameRng in [GameRng.create_main(0), GameRng.create_story(0)]:
		assert_eq(rng.roll(0, &"test.zero"), 0)
		assert_eq(rng.seed_state, 0)
		assert_eq(rng.roll(65536, &"test.u16_zero"), 0)
		assert_eq(rng.seed_state, 0)
		assert_eq(rng.roll(1, &"test.one"), 0)
		assert_ne(rng.seed_state, 0)


## ACC-M03-RNG-C13、ACC-M03-RNG-C19、ACC-X-RNG-BOUND-C21
func test_wait_and_trace_switch() -> void:
	var waiting: GameRng = GameRng.create_main(123)
	var explicit: GameRng = GameRng.create_main(123)
	waiting.set_trace(true)
	waiting.idle_draws(12)
	for index: int in range(12):
		explicit.roll(100, &"test.wait")
	assert_eq(waiting.seed_state, explicit.seed_state)
	assert_eq(waiting.trace().size(), 12)
	var entry: RngTraceEntry = waiting.trace()[0]
	assert_eq(entry.source, &"main")
	assert_eq(entry.bound, 100)
	assert_eq(entry.before_state, 123)
	assert_ne(entry.tag, &"")
	waiting.set_trace(false)
	waiting.roll(100, &"test.disabled")
	assert_eq(waiting.trace().size(), 12)
	assert_eq(explicit.trace().size(), 0)


## ACC-M03-RNG-C05、ACC-M03-RNG-C06
func test_sources_are_independent_and_percent_always_draws() -> void:
	var rngs: RngSet = RngSet.new()
	rngs.main = GameRng.create_main(0)
	rngs.story = GameRng.create_story(1)
	assert_false(rngs.main.chance_percent(0, &"test.zero_percent"))
	assert_eq(rngs.main.seed_state, 12345)
	assert_eq(rngs.story.seed_state, 1)
	assert_true(rngs.main.chance_percent(100, &"test.full_percent"))
	assert_ne(rngs.main.seed_state, 12345)


## ACC-M03-RNG-C13
func test_seed_wrap_and_story_trace() -> void:
	var rng: GameRng = GameRng.create_story(-1)
	assert_eq(rng.seed_state, 4294967295)
	rng.set_trace(true)
	# 已核 math-reference-vectors：story 从 FFFFFFFF 消耗一次 R65535。
	assert_eq(rng.roll(65535, &"test.story"), 10100)
	assert_eq(rng.seed_state, 2728883356)
	var entry: RngTraceEntry = rng.trace()[0]
	assert_eq(entry.source, &"story")
	assert_eq(entry.tag, &"test.story")
	assert_eq(entry.before_state, 4294967295)
	assert_eq(entry.after_state, 2728883356)
	assert_eq(entry.value, 10100)
	rng.trace().clear()
	assert_eq(rng.trace().size(), 1)
	rng.seed_state = 4294967296
	assert_eq(rng.seed_state, 0)


func _check_reference(source: String) -> void:
	var text: String = PackFiles.read_text("res://tests/oracles/rng_%s.json" % source)
	var document: Dictionary = JSON.parse_string(text)
	var seed_value: float = document["seed"]
	var seed: int = int(seed_value)
	var rng: GameRng = GameRng.create_main(seed) if source == "main" else GameRng.create_story(seed)
	var events: Array = document["events"]
	assert_eq(events.size(), 1200)
	for event: Dictionary in events:
		var before_value: float = event["before"]
		var bound_value: float = event["bound"]
		var result_value: float = event["value"]
		var after_value: float = event["after"]
		assert_eq(rng.seed_state, int(before_value))
		assert_eq(rng.roll(int(bound_value), &"test.reference"), int(result_value))
		assert_eq(rng.seed_state, int(after_value))
