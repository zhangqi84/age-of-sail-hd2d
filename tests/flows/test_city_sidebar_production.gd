# 需求：REQ-M05-CITY   验收：ACC-M05-CITY、ACC-M07-PEOPLE
# #291 用户裁定6253067449：原版四行入口、未知子项禁用；港内存读档自 DEC-CITY-SAVE（2026-10-30）开放，见 test_city_save.gd。
extends GutTest

const WalkInput = preload("res://tests/support/city_walk_fixture_input.gd")


func session_for(answers: Array[Dictionary]) -> GameSession:
	var input: WalkInput = WalkInput.new(answers, fail_test)
	var session: GameSession = GameSession.new(
		GameData.load_from(CityFixture.package()), input, EventBus.new()
	)
	assert_true(session.reset_title())
	session.ctx.state.world.current_port_id = 0
	session.phase = GameFlow.Phase.PORT
	session.save_store = SaveStore.new(MemorySaveBackend.new())
	session.timestamp_clock = func() -> int: return 1
	input.bind_context(session.ctx)
	return session


## #291：仅核本测试路径；未接子项继续记为blocked，不代表整项覆盖。
func test_port_parent_binds_original_menu27_28_options_and_cancel_costs_zero() -> void:
	var session: GameSession = session_for(
		[
			{"expect": "city_input", "action": "side_menu", "choose": 1},
			{"expect": "city.sidebar.menu27", "cancelled": true},
			{"expect": "city_input", "action": "side_menu", "choose": 8},
			{"expect": "city.sidebar.fleet", "cancelled": true},
			{"expect": "city_input", "action": "side_menu", "choose": 2},
			{"expect": "city.sidebar.menu28", "cancelled": true},
			{"expect": "city_input", "action": "side_menu", "choose": 3},
			{"expect": "city.sidebar.options", "cancelled": true},
			{"expect": "city_input", "stop_walk": true}
		]
	)
	var tick: int = session.ctx.state.calendar.tick
	var seed: int = session.ctx.rng.main.seed_state
	await PortFlow.run(session)
	var input: WalkInput = session.interaction
	assert_eq(input.remaining(), 0)
	assert_eq(input.menus.size(), 4)
	assert_eq(session.ctx.state.calendar.tick, tick)
	assert_eq(session.ctx.rng.main.seed_state, seed)


## #291：仅核本测试路径；未接子项继续记为blocked，不代表整项覆盖。
## DEC-CITY-SAVE：功能菜单“储存档案”“取出存档”开放；本用例只核前四项仍灰显，进出存读列表不写档。
func test_port_options_first_four_and_nested_save_load_open() -> void:
	var session: GameSession = session_for(
		[
			{"expect": "city_input", "action": "side_menu", "choose": 3},
			{"expect": "city.sidebar.options", "choose": 0},
			{"expect": "city.sidebar.options", "choose": 5},
			{"expect": "city.sidebar.functions", "choose": 1},
			{"expect": "app.save", "cancelled": true},
			{"expect": "city.sidebar.functions", "choose": 2},
			{"expect": "app.load", "cancelled": true},
			{"expect": "city.sidebar.functions", "cancelled": true},
			{"expect": "city.sidebar.options", "cancelled": true},
			{"expect": "city_input", "stop_walk": true}
		]
	)
	await PortFlow.run(session)
	var input: WalkInput = session.interaction
	assert_eq(input.remaining(), 0)
	assert_false(input.menus.is_empty())
	if input.menus.is_empty():
		return
	for index: int in 4:
		assert_false(input.menus[0].options[index].enabled)
	for menu: MenuSpec in input.menus:
		if menu.id == &"city.sidebar.functions":
			assert_true(menu.options[1].enabled)
			assert_true(menu.options[2].enabled)
	assert_false(session.save_store.load("slot_01").error == OK)


## #291/#317 + DEC-FLEET-MENU-SPLIT：舰队菜单编组入口与MENU28港内掩码。
func test_menu27_crew_entry_and_menu28_port_masks() -> void:
	var session: GameSession = session_for(
		[
			{"expect": "city_input", "action": "side_menu", "choose": 8},
			{"expect": "city.sidebar.fleet", "choose": FleetMenuFlow.CREW},
			{"expect": "fleet.crew.ship", "cancelled": true},
			{"expect": "city.sidebar.fleet", "cancelled": true},
			{"expect": "city_input", "action": "side_menu", "choose": 2},
			{"expect": "city.sidebar.menu28", "cancelled": true},
			{"expect": "city_input", "stop_walk": true}
		]
	)
	await PortFlow.run(session)
	var input: WalkInput = session.interaction
	assert_eq(input.remaining(), 0)
	assert_eq(input.menus.size(), 4)
	if input.menus.size() != 4:
		return
	assert_true(input.menus[0].options[FleetMenuFlow.CREW].enabled)
	# #317 中文26051..26079 + DEC-FLEET-MENU-SPLIT：港内禁0..2，队形已迁至舰队；只剩 4（粮食）、5（酬金）。
	var state: GameState = session.ctx.state
	var ships: bool = not SupplyRules.active(state).is_empty()
	var mates: bool = not RosterRules.members(state).is_empty()
	var enabled: Array[bool] = []
	for option: MenuOption in input.menus[3].options:
		enabled.append(option.enabled)
	assert_eq(enabled, [ships, mates] as Array[bool])
	assert_eq(input.menus[3].options[0].value, 4)
	assert_eq(input.menus[3].options[1].value, 5)
	assert_true(ships)


## #291：仅核本测试路径；未接子项继续记为blocked，不代表整项覆盖。
func test_combination_root_wires_side_menu_handler() -> void:
	var session: GameSession = session_for([])
	CitySideMenuFlow.bind(session)
	var handlers: Dictionary = session.ctx.services.city._side_menus
	assert_eq(handlers.size(), CityWalkFlow.SIDE_MENU_COUNT)
	for index: int in CityWalkFlow.SIDE_MENU_COUNT:
		assert_true(handlers.has(index))
		if handlers.has(index):
			var handler: Callable = handlers[index]
			assert_true(handler.is_valid())
			assert_eq(handler, CitySideMenuFlow.run.bind(index))


## 10-21 产品决定港内开放情报：侧栏第 0 项进 InfoMenuFlow，取消回漫步，不走时间、不抽随机。
func test_information_side_entry_opens_info_menu_without_clock_or_random() -> void:
	Diagnostics.clear()
	var session: GameSession = session_for(
		[
			{"expect": "city_input", "action": "side_menu", "choose": 0},
			{"expect": "fleet.information", "cancelled": true},
			{"expect": "city_input", "stop_walk": true}
		]
	)
	var seed: int = session.ctx.rng.main.seed_state
	var tick: int = session.ctx.state.calendar.tick
	await PortFlow.run(session)
	var input: WalkInput = session.interaction
	assert_eq(input.remaining(), 0)
	assert_eq(input.menus.size(), 1)
	var menu: MenuSpec = input.menus[0]
	assert_eq(menu.id, &"fleet.information")
	assert_false(menu.options[InfoMenuFlow.PORT_CHART].enabled, "港内海图禁用")
	assert_true(menu.options[InfoMenuFlow.HARBOR_MAP].enabled, "港内海港地图可选")
	assert_eq(session.ctx.state.calendar.tick, tick)
	assert_eq(session.ctx.rng.main.seed_state, seed)
	for diagnostic: Dictionary in Diagnostics.history():
		var code: StringName = diagnostic.code
		assert_ne(code, &"city.information_closed")


## #291 + DEC-FLEET-MENU-SPLIT：人事（船长/人事变更）与舰队（水手比例）各开既有流程，取消零状态写入。
func test_menu27_original_captain_post_and_ratio_positions_open_existing_flows() -> void:
	var session: GameSession = session_for(
		[
			{"expect": "city_input", "action": "side_menu", "choose": 1},
			{"expect": "city.sidebar.menu27", "choose": 0},
			{"expect": "fleet.captain.ship", "cancelled": true},
			{"expect": "city.sidebar.menu27", "choose": 1},
			{"expect": "fleet.post", "cancelled": true},
			{"expect": "city.sidebar.menu27", "cancelled": true},
			{"expect": "city_input", "action": "side_menu", "choose": 8},
			{"expect": "city.sidebar.fleet", "choose": FleetMenuFlow.RATIO},
			{"expect": "city.sidebar.crew_ratio.ship", "choose": 2000},
			{"expect": "fleet.crew.ratio", "cancelled": true},
			{"expect": "city.sidebar.crew_ratio.ship", "cancelled": true},
			{"expect": "city.sidebar.fleet", "cancelled": true},
			{"expect": "city_input", "stop_walk": true}
		]
	)
	session.ctx.state.party.person_ids.fill(-1)
	session.ctx.state.party.person_ids[0] = 1
	# RC-151：补给定价港在存档里，进城本来就会写成本港；夹具先当作已进港。
	session.ctx.services.economy.begin_harbor_supply(session.ctx.state.world.current_port_id)
	var before: Dictionary = session.ctx.state.to_dict()
	await PortFlow.run(session)
	var input: WalkInput = session.interaction
	assert_eq(input.remaining(), 0)
	var identifiers: Array[StringName] = []
	for menu: MenuSpec in input.menus:
		identifiers.append(menu.id)
	assert_true(identifiers.has(&"fleet.captain.ship"))
	assert_true(identifiers.has(&"fleet.post"))
	assert_true(identifiers.has(&"fleet.crew.ratio"))
	assert_eq(input.menus[0].options.size(), 2, "人事只保留船长变更与人事变更")
	assert_eq(session.ctx.state.to_dict(), before, "三种子入口取消无状态写入")


## ACC-M05-CITY、ACC-M07-PEOPLE：比例族统一传播终态，正常返回继续选船。
func test_ratio_parent_propagates_terminal_child_results() -> void:
	for kind: FlowResult.Kind in [
		FlowResult.Kind.RETURN_TO_TITLE, FlowResult.Kind.GAME_OVER, FlowResult.Kind.LOAD_REQUESTED
	]:
		var session: GameSession = session_for(
			[
				{"expect": "city.sidebar.crew_ratio.ship", "choose": 2000},
				{"expect": "city.sidebar.crew_ratio.ship", "cancelled": true}
			]
		)
		var terminal: FlowResult = FlowResult.make(kind, 0x88)
		terminal.data["reason"] = "ratio_terminal"
		var child: Callable = func(
			_ctx: FlowContext, _fleet: FleetService, _ship: int
		) -> FlowResult:
			return terminal
		var result: FlowResult = await CitySideMenuFlow._run_ratios(
			session.ctx, session.ctx.services.fleet, child
		)
		assert_same(result, terminal, "保留终态对象、value及附带数据")
		var input: WalkInput = session.interaction
		assert_eq(input.remaining(), 1, "终态立即返回，不再打开选船菜单")


## ACC-M05-CITY、ACC-M07-PEOPLE：正常退出比例设置继续选船，采用新状态优先展开。
func test_ratio_parent_continues_after_normal_child_and_stops_for_owner_change() -> void:
	for kind: FlowResult.Kind in [FlowResult.Kind.OK, FlowResult.Kind.CANCELLED]:
		var session: GameSession = session_for(
			[
				{"expect": "city.sidebar.crew_ratio.ship", "choose": 2000},
				{"expect": "city.sidebar.crew_ratio.ship", "cancelled": true}
			]
		)
		var child: Callable = func(
			_ctx: FlowContext, _fleet: FleetService, _ship: int
		) -> FlowResult:
			return FlowResult.make(kind)
		var result: FlowResult = await CitySideMenuFlow._run_ratios(
			session.ctx, session.ctx.services.fleet, child
		)
		assert_eq(result.kind, FlowResult.Kind.OK)
		var input: WalkInput = session.interaction
		assert_eq(input.remaining(), 0)
	var adopted: GameSession = session_for(
		[{"expect": "city.sidebar.crew_ratio.ship", "choose": 2000}]
	)
	var change_owner: Callable = func(
		ctx: FlowContext, _fleet: FleetService, _ship: int
	) -> FlowResult:
		ctx.state = GameState.new()
		return FlowResult.make(FlowResult.Kind.RETURN_TO_TITLE)
	var interrupted: FlowResult = await CitySideMenuFlow._run_ratios(
		adopted.ctx, adopted.ctx.services.fleet, change_owner
	)
	assert_eq(interrupted.kind, FlowResult.Kind.LOAD_REQUESTED)


## ACC-M05-CITY：前置守卫经服务注入，拒绝时不调用菜单；放行后菜单正常返回仍留在原地不自动走步。
func test_side_menu_guard_blocks_before_handler_and_rebind_clears_policy() -> void:
	var session: GameSession = session_for(
		[
			{"expect": "city_input", "action": "move", "choose": 1},
			{"expect": "city_input", "action": "side_menu", "choose": 1},
			{"expect": "city_input", "stop_walk": true}
		]
	)
	var calls: Array[int] = []
	var handler: Callable = func(_ctx: FlowContext) -> FlowResult:
		calls.append(1)
		return FlowResult.make()
	var guard: Callable = func() -> bool: return false
	var service: CityService = session.ctx.services.city
	service.set_side_menu(1, handler, guard)
	await service.run_walk(session.ctx, 0)
	assert_eq(calls.size(), 0, "守卫拒绝须在调用菜单前返回")
	assert_eq(service.get_walk_state().position(), Vector2i(31, 31))
	# 重绑同一入口时省略guard：不能继承上一次装配的关闭政策。
	service.set_side_menu(1, handler)
	assert_false(service._side_menu_guards.has(1))
	var input: WalkInput = WalkInput.new(
		[
			{"expect": "city_input", "action": "move", "choose": 1},
			{"expect": "city_input", "action": "side_menu", "choose": 1},
			{"expect": "city_input", "stop_walk": true}
		],
		fail_test
	)
	var owner: GameState = session.ctx.state
	session.ctx = FlowContext.new(
		owner, session.ctx.data, input, session.ctx.events, session.ctx.services
	)
	input.bind_context(session.ctx)
	await service.run_walk(session.ctx, 0)
	assert_eq(calls.size(), 1)
	assert_eq(service.get_walk_state().position(), Vector2i(32, 31))
	service.set_side_menu(1, handler, guard)
	service.set_side_menu(1, Callable())
	assert_false(service._side_menus.has(1))
	assert_false(service._side_menu_guards.has(1), "卸载handler必须同时移除守卫")
