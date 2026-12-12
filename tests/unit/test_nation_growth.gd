# 需求：REQ-M08-NATION   验收：ACC-M08-NATION
extends GutTest


func context() -> FlowContext:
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


## ACC-M08-NATION-C48
func test_level_schema_byte_and_reject_outside_atomically() -> void:
	var ctx: FlowContext = context()
	assert_true(ctx.services.fleet.commit_world_person(1, {"nav_level": 255, "battle_level": 255}))
	assert_not_null(GameState.from_dict(ctx.state.to_dict()))
	assert_false(ctx.services.fleet.commit_world_person(1, {"nav_level": 256, "battle_level": 0}))
	assert_eq(ctx.state.person(1).battle_level, 255)


## ACC-M08-NATION-C39
func test_catchup_above100_and_full_attribute_draws() -> void:
	var ctx: FlowContext = context()
	for person: Person in ctx.state.persons:
		person.nav_level = 100
		person.battle_level = 100
	var rival: Person = ctx.state.person(1)
	rival.nav_level = 99
	rival.battle_level = 99
	rival.leadership = 100
	var sequence: Array[int] = [1]
	sequence.append_array([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
	sequence.append(1)
	var rng: TestSequenceRng = TestSequenceRng.new(sequence)
	NationGrowth.run(ctx, rng)
	assert_eq([rival.nav_level, rival.battle_level], [102, 101])
	assert_eq(rng.bounds.size(), 1 + 3 * 4 + 1 + 2 * 3)
	assert_eq(rival.leadership, 100)
	assert_not_null(GameState.from_dict(ctx.state.to_dict()))
	# 等级255的通用经验门槛与装备索引有自己的既有封顶，不越界/不降级。
	rival.nav_level = 255
	rival.battle_level = 255
	assert_eq(GrowthRules.add(rival, &"navigation", 32767, rng), 0)
	assert_eq(rival.nav_level, 255)
	assert_eq(GrowthRules.threshold(255), GrowthRules.threshold(18))


## ACC-M08-NATION-C39
func test_byte_wrap_and_sailor60_pointer_split() -> void:
	var ctx: FlowContext = context()
	for person: Person in ctx.state.persons:
		person.nav_level = 255
		person.battle_level = 255
	ctx.state.person(6).nav_level = 254
	ctx.state.person(60).leadership = 0
	var before: int = ctx.state.person(6).leadership
	var rng: TestSequenceRng = TestSequenceRng.new([1, 2, 0, 0, 0, 2, 0, 0, 0, 2])
	NationGrowth.run(ctx, rng)
	assert_eq(ctx.state.person(6).nav_level, 1, "254 + delta3写BYTE")
	assert_eq(ctx.state.person(60).nav_level, 255, "60级别不被修正为合理实现")
	assert_eq(ctx.state.person(60).leadership, 6)
	assert_eq(ctx.state.person(6).leadership, before)
	assert_eq(rng.bounds.size(), 13)
	assert_not_null(GameState.from_dict(ctx.state.to_dict()))
