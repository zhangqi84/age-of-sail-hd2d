# 验收：无（RC-231 商会委托是店员对白，不发剧情开始、结束事件，画面留在设施里）
extends GutTest


func _script() -> Dictionary:
	return {
		"entries":
		[
			{
				"id": "e",
				"chapter": 0,
				"section": 0,
				"scope": "public",
				"start": "",
				"trigger": {"kind": "town_context", "params": {"activity": "town_activity_6"}},
				"metadata": {"selector": 6}
			}
		],
		"nodes": {},
		"reference_addresses": {}
	}


func _run(in_facility: bool) -> Array[StringName]:
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var events: EventBus = EventBus.new()
	var seen: Array[StringName] = []
	events.emitted.connect(func(event: GameEvent) -> void: seen.append(event.type))
	var ctx: FlowContext = FlowContext.new(state, data, null, events, Services.new())
	var runner: EventRunner = EventRunner.new()
	runner.in_facility = in_facility
	var script: Dictionary = _script()
	var entries: Array = script["entries"]
	var entry: Dictionary = entries[0]
	await runner.run(ctx, script, entry)
	return seen


func test_story_events_only_outside_facility_dialogue() -> void:
	var story: Array[StringName] = await _run(false)
	assert_true(&"story.event_started" in story, "普通剧情照旧发开始事件")
	assert_true(&"story.event_finished" in story)
	var guild: Array[StringName] = await _run(true)
	assert_false(&"story.event_started" in guild, "店员对白不让设施让出画面")
	assert_false(&"story.event_finished" in guild)
