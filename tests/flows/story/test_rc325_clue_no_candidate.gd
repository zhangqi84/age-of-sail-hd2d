# 验收：无（RC-325 DEC-DEFECTS 登记：原版 MAIN 32D25..32E68 候选为空时无限重抽卡死，现在取消并留 v17 下次重抽）
# 商会线索抽水手：79..119 号水手没有一人在抽中的半区港口时，只取一次半区随机就取消，不进抽人循环。
extends GutTest


func test_clue_without_candidate_cancels_after_half_roll_and_keeps_v17_unset() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	var ctx: FlowContext = FlowContext.new(
		state,
		data,
		ScriptedInteraction.new([], fail_test),
		events,
		Services.for_state(state, data, events, StoryService.new())
	)
	state.story.public_values[6] = 11
	state.story.public_values[16] = 0
	state.story.public_values[17] = 255
	state.story.public_values[18] = 90
	state.story.public_values[23] = 0
	for raw: int in range(79, 120):
		var person: Person = state.person(raw)
		if person != null:
			person.port_id = -1
	var rng: TestSequenceRng = TestSequenceRng.new([0])
	ctx.rng.main = rng
	ctx.ui = UiPort.new(ScriptedInteraction.new([], fail_test), ctx.rng)
	var result: FlowResult = await TaskNativeFlow.guild_help(ctx, 0)
	assert_eq(result.kind, FlowResult.Kind.CANCELLED, "候选为空时取消，不卡死")
	assert_eq(state.story.public_values[17], 255, "v17 不写，下次到线索港重抽")
	assert_eq(rng.bounds, [1], "只取半区一次，不进抽人循环")
