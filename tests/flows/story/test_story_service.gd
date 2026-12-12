# 需求：REQ-M09-VM   验收：ACC-M09-VM、ACC-X-STORY-STATIC
extends GutTest


## ACC-M09-VM-C04
## ACC-M09-VM-C05
func test_public_63_blocks_personal_and_failed_body_does_not_retry() -> void:
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	state.settings.enabled_option_6 = true
	var events: EventBus = EventBus.new()
	var ctx: FlowContext = FlowContext.new(
		state, null, ScriptedInteraction.new([], fail_test), events, Services.new()
	)
	var service: StoryService = StoryService.new()
	var first: Dictionary = {
		"id": "first",
		"scope": "public",
		"chapter": 0,
		"section": 0,
		"start": "set",
		"trigger": {"kind": "town_context", "params": {}}
	}
	var second: Dictionary = first.duplicate(true)
	second["id"] = "second"
	second["start"] = "unexpected"
	var personal: Dictionary = first.duplicate(true)
	personal["id"] = "personal"
	personal["scope"] = "personal"
	personal["start"] = "unexpected"
	var nodes: Dictionary = {
		"set":
		{
			"op": "assign",
			"target": {"kind": "variable", "name": "v63"},
			"value": {"kind": "literal", "value": 1},
			"value_width_bits": 16,
			"width_bits": 16,
			"successors": ["done"]
		},
		"done": {"op": "end", "successors": []},
		"unexpected": {"op": "say", "text_id": "unexpected", "successors": ["done"]}
	}
	service.scripts = [
		{"pack": "original", "hero_id": -1, "script": {"entries": [first, second], "nodes": nodes}},
		{"pack": "original", "hero_id": 0, "script": {"entries": [personal], "nodes": nodes}}
	]
	var result: FlowResult = await service.run_building_hooks(ctx, 0, 5)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(state.story.public_values[63], 1)
	var finished: Array[String] = []
	for event: GameEvent in events.history():
		if event.type == &"story.event_finished":
			finished.append(event.data["entry"])
	assert_eq(finished, ["first"])


## ACC-M09-VM-C04
## ACC-M09-VM-C10
func test_failed_first_body_is_not_retried_and_extension_rng_is_isolated() -> void:
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	state.settings.enabled_option_6 = true
	var events: EventBus = EventBus.new()
	var ctx: FlowContext = FlowContext.new(
		state, null, ScriptedInteraction.new([], fail_test), events, Services.new()
	)
	var service: StoryService = StoryService.new()
	var first: Dictionary = {
		"id": "reject",
		"scope": "public",
		"chapter": 0,
		"section": 0,
		"start": "bad",
		"trigger": {"kind": "town_context", "params": {}}
	}
	var second: Dictionary = first.duplicate(true)
	second["id"] = "must_not_retry"
	second["start"] = "unexpected"
	var nodes: Dictionary = {
		"bad":
		{
			"op": "assign",
			"target": {"kind": "variable", "name": "v0"},
			"value": {"kind": "reference_value", "variable": "v1", "cases": []},
			"successors": []
		},
		"unexpected": {"op": "say", "text_id": "unexpected", "successors": []}
	}
	service.scripts = [
		{"pack": "original", "hero_id": -1, "script": {"entries": [first, second], "nodes": nodes}}
	]
	var rejected: FlowResult = await service.run_building_hooks(ctx, 0, 5)
	assert_eq(rejected.kind, FlowResult.Kind.CANCELLED)
	var path: Array = rejected.data["path"]
	assert_eq(path, ["bad"])
	var extension: Dictionary = first.duplicate(true)
	extension["id"] = "extension"
	extension["start"] = "random"
	extension["chapter"] = 255
	extension["scope"] = "personal"
	StoryVars.new(state.story, "pack:personal").write("__phase", 255)
	service.scripts = [
		{
			"pack": "pack",
			"hero_id": -1,
			"script":
			{
				"entries": [extension],
				"nodes":
				{
					"random":
					{
						"op": "native",
						"command": "eb",
						"args":
						{"destination": {"kind": "variable", "name": "answer"}, "upper_bound": 9},
						"successors": []
					}
				}
			}
		}
	]
	state.rng.story.seed_state = 345
	state.rng.ext.seed_state = 123
	var expected: GameRng = GameRng.new()
	expected.seed_state = 123
	var number: int = expected.roll(9, &"oracle")
	var result: FlowResult = await service.run_building_hooks(ctx, 2000, 5)
	assert_eq(result.kind, FlowResult.Kind.OK)
	var actual: int = StoryVars.new(state.story, "pack:personal").read("answer")
	assert_eq(actual, number)
	assert_eq(state.rng.story.seed_state, 345)
	assert_eq(state.rng.ext.seed_state, expected.seed_state)


func test_historical_dispatch_seed_warns_until_dos_equivalence_is_proven() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	var ctx: FlowContext = FlowContext.new(
		state,
		data,
		ScriptedInteraction.new([], fail_test),
		events,
		Services.for_state(state, data, events)
	)
	Diagnostics.clear()
	var service: StoryService = StoryService.new()
	service._seed(ctx, "public")
	service._seed(ctx, "personal")
	assert_eq(
		(
			Diagnostics
			. history()
			. filter(
				func(d: Dictionary) -> bool: return d.code == &"story.dispatch_seed_dos_pending"
			)
			. size()
		),
		1
	)
