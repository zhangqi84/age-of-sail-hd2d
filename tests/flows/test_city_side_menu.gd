# 需求：REQ-M05-CITY   验收：ACC-M05-CITY
# #189 侧栏输入行8..11共同返回合同：menu-table.json#MOD05:DOS-EN:MENU:0..3、mod05-city.md。
extends GutTest

const WalkInput = preload("res://tests/support/city_walk_fixture_input.gd")

var calls: Array[int] = []
var next_result: FlowResult
var mutate: Callable = Callable()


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
	ctx.state.world.current_port_id = 0  # 合成存档默认在海上；侧栏合同要求港内。
	return ctx


## 港0的入港点在门3(30,30)下一格；不放人物，避免人物随机干扰位置断言。
func walk(ctx: FlowContext, at: Vector2i = Vector2i(30, 31)) -> CityWalkState:
	var state: CityWalkState = CityWalkRules.enter(ctx.data.city_map(0), 0)
	state.relative = at - state.camera
	return state


func flow_with(indices: Array[int]) -> CityWalkFlow:
	var flow: CityWalkFlow = CityWalkFlow.new()
	for index: int in indices:
		flow.side_menus[index] = handler.bind(index)
	return flow


func handler(ctx: FlowContext, index: int) -> FlowResult:
	calls.append(index)
	if mutate.is_valid():
		mutate.call(ctx)
	return next_result


func before_each() -> void:
	calls.clear()
	next_result = FlowResult.make(FlowResult.Kind.CANCELLED, 0xFF)
	mutate = Callable()
	Diagnostics.clear()


func moved_count(ctx: FlowContext) -> int:
	var count: int = 0
	for event: GameEvent in ctx.events.history():
		if event.type == &"city.moved":
			count += 1
	return count


## ACC-M05-CITY-C27
func test_menu_return_keeps_held_direction_and_moves_once() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "city_input", "action": "move", "choose": 1},
			{"expect": "city_input", "action": "side_menu", "choose": 2},
			{"expect": "city_input", "action": "side_menu", "choose": 0},
			{"expect": "city_input", "stop_walk": true}
		]
	)
	var state: CityWalkState = walk(ctx)
	var flow: CityWalkFlow = flow_with([0, 2])
	var result: CityExit = await flow.run(ctx, state)
	assert_eq(result.kind, CityExit.Kind.INTERRUPTED)
	assert_eq(calls, [2, 0] as Array[int])
	# 子菜单CANCELLED/返回值0xFF都不清方向：每次返回各沿东向再走一格。
	assert_eq(state.position(), Vector2i(33, 31))
	assert_eq(state.direction, 1)
	assert_eq(moved_count(ctx), 3)


## ACC-M05-CITY-C27
func test_ok_return_value_is_not_city_cost_or_direction() -> void:
	next_result = FlowResult.make(FlowResult.Kind.OK, 3)
	var ctx: FlowContext = context(
		[
			{"expect": "city_input", "action": "move", "choose": 3},
			{"expect": "city_input", "action": "side_menu", "choose": 3},
			{"expect": "city_input", "stop_walk": true}
		]
	)
	var state: CityWalkState = walk(ctx)
	var tick: int = ctx.state.calendar.tick
	await flow_with([3]).run(ctx, state)
	assert_eq(state.position(), Vector2i(28, 31), "AL=FF：返回值3不作方向，仍沿西向")
	assert_eq(state.direction, 3)
	assert_eq(ctx.state.calendar.tick, tick, "城市循环不把子菜单返回值当成本")


## ACC-M05-CITY-C27
func test_no_held_direction_means_no_move_and_no_random() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "city_input", "action": "side_menu", "choose": 1},
			{"expect": "city_input", "stop_walk": true}
		]
	)
	var state: CityWalkState = walk(ctx)
	var seed_before: int = ctx.rng.main.seed_state
	await flow_with([1]).run(ctx, state)
	assert_eq(calls, [1] as Array[int])
	assert_eq(state.position(), Vector2i(30, 31), "DI进入循环时为0，菜单返回不移动")
	assert_eq(moved_count(ctx), 0)
	assert_eq(ctx.rng.main.seed_state, seed_before)


## ACC-M05-CITY-C27
func test_invalid_move_value_does_not_replace_held_direction() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "city_input", "action": "move", "choose": 2},
			{"expect": "city_input", "action": "move", "choose": 7},
			{"expect": "city_input", "action": "side_menu", "choose": 0},
			{"expect": "city_input", "stop_walk": true}
		]
	)
	var state: CityWalkState = walk(ctx)
	await flow_with([0]).run(ctx, state)
	assert_eq(state.position(), Vector2i(30, 33), "方向行只产生1..4，越界值不改DI")


## ACC-M05-CITY-C27
func test_port_ff_exits_before_move() -> void:
	mutate = func(c: FlowContext) -> void: c.state.world.current_port_id = -1
	var ctx: FlowContext = context(
		[
			{"expect": "city_input", "action": "move", "choose": 1},
			{"expect": "city_input", "action": "side_menu", "choose": 0}
		]
	)
	var state: CityWalkState = walk(ctx)
	var result: CityExit = await flow_with([0]).run(ctx, state)
	assert_eq(result.kind, CityExit.Kind.INTERRUPTED)
	assert_eq(result.flow_result.kind, FlowResult.Kind.CANCELLED)
	assert_eq(state.position(), Vector2i(31, 31), "港号FF先退出，不沿保留方向移动")
	assert_eq(moved_count(ctx), 1)


## ACC-M05-CITY-C27
func test_any_f0_date_byte_exits_before_move() -> void:
	for field: String in ["month", "day", "tick"]:
		calls.clear()
		mutate = func(c: FlowContext) -> void: c.state.calendar.set(field, 240)
		var ctx: FlowContext = context(
			[
				{"expect": "city_input", "action": "move", "choose": 1},
				{"expect": "city_input", "action": "side_menu", "choose": 1}
			]
		)
		var state: CityWalkState = walk(ctx)
		var result: CityExit = await flow_with([1]).run(ctx, state)
		assert_eq(result.flow_result.kind, FlowResult.Kind.CANCELLED, field)
		assert_eq(state.position(), Vector2i(31, 31), field)
	# 239仍为有效BYTE，照常移动。
	mutate = func(c: FlowContext) -> void: c.state.calendar.day = 239
	var valid: FlowContext = context(
		[
			{"expect": "city_input", "action": "move", "choose": 1},
			{"expect": "city_input", "action": "side_menu", "choose": 1},
			{"expect": "city_input", "stop_walk": true}
		]
	)
	var moved: CityWalkState = walk(valid)
	await flow_with([1]).run(valid, moved)
	assert_eq(moved.position(), Vector2i(32, 31))


## ACC-M05-CITY-C27
func test_move_after_menu_still_checks_door() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "city_input", "action": "move", "choose": 0},
			{"expect": "city_input", "action": "side_menu", "choose": 3}
		]
	)
	var state: CityWalkState = walk(ctx, Vector2i(30, 32))
	var result: CityExit = await flow_with([3]).run(ctx, state)
	assert_eq(result.kind, CityExit.Kind.BUILDING)
	assert_eq(result.building_id, 3)
	assert_eq(state.position(), Vector2i(30, 30))


## ACC-M05-CITY-C27
func test_load_or_terminal_result_interrupts_without_move() -> void:
	mutate = func(c: FlowContext) -> void: c.state = GameState.from_dict(SyntheticData.state_dict())
	var ctx: FlowContext = context(
		[
			{"expect": "city_input", "action": "move", "choose": 1},
			{"expect": "city_input", "action": "side_menu", "choose": 0}
		]
	)
	var state: CityWalkState = walk(ctx)
	var result: CityExit = await flow_with([0]).run(ctx, state)
	assert_eq(result.flow_result.kind, FlowResult.Kind.LOAD_REQUESTED)
	assert_eq(state.position(), Vector2i(31, 31))
	mutate = Callable()
	next_result = FlowResult.make(FlowResult.Kind.GAME_OVER)
	ctx = context(
		[
			{"expect": "city_input", "action": "move", "choose": 1},
			{"expect": "city_input", "action": "side_menu", "choose": 0}
		]
	)
	state = walk(ctx)
	result = await flow_with([0]).run(ctx, state)
	assert_eq(result.flow_result.kind, FlowResult.Kind.GAME_OVER)
	assert_eq(state.position(), Vector2i(31, 31))


## ACC-M05-CITY-C29
func test_unbound_and_out_of_range_side_menu_do_not_open_or_move() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "city_input", "action": "move", "choose": 1},
			{"expect": "city_input", "action": "side_menu", "choose": 1},
			{"expect": "city_input", "action": "side_menu", "choose": 1},
			# A2：港内侧栏为 0..7（追加随身物、系统、海港地图、当前委托直达），8 起越界。
			{"expect": "city_input", "action": "side_menu", "choose": CityWalkFlow.SIDE_MENU_COUNT},
			{"expect": "city_input", "action": "side_menu", "choose": -1},
			{"expect": "city_input", "stop_walk": true}
		]
	)
	var state: CityWalkState = walk(ctx)
	await flow_with([0]).run(ctx, state)
	assert_eq(calls.size(), 0)
	assert_eq(state.position(), Vector2i(31, 31), "未注入的菜单不伪造一次取消返回")
	var unwired: int = 0
	var unsupported: int = 0
	for entry: Dictionary in Diagnostics.history():
		if entry["code"] == &"city.side_menu_unwired":
			unwired += 1
		elif entry["code"] == &"city.command_unsupported":
			unsupported += 1
	assert_eq(unwired, 1, "同一会话只诊断一次")
	assert_eq(unsupported, 2)


## ACC-M05-CITY-C27
func test_service_injects_handlers_into_walk() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "city_input", "action": "move", "choose": 2},
			{"expect": "city_input", "action": "side_menu", "choose": 2},
			{"expect": "city_input", "stop_walk": true}
		]
	)
	var service: CityService = CityService.new()
	service.set_side_menu(2, handler.bind(2))
	service.set_side_menu(9, handler.bind(9))
	await service.run_walk(ctx, 0)
	assert_eq(calls, [2] as Array[int])
	var start: Vector2i = CityWalkRules.enter(ctx.data.city_map(0), 0).position()
	assert_eq(service.get_walk_state().position(), start + Vector2i(0, 2))
	service.set_side_menu(2, Callable())
	calls.clear()
	var input: WalkInput = WalkInput.new(
		[
			{"expect": "city_input", "action": "side_menu", "choose": 2},
			{"expect": "city_input", "stop_walk": true}
		],
		fail_test
	)
	input.bind_context(ctx)
	ctx.ui = UiPort.new(input, ctx.rng)
	await service.run_walk(ctx, 0)
	assert_eq(calls.size(), 0, "空Callable撤销注入")
