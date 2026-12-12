# 需求：REQ-M11-PARENT   验收：ACC-M11-PARENT、ACC-X-RNG-BOUND
extends GutTest


func _rng(seed: int) -> RngSet:
	var rng: RngSet = RngSet.new()
	rng.main = GameRng.create_main(seed)
	rng.story = GameRng.create_story(1)
	rng.main.set_trace(true)
	return rng


## ACC-M03-RNG-C19、ACC-X-RNG-BOUND-C02、ACC-X-RNG-BOUND-C16
func test_two_menus_number_and_cancel() -> void:
	var script: ScriptedInteraction = ScriptedInteraction.new(
		[
			{"expect": "first", "choose": 2, "wait_units": 3},
			{"expect": "second", "choose": 1, "wait_units": 2},
			{"expect": "input_number:amount", "choose": 7, "wait_units": 9},
			{"expect": "first", "cancelled": true, "wait_units": 1}
		],
		fail_test
	)
	var rng: RngSet = _rng(0)
	var ui: UiPort = UiPort.new(script, rng)
	var answer: Choice = await ui.choose(MenuSpec.make(&"first"))
	assert_eq(answer.value, 2)
	answer = await ui.choose(MenuSpec.make(&"second"))
	assert_eq(answer.value, 1)
	answer = await ui.input_number(TextRef.of(&"amount"), 0, 10)
	assert_eq(answer.value, 7)
	answer = await ui.choose(MenuSpec.make(&"first"))
	assert_true(answer.cancelled)
	assert_eq(rng.main.trace().size(), 6)
	for entry: RngTraceEntry in rng.main.trace():
		assert_eq(entry.bound, 100)
	assert_eq(script.remaining(), 0)


## ACC-X-RNG-BOUND-C05
func test_new_context_uses_new_random_source() -> void:
	var script: ScriptedInteraction = ScriptedInteraction.new(
		[{"expect": "first", "wait_units": 1}, {"expect": "first", "wait_units": 2}], fail_test
	)
	var old_state: GameState = GameState.from_dict(SyntheticData.state_dict())
	old_state.rng = _rng(3)
	var new_state: GameState = old_state.duplicate_state()
	new_state.rng.main.set_trace(true)
	var old_context: FlowContext = FlowContext.new(
		old_state, null, script, EventBus.new(), Services.new()
	)
	await old_context.ui.choose(MenuSpec.make(&"first"))
	var old_seed: int = old_state.rng.main.seed_state
	var new_context: FlowContext = FlowContext.new(
		new_state, null, script, EventBus.new(), Services.new()
	)
	await new_context.ui.choose(MenuSpec.make(&"first"))
	assert_eq(old_state.rng.main.seed_state, old_seed)
	assert_eq(old_state.rng.main.trace().size(), 1)
	assert_eq(new_state.rng.main.trace().size(), 2)


func test_mismatch_invokes_failure_callback() -> void:
	var failures: Array[String] = []
	var script: ScriptedInteraction = ScriptedInteraction.new(
		[{"expect": "different"}], func(message: String) -> void: failures.append(message)
	)
	var answer: Choice = await script.choose(MenuSpec.make(&"actual"))
	assert_true(answer.cancelled)
	assert_eq(failures.size(), 1)
	assert_eq(script.mismatches.size(), 1)


## ACC-X-RNG-BOUND-C15
func test_confirm_escape_is_no_and_confirm_consumes_r100_per_wait_unit() -> void:
	var script: ScriptedInteraction = ScriptedInteraction.new(
		[
			{"expect": "confirm:question", "cancelled": true, "choose": 1, "wait_units": 9},
			{"expect": "confirm:question", "choose": 7, "wait_units": 3},
			{"expect": "confirm:question", "choose": 0, "wait_units": 4}
		],
		fail_test
	)
	var rng: RngSet = _rng(0)
	var ui: UiPort = UiPort.new(script, rng)
	var answer: Choice = await ui.confirm(TextRef.of(&"question"))
	assert_false(answer.cancelled)
	assert_eq(answer.value, 0)
	answer = await ui.confirm(TextRef.of(&"question"))
	assert_false(answer.cancelled)
	assert_eq(answer.value, 1)
	answer = await ui.confirm(TextRef.of(&"question"))
	assert_false(answer.cancelled)
	assert_eq(answer.value, 0)
	# 中文是/否框 1989C 走 1fea:3EE0 轮询，每单位一次 R100（input-wait-rng.md）：9+3+4。
	var reference: GameRng = GameRng.create_main(0)
	reference.idle_draws(16)
	assert_eq(rng.main.seed_state, reference.seed_state)
	assert_eq(rng.main.trace().size(), 16)
	assert_eq(script.remaining(), 0)
