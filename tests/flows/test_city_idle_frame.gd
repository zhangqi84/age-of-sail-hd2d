# 需求：REQ-M05-CITY   验收：ACC-M05-CITY
# 城市空闲帧：中文1fea:BAC6无输入时BC39以AX=FFFF调用B469，主角不动也更新人物（docs/research/city-idle-frame.md）。
extends GutTest

const WalkInput = preload("res://tests/support/city_walk_fixture_input.gd")
const FRAMES: int = 20


func context(answers: Array[Dictionary]) -> FlowContext:
	var input: WalkInput = WalkInput.new(answers, fail_test)
	var ctx: FlowContext = FlowContext.new(
		GameState.from_dict(SyntheticData.state_dict()),
		GameData.load_from(SyntheticData.write_package()),
		input,
		EventBus.new(),
		Services.new()
	)
	input.bind_context(ctx)
	return ctx


func idle_answers(frames: int) -> Array[Dictionary]:
	var answers: Array[Dictionary] = []
	for index: int in frames:
		answers.append({"expect": "city_input", "action": "idle", "wait_units": 8})
	answers.append({"expect": "city_input", "stop_walk": true})
	return answers


## 主角站在门格上，四个路人围在旁边；门格判定只在走步帧发生。
func walk_at_door() -> CityWalkState:
	var walk: CityWalkState = CityWalkState.new()
	walk.port_id = 0
	walk.map = CityMapDef.new()
	walk.map.tiles.resize(96 * 96)
	walk.map.tiles.fill(0)
	walk.map.collision_meta = [0, 10, 20, 30]
	walk.map.doors = [{"building_id": 5, "x": 40, "y": 40}]
	walk.relative = Vector2i(40, 40)
	var spots: Array[Vector2i] = [
		Vector2i(40, 37), Vector2i(43, 40), Vector2i(40, 43), Vector2i(37, 40)
	]
	for slot: int in spots.size():
		var actor: CityActor = CityActor.new()
		actor.slot = slot
		actor.direction = slot
		actor.position = spots[slot]
		walk.actors.append(actor)
	return walk


func positions(walk: CityWalkState) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for actor: CityActor in walk.actors:
		result.append(actor.position)
	return result


func count_events(ctx: FlowContext, type: StringName) -> int:
	var count: int = 0
	for event: GameEvent in ctx.events.history():
		if event.type == type:
			count += 1
	return count


## ACC-M05-CITY-C31
## 每个空闲帧等同一次 CityActorRules.update：人物位置、帧和主域随机与直接调用逐次一致；
## 主角不动、不判门（站在门格上也不进建筑），只发 city.idle。
func test_idle_frames_update_actors_like_direct_b469_without_step_or_door() -> void:
	var ctx: FlowContext = context(idle_answers(FRAMES))
	ctx.state.calendar.tick = 12
	var walk: CityWalkState = walk_at_door()
	var reference: CityWalkState = walk_at_door()
	var reference_rng: GameRng = GameRng.create_main(ctx.rng.main.seed_state)
	var start: Array[Vector2i] = positions(walk)
	var result: CityExit = await CityWalkFlow.new().run(ctx, walk)
	for frame: int in FRAMES:
		reference.daylight = true
		CityActorRules.update(reference, reference.map, reference_rng)
	assert_eq(result.kind, CityExit.Kind.INTERRUPTED)
	assert_eq(walk.position(), Vector2i(40, 40))
	assert_eq(positions(walk), positions(reference))
	assert_ne(positions(walk), start, "二十帧内至少有路人走动")
	for index: int in walk.actors.size():
		assert_eq(walk.actors[index].frame, reference.actors[index].frame)
		assert_eq(walk.actors[index].direction, reference.actors[index].direction)
	assert_eq(ctx.rng.main.seed_state, reference_rng.seed_state)
	assert_eq(count_events(ctx, &"city.idle"), FRAMES)
	assert_eq(count_events(ctx, &"city.moved"), 0)
	assert_eq(count_events(ctx, &"city.door"), 0)


## ACC-M05-CITY-C31
## 夜间空闲帧照 B47B 重置人物初态，零随机。
func test_night_idle_frame_resets_actors_without_random() -> void:
	var ctx: FlowContext = context(idle_answers(3))
	ctx.state.calendar.tick = 0
	var walk: CityWalkState = walk_at_door()
	var before: int = ctx.rng.main.seed_state
	await CityWalkFlow.new().run(ctx, walk)
	assert_eq(ctx.rng.main.seed_state, before)
	assert_eq(walk.actors.size(), 8)
	assert_false(walk.daylight)


## ACC-M05-CITY-C31
## 空闲帧本身就是城市等待：UiPort 不按 wait_units 另取随机，也不发未核诊断。
func test_ui_port_does_not_consume_or_warn_for_idle_frames() -> void:
	Diagnostics.clear()
	var ctx: FlowContext = context(idle_answers(0))
	var input: WalkInput = WalkInput.new(
		[{"expect": "city_input", "action": "idle", "wait_units": 8}], fail_test
	)
	var ui: UiPort = UiPort.new(input, ctx.rng)
	ctx.rng.main.set_trace(true)
	var command: CityCommand = await ui.city_input()
	assert_eq(command.action, &"idle")
	assert_eq(ctx.rng.main.trace().size(), 0)
	for entry: Dictionary in Diagnostics.history():
		var code: StringName = entry["code"]
		assert_ne(code, &"ui.wait_unverified")


## ACC-M05-CITY-C31
## 帧长：CA4 bit01 置位取 8 个 F1 单位；FMDRV 一单位 4096×256/(1193182×53) 秒。
func test_idle_frame_period_matches_fmdrv_timer() -> void:
	assert_eq(CityActorRules.IDLE_FRAME_UNITS, 8)
	@warning_ignore("integer_division")
	var expected: int = 8 * 4096 * 256 * 1000 / (1193182 * 53)
	assert_eq(CityActorRules.IDLE_FRAME_MSEC, expected)
	assert_eq(CityActorRules.IDLE_FRAME_MSEC, 132)
