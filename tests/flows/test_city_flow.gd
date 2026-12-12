# 需求：REQ-M05-CITY   验收：ACC-M05-CITY、ACC-M04-COST、ACC-M05-SEAMS
extends GutTest

const WalkInput = preload("res://tests/support/city_walk_fixture_input.gd")


class InterruptingStory:
	extends StoryService

	func run_port_entry_hooks(_ctx: FlowContext, _port_id: int) -> FlowResult:
		return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)


func context(answers: Array[Dictionary]) -> FlowContext:
	var input: WalkInput = WalkInput.new(answers, fail_test)
	var ctx: FlowContext = FlowContext.new(
		GameState.from_dict(SyntheticData.state_dict()),
		GameData.load_from(CityFixture.package()),
		input,
		EventBus.new(),
		Services.new()
	)
	input.bind_context(ctx)
	return ctx


## ACC-M04-COST-C14、ACC-X-TIME-SEAM-C01、ACC-M05-CITY-C17
## ACC-M05-CITY-C18、ACC-M05-SEAMS-C01、ACC-M05-SEAMS-C12
func test_harbor_is_building_preserves_return_position_and_hook_once() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "city_input", "action": "move", "choose": 0},
			{"expect": "city_input", "stop_walk": true}
		]
	)
	var service: CityService = CityService.new()
	Diagnostics.clear()
	var result: CityExit = await service.run_walk(ctx, 0)
	assert_eq(result.kind, CityExit.Kind.BUILDING)
	assert_eq(result.building_id, 3)
	assert_eq(service.get_walk_state().position(), Vector2i(30, 30))
	var seed_before: int = ctx.rng.main.seed_state
	assert_eq(service.begin_visit(ctx, false).ticks, 0)
	assert_eq(ctx.rng.main.seed_state, seed_before)
	assert_eq(service.get_walk_state().position(), Vector2i(30, 30))
	var visit: ActionCost = service.begin_visit(ctx, true)
	assert_true(visit.ticks >= 2 and visit.ticks <= 4)
	assert_eq(service.get_walk_state().position(), Vector2i(30, 31))
	result = await service.run_walk(ctx, 0)
	assert_eq(result.kind, CityExit.Kind.INTERRUPTED)
	var hook_warnings: int = 0
	for entry: Dictionary in Diagnostics.history():
		if entry["code"] == &"city.story_hooks_unwired":
			hook_warnings += 1
	assert_eq(hook_warnings, 1)
	ctx.services.calendar = CalendarService.new(ctx.state)
	result = await service.leave_port(
		ctx, ActionCost.make(ActionCost.Kind.CITY_BUILDING, 3, &"port")
	)
	assert_eq(result.kind, CityExit.Kind.TO_SEA)
	assert_eq(ctx.state.calendar.tick, 3)
	assert_null(service.get_walk_state())


## ACC-M05-CITY-C19
func test_entry_interrupt_and_null_calendar_skip() -> void:
	var ctx: FlowContext = context([])
	ctx.services.story = InterruptingStory.new()
	var service: CityService = CityService.new()
	var result: CityExit = await service.run_walk(ctx, 0)
	assert_eq(result.kind, CityExit.Kind.INTERRUPTED)
	assert_eq(result.flow_result.kind, FlowResult.Kind.LOAD_REQUESTED)
	result = await service.leave_port(
		ctx, ActionCost.make(ActionCost.Kind.CITY_BUILDING, 2, &"test")
	)
	assert_eq(result.kind, CityExit.Kind.TO_SEA)
	assert_eq(ctx.state.calendar.tick, 0)


## ACC-M05-CITY-C20
func test_map_payload_copy_and_hash_rejection() -> void:
	var path: String = CityFixture.package()
	var data: GameData = GameData.load_from(path)
	assert_not_null(data)
	var map: CityMapDef = data.city_map(0)
	map.tiles[0] = 200
	assert_eq(data.city_map(0).tiles[0], 0)
	var file: FileAccess = FileAccess.open(path.path_join("maps/city/000.json"), FileAccess.WRITE)
	file.store_string("{}")
	file.close()
	assert_null(GameData.load_from(path))


## ACC-M05-CITY-C18
func test_real_story_port_hook_runs_before_first_city_input_only_once() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "show_text:test:arrival"},
			{"expect": "city_input", "stop_walk": true},
			{"expect": "city_input", "stop_walk": true}
		]
	)
	var story: StoryService = StoryService.new()
	story.scripts = [
		{
			"pack": "test_pack",
			"hero_id": -1,
			"script":
			{
				"entries":
				[
					{
						"id": "arrival",
						"scope": "public",
						"chapter": 0,
						"section": 0,
						"start": "say",
						"trigger":
						{"kind": "port_entry", "params": {"port": {"kind": "port", "_id": 0}}}
					}
				],
				"nodes": {"say": {"op": "say", "text_id": "test:arrival", "successors": []}}
			}
		}
	]
	ctx.services.story = story
	var city: CityService = CityService.new()
	await city.run_walk(ctx, 0)
	await city.run_walk(ctx, 0)
	var count: int = 0
	for event: GameEvent in ctx.events.history():
		if event.type == &"story.event_started":
			count += 1
	assert_eq(count, 1)


## ACC-M05-CITY-C15
## ACC-M05-SEAMS-C01
func test_entry_date_gate_rejects_byte_240_fields_but_ignores_year() -> void:
	for field: String in ["month", "day", "tick"]:
		var ctx: FlowContext = context([])
		ctx.state.calendar.set(field, 240)
		var service: CityService = CityService.new()
		Diagnostics.clear()
		var before: Dictionary = ctx.state.to_dict()
		var result: CityExit = await service.run_walk(ctx, 0)
		assert_eq(result.kind, CityExit.Kind.INTERRUPTED, field)
		assert_eq(result.flow_result.kind, FlowResult.Kind.CANCELLED)
		assert_null(service.get_walk_state(), "门前不初始化城市会话")
		assert_eq(ctx.state.to_dict(), before)
		var code: StringName = Diagnostics.history()[-1].code
		assert_eq(code, &"city.invalid_entry_date")
	var ctx: FlowContext = context([{"expect": "city_input", "stop_walk": true}])
	ctx.state.calendar.year_offset = 255
	ctx.state.calendar.month = 239
	var service: CityService = CityService.new()
	await service.run_walk(ctx, 0)
	assert_not_null(service.get_walk_state(), "年份不参与，239仍通过入口门")


## ACC-M05-CITY-C25、ACC-M04-COST-C16、ACC-M05-SEAMS-C15
func test_walking_costs_no_time_and_walk_session_is_not_saved() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "city_input", "action": "move", "choose": 1},
			{"expect": "city_input", "action": "move", "choose": 1},
			{"expect": "city_input", "action": "move", "choose": 2},
			{"expect": "city_input", "stop_walk": true},
			{"expect": "city_input", "stop_walk": true}
		]
	)
	ctx.services.calendar = CalendarService.new(ctx.state)
	var service: CityService = CityService.new()
	var before: Dictionary = ctx.state.to_dict()
	var result: CityExit = await service.run_walk(ctx, 0)
	assert_eq(result.kind, CityExit.Kind.INTERRUPTED)
	assert_eq(service.get_walk_state().position(), Vector2i(32, 32))
	var after: Dictionary = ctx.state.to_dict()
	var calendar_after: Dictionary = after.calendar
	var calendar_before: Dictionary = before.calendar
	assert_eq(calendar_after, calendar_before, "行走、碰撞与闲置不按步消耗游戏时间")
	# 漫步会话（坐标/相位/人物/提示计数）不在存档状态里；人物更新只推进随机。
	after.erase("rng")
	before.erase("rng")
	assert_eq(after, before)
	# 读档或新到港由K13 reset，城市从港口入口重新开始。
	service.reset()
	await service.run_walk(ctx, 0)
	assert_eq(service.get_walk_state().position(), Vector2i(30, 31))
	assert_eq(service.get_walk_state().prompt_counter, 10)
