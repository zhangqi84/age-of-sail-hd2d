# 需求：REQ-M09-ROUTES   验收：ACC-M09-ROUTES、ACC-X-STORY-STATIC
extends GutTest


func test_three_original_entries_against_independent_paths() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		pending("本机原版生成数据未配置；不计为通过")
		return
	var data: GameData = GameData.load_from(directory)
	assert_not_null(data)
	if data == null:
		return
	var oracle: Dictionary = JSON.parse_string(
		PackFiles.read_text("res://tests/oracles/story/entry_replay.json")
	)
	var package: Dictionary = JSON.parse_string(
		PackFiles.read_text(directory.path_join("text/zh_hant.json"))
	)
	var runner: EventRunner = EventRunner.new()
	runner.text_entries = package["entries"]
	runner.text_service = TextService.load_from(directory.path_join("text"))
	for case: Dictionary in oracle["cases"]:
		var script_id: String = case["script"]
		var script: Dictionary = JSON.parse_string(
			PackFiles.read_text(directory.path_join("events/" + script_id + ".json"))
		)
		var entry: Dictionary = {}
		for candidate: Dictionary in script["entries"]:
			if candidate["id"] == case["entry"]:
				entry = candidate
		assert_false(entry.is_empty())
		var state: GameState = GameState.from_dict(data.initial_state())
		state.story.personal_flags.fill(false)
		for index: int in case["flags"]:
			state.story.personal_flags[index] = true
		var answers: Array[Dictionary] = []
		for answer: Dictionary in case["answers"]:
			answers.append(answer)
		var interaction: ScriptedInteraction = ScriptedInteraction.new(answers, fail_test)
		var events: EventBus = EventBus.new()
		var ctx: FlowContext = FlowContext.new(
			state, data, interaction, events, Services.for_state(state, data, events)
		)
		var result: FlowResult = await runner.run(ctx, script, entry)
		assert_eq(result.kind, FlowResult.Kind.OK)
		var actual: Array = result.data.get("path", [])
		var expected: Array = case["path"]
		assert_eq(actual, expected)
		assert_eq(interaction.remaining(), 0)
		assert_true(interaction.mismatches.is_empty())
