# 需求：REQ-M09-VM   验收：ACC-M09-VM、ACC-M09-BINDING、ACC-X-STORY-STATIC
extends GutTest


func context(answers: Array[Dictionary] = []) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	return FlowContext.new(
		state,
		data,
		ScriptedInteraction.new(answers, fail_test),
		events,
		Services.for_state(state, data, events)
	)


func v(name: String) -> Dictionary:
	return {"kind": "variable", "name": name}


func lit(value: int) -> Dictionary:
	return {"kind": "literal", "value": value}


func entry() -> Dictionary:
	return {"id": "test", "scope": "personal", "start": "a", "chapter": 0, "section": 0}


## ACC-M09-VM-C21
## ACC-M09-VM-C22
## ACC-M09-VM-C24
func test_all_numeric_operators_and_unsigned_mixed_comparison() -> void:
	var ctx: FlowContext = context()
	var nodes: Dictionary = {
		"a":
		{
			"op": "assign",
			"target": v("v0"),
			"value": lit(65535),
			"width_bits": 16,
			"value_width_bits": 16,
			"successors": ["b"]
		},
		"b":
		{
			"op": "arithmetic",
			"target": v("v0"),
			"value": lit(2),
			"operator": "add",
			"width_bits": 16,
			"successors": ["c"]
		},
		"c":
		{
			"op": "if",
			"condition":
			{
				"left": lit(255),
				"right": lit(256),
				"left_width_bits": 8,
				"right_width_bits": 16,
				"width_bits": 16,
				"operator": "greater_or_equal"
			},
			"successors": ["bad", "d"]
		},
		"d":
		{
			"op": "arithmetic",
			"target": v("v0"),
			"value": lit(0),
			"operator": "divide",
			"width_bits": 16,
			"successors": ["done"]
		},
		"bad":
		{
			"op": "assign",
			"target": v("v1"),
			"value": lit(99),
			"width_bits": 16,
			"value_width_bits": 16,
			"successors": ["done"]
		},
		"done": {"op": "end", "successors": []}
	}
	var result: FlowResult = await EventRunner.new().run(ctx, {"nodes": nodes}, entry())
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(ctx.state.story.personal_values[0], 65535)
	assert_eq(ctx.state.story.personal_values[1], 0)
	var path: Array = result.data.get("path", [])
	assert_eq(path, ["a", "b", "c", "d", "done"])


## RC-242：商会和采购委托答“否”后照常进设施；运送、银行、王宫和别的 E9 答“否”走 F8 仍回门外。
func test_declining_task_abandon_keeps_normal_return() -> void:
	for case: Array in [
		["dos-zh:SNR0.DAT:instruction:000010CD", 0, true],
		["dos-zh:SNR0.DAT:instruction:000010CD", 1, true],
		["dos-zh:SNR0.DAT:instruction:00000527", 0, false],
		["dos-zh:SNR0.DAT:instruction:00000DE0", 0, true],
		["dos-zh:SNR0.DAT:instruction:00000B25", 0, false],
		["dos-zh:SNR0.DAT:instruction:00001328", 0, false],
		["dos-zh:SNR0.DAT:instruction:00002B65", 0, false],
	]:
		var source: String = case[0]
		var choice: int = case[1]
		var ctx: FlowContext = context(
			[{"expect": "confirm:ui:story.confirm_fallback", "choose": choice}]
		)
		var nodes: Dictionary = {
			"a":
			{
				"op": "native",
				"command": "e9",
				"args": {"flag": 1},
				"metadata": {"source_id": source},
				"successors": ["b"]
			},
			"b": {"op": "native", "command": "f8", "args": {}, "successors": ["done"]},
			"done": {"op": "end", "successors": []}
		}
		if choice == 1:
			nodes["a"]["successors"] = ["done"]
		var result: FlowResult = await EventRunner.new().run(ctx, {"nodes": nodes}, entry())
		var normal: bool = result.data.get("normal_return", true)
		var expected: bool = case[2]
		assert_eq(normal, expected, source)


## ACC-M09-VM-C11、ACC-M09-VM-C13、ACC-M09-VM-C31、ACC-M09-VM-C42、ACC-M03-RNG-C08
func test_native_exit_rng_zero_unknown_continues_and_f8() -> void:
	Diagnostics.clear()
	var ctx: FlowContext = context()
	ctx.state.rng.story.seed_state = 123
	var nodes: Dictionary = {
		"a":
		{
			"op": "native",
			"command": "eb",
			"args": {"destination": v("v0"), "upper_bound": 0},
			"successors": ["b"]
		},
		"b": {"op": "native", "command": "f0", "args": {}, "successors": ["c"]},
		"c": {"op": "native", "command": "f1", "args": {}, "successors": ["d"]},
		"d":
		{
			"op": "native",
			"command": "cc",
			"args": {"value": 1},
			"semantics": "needs-research",
			"successors": ["e"]
		},
		"e": {"op": "native", "command": "f8", "args": {}, "successors": ["f"]},
		"f":
		{
			"op": "assign",
			"target": v("v2"),
			"value": lit(7),
			"width_bits": 16,
			"value_width_bits": 16,
			"successors": ["done"]
		},
		"done": {"op": "end", "successors": []}
	}
	var result: FlowResult = await EventRunner.new().run(ctx, {"nodes": nodes}, entry())
	assert_eq(ctx.state.rng.story.seed_state, 123)
	assert_eq(ctx.state.story.personal_phase, 1)
	assert_eq(ctx.state.story.personal_values[2], 7)
	var normal: bool = result.data.get("normal_return", true)
	assert_false(normal)
	assert_true(
		Diagnostics.history().any(
			func(d: Dictionary) -> bool: return d.code == &"story.needs_research"
		)
	)


## ACC-M09-VM-C14
func test_say_choose_service_and_ending_do_not_commit_delayed_requests() -> void:
	var ctx: FlowContext = context(
		[{"expect": "show_text:test:hello"}, {"expect": "story.choice", "choose": 5}]
	)
	var nodes: Dictionary = {
		"a": {"op": "say", "text_id": "test:hello", "successors": ["b"]},
		"b":
		{
			"op": "choose",
			"options": [{"text_id": "test:yes", "value": 5}],
			"target": v("answer"),
			"successors": ["c"]
		},
		"c":
		{
			"op": "call_service",
			"service": "EconomyService",
			"method": "add_money",
			"args": {"delta": 100, "source": "test"},
			"successors": ["d"]
		},
		"d": {"op": "native", "command": "f1", "args": {}, "successors": ["e"]},
		"e":
		{
			"op": "native",
			"command": "f4",
			"args": {"hero": {"kind": "hero", "_id": 0}},
			"successors": []
		}
	}
	var result: FlowResult = await EventRunner.new().run(ctx, {"nodes": nodes}, entry())
	assert_eq(result.kind, FlowResult.Kind.GAME_OVER)
	assert_eq(result.value, 0)
	var reason: String = result.data.get("reason", "")
	assert_eq(reason, "ending")
	var endings: Array[GameEvent] = ctx.events.history().filter(
		func(e: GameEvent) -> bool: return e.type == &"story.ending"
	)
	assert_eq(endings.size(), 1)
	assert_eq(endings[0].data, {"hero": 0, "kind": 0})
	assert_eq(ctx.state.player.money, 10100)
	assert_eq(ctx.state.story.personal_phase, 0)
	var answer: int = StoryVars.new(ctx.state.story, "personal").read("answer")
	assert_eq(answer, 5)


## ACC-M09-VM-C29
## ACC-M09-VM-C34
## ACC-M09-BINDING-C05
func test_formatted_name_keeps_text_identity_and_cash_scaling_width() -> void:
	var ctx: FlowContext = context()
	ctx.state.player.money = 4294957296
	var runner: EventRunner = EventRunner.new()
	runner.text_entries = {"test:new-name": {"text": "新名", "controls": []}}
	runner.text_service = TextService.new()
	runner.text_service._packages = {"zh_Hans": runner.text_entries}
	var nodes: Dictionary = {
		"a":
		{  # s32=-10000，不能按无符号除。
			"op": "native",
			"command": "d4",
			"args": {"text_id": "test:new-name"},
			"successors": ["b"]
		},
		"b":
		{
			"op": "native",
			"command": "dc",
			"args":
			{
				"target": v("v0"),
				"entity": {"kind": "person", "_id": 0},
				"view":
				{
					"owner_policy": "capture_entity",
					"parts": [{"field": "Person.first_name_text_id", "value_kind": "text"}]
				}
			},
			"successors": ["c"]
		},
		"c":
		{
			"op": "assign_text",
			"target":
			{
				"kind": "reference_value",
				"variable": "v0",
				"cases":
				[
					{
						"when_fields": ["Person.first_name_text_id"],
						"projection":
						{
							"kind": "field_text",
							"parts": [{"field": "Person.first_name_text_id", "value_kind": "text"}]
						}
					}
				]
			},
			"value": {"kind": "state", "name": "formatted_text"},
			"successors": ["d"]
		},
		"d":
		{"op": "native", "command": "ea", "args": {"destination": v("v1")}, "successors": ["done"]},
		"done": {"op": "end", "successors": []}
	}
	var result: FlowResult = await runner.run(ctx, {"nodes": nodes}, entry())
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(ctx.state.person(0).first_name_text_id, "test:new-name")
	assert_eq(ctx.state.story.personal_values[1], 65535)


## ACC-M09-VM-C11、ACC-M09-VM-C12、ACC-M03-LIFETIME-C07
func test_f2_stops_successor_but_applies_f0_before_f1_and_clears_flags() -> void:
	var ctx: FlowContext = context()
	ctx.state.story.personal_phase = 0x0403
	var bank: StoryVars = StoryVars.new(ctx.state.story, "personal")
	bank.set_flag("flag_3", true)
	var nodes: Dictionary = {
		"a": {"op": "native", "command": "f1", "args": {}, "successors": ["b"]},
		"b": {"op": "native", "command": "f0", "args": {}, "successors": ["c"]},
		"c": {"op": "end", "successors": ["bad"]},
		"bad": {"op": "assign", "target": v("v0"), "value": lit(99), "successors": []}
	}
	var result: FlowResult = await EventRunner.new().run(ctx, {"nodes": nodes}, entry())
	assert_eq(result.kind, FlowResult.Kind.OK)
	var path: Array = result.data.path
	assert_eq(path, ["a", "b", "c"])
	assert_eq(ctx.state.story.personal_phase, 4, "节先推进再章清节；若反过来会是0x104")
	var value: int = bank.read("v0")
	assert_eq(value, 0)
	assert_false(bank.flag("flag_3"))


## ACC-M09-VM-C42
func test_unwired_native_diagnostic_once_per_command_across_runs() -> void:
	var ctx: FlowContext = context()
	var runner: EventRunner = EventRunner.new()
	var nodes: Dictionary = {
		# #250后D1已有领域接线；FC仍为未核原生。
		"a": {"op": "native", "command": "fc", "args": {}, "successors": ["b"]},
		"b": {"op": "native", "command": "fc", "args": {}, "successors": ["c"]},
		"c": {"op": "native", "command": "fc", "args": {}, "successors": []}
	}
	Diagnostics.clear()
	await runner.run(ctx, {"nodes": nodes}, entry())
	await runner.run(ctx, {"nodes": nodes}, entry())
	assert_eq(Diagnostics.history().size(), 1)
	var first: String = Diagnostics.history()[0].data.command
	assert_eq(first, "fc")


## ACC-M09-VM-C32、ACC-M03-RNG-C07
func test_ec_ed_signed_seed_write_and_unsigned_word_read_without_roll() -> void:
	var ctx: FlowContext = context()
	ctx.rng.story.set_trace(true)
	var nodes: Dictionary = {
		"a": {"op": "native", "command": "ec", "args": {"value": lit(65534)}, "successors": ["b"]},
		"b": {"op": "native", "command": "ed", "args": {"destination": v("v5")}, "successors": []}
	}
	await EventRunner.new().run(ctx, {"nodes": nodes}, entry())
	assert_eq(ctx.rng.story.seed_state, 4294966784)
	assert_eq(ctx.state.story.personal_values[5], 65534)
	assert_eq(ctx.rng.story.trace().size(), 0)


## ACC-M09-VM-C28
func test_c9_builds_three_options_and_cancel_writes_255_then_continues() -> void:
	var ctx: FlowContext = context([{"expect": "test:choices", "cancelled": true}])
	var runner: EventRunner = EventRunner.new()
	runner.text_service = TextService.new()
	runner.text_service._packages = {
		"zh_Hans":
		{
			"test:choices":
			{
				"text": "甲\n乙\n丙",
				"controls": [{"kind": "NEWLINE", "at": 1}, {"kind": "NEWLINE", "at": 3}]
			}
		}
	}
	var nodes: Dictionary = {
		"a":
		{
			"op": "native",
			"command": "c9",
			"args": {"text_id": "test:choices", "destination": v("v2")},
			"successors": ["b"]
		},
		"b": {"op": "end", "successors": []}
	}
	var result: FlowResult = await runner.run(ctx, {"nodes": nodes}, entry())
	var ui: ScriptedInteraction = ctx.ui._interaction
	assert_eq(result.kind, FlowResult.Kind.OK)
	var path: Array = result.data.path
	assert_eq(path, ["a", "b"])
	assert_eq(ui.menus[0].options.size(), 3)
	for i: int in 3:
		assert_eq(ui.menus[0].options[i].label.line, i)
	assert_eq(ctx.state.story.personal_values[2], 255)


class ReplacingChoice:
	extends FacilityInteraction
	var ctx: FlowContext

	func choose(_menu: MenuSpec) -> Choice:
		ctx.services = Services.for_state(ctx.state, ctx.data, ctx.events)
		return Choice.answer(1)

	func confirm(_ref: TextRef) -> Choice:
		ctx.services = Services.for_state(ctx.state, ctx.data, ctx.events)
		return Choice.answer(1)


## ACC-M09-VM-C17、ACC-X-RNG-BOUND-C05
func test_menu_service_replacement_stops_answer_write_before_runner_exit() -> void:
	for command: String in ["choose", "c9", "e9"]:
		var ctx: FlowContext = context()
		var ui: ReplacingChoice = ReplacingChoice.new()
		ui.ctx = ctx
		ctx.ui = UiPort.new(ui, ctx.rng)
		var runner: EventRunner = EventRunner.new()
		runner.text_service = TextService.new()
		runner.text_service._packages = {
			"zh_Hans": {"test:choices": {"text": "测试", "controls": []}}
		}
		var nodes: Dictionary = {
			"a":
			{
				"op": "choose",
				"options": [{"text_id": "test:choices", "value": 1}],
				"target": v("v2"),
				"successors": ["b"]
			},
			"b": {"op": "end", "successors": []}
		}
		if command == "c9":
			nodes["a"] = {
				"op": "native",
				"command": "c9",
				"args": {"text_id": "test:choices", "destination": v("v2")},
				"successors": ["b"]
			}
		elif command == "e9":
			nodes["a"] = {
				"op": "native",
				"command": "c8",
				"args": {"text_id": "test:choices"},
				"successors": ["confirm"]
			}
			nodes["confirm"] = {
				"op": "native", "command": "e9", "args": {"flag": 2}, "successors": ["b"]
			}
		var result: FlowResult = await runner.run(ctx, {"nodes": nodes}, entry())
		assert_eq(result.kind, FlowResult.Kind.LOAD_REQUESTED)
		assert_eq(ctx.state.story.personal_values[2], 0)
		assert_false(StoryVars.new(ctx.state.story, "personal").flag("flag_2"))
		ui.ctx = null
