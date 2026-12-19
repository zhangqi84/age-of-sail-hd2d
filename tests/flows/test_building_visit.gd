# 需求：REQ-M04-COST、REQ-M05-SEAMS   验收：ACC-M04-COST、ACC-M05-SEAMS、ACC-M05-CITY
# 中文20430/209E8建筑局部成本：开放先抽R3+2再进剧情/设施，关闭0成本；取消不退，F0不推进。
# 期望来自 time-catalog/dos-v1/actions/action-time.json 与 city-navigation/dos-v2 BUILDING-COST:00..11。
extends GutTest

const OPEN_TICK: int = 50  # 中文208FC..20960：12类全部营业的时刻。
const CLOSED_AT_ZERO: Array[int] = [0, 2, 5, 6, 8, 9, 10, 11]


class HookProbe:
	extends StoryService
	var answer: FlowResult.Kind = FlowResult.Kind.CANCELLED
	var normal: bool = true
	## RC-357：钩子里先说一句话（剧情拦下设施但有文字时不补短讯）。
	var speak: bool = false
	var calls: Array[int] = []
	var draws_at_call: Array[int] = []
	var relative_at_call: Array[Vector2i] = []
	var tick_at_call: Array[int] = []

	func run_building_hooks(ctx: FlowContext, _port: int, building: int) -> FlowResult:
		calls.append(building)
		draws_at_call.append(VisitHelpers.building_draws(ctx).size())
		relative_at_call.append(ctx.services.city.get_walk_state().relative)
		tick_at_call.append(ctx.state.calendar.tick)
		if speak:
			await ctx.ui.show_text(TextRef.ui("city.closed"))
		var result: FlowResult = FlowResult.make(answer)
		result.data["normal_return"] = normal
		return result


class CommandProbe:
	extends EconomyService
	var calls: Array[StringName] = []
	var depart: bool = false

	func run_facility_command(
		ctx: FlowContext, _facility: StringName, command: StringName, _port: int
	) -> FlowResult:
		calls.append(command)
		if command == &"check_in":
			ctx.state.daily.action_condition_128 = true
		if command == &"rest_until":
			return await LodgeRestUntilFlow.run(ctx, _port)
		var result: FlowResult = FlowResult.make(FlowResult.Kind.OK, 1 if depart else 0)
		if depart and command == &"sail":
			result.data["resume_voyage"] = true
		return result


class VisitHelpers:
	static func building_draws(ctx: FlowContext) -> Array[RngTraceEntry]:
		var result: Array[RngTraceEntry] = []
		for entry: RngTraceEntry in ctx.rng.main.trace():
			if entry.tag == &"time.building":
				result.append(entry)
		return result


func _session(answers: Array[Dictionary], tick: int) -> GameSession:
	var session: GameSession = GameSession.new(
		GameData.load_from(SyntheticData.write_package()),
		ScriptedInteraction.new(answers, fail_test),
		EventBus.new()
	)
	assert_true(session.reset_title())
	var ctx: FlowContext = session.ctx
	ctx.state.calendar.tick = tick
	ctx.state.world.current_port_id = 0
	ctx.services.calendar = CalendarService.new(ctx.state)
	ctx.services.world = null  # 只观察时间成本；NPC时隙未接时跳过且不取随机。
	ctx.services.story = HookProbe.new()
	ctx.services.city._walk = CityWalkState.new()
	ctx.services.city._walk.relative = Vector2i(10, 10)
	var fame: HeroFame = NationDomain.fame(ctx.state)
	for index: int in fame.relations.size():
		fame.relations[index] = 100
	ctx.rng.main.set_trace(true)
	return session


## ACC-M04-COST-C08、ACC-M04-COST-C13、ACC-M05-SEAMS-C02、ACC-M05-CITY-C17
## ACC-M05-SEAMS-C16
func test_twelve_open_buildings_draw_once_before_hooks_and_cancel_keeps_cost() -> void:
	for building: int in 12:
		var session: GameSession = _session([], OPEN_TICK)
		var ctx: FlowContext = session.ctx
		var probe: HookProbe = ctx.services.story
		var day_before: int = ctx.state.calendar.day
		var result: FlowResult = await PortFlow.visit(ctx, 0, building)
		assert_eq(result.kind, FlowResult.Kind.CANCELLED, "建筑%d" % building)
		var draws: Array[RngTraceEntry] = VisitHelpers.building_draws(ctx)
		assert_eq(draws.size(), 1, "建筑%d只在入口抽一次" % building)
		assert_eq(draws[0].bound, 3)
		assert_eq(probe.calls, [building])
		assert_eq(probe.draws_at_call, [1], "成本先于剧情/默认设施")
		assert_eq(probe.relative_at_call, [Vector2i(10, 11)], "开放门下移一行先于回调")
		assert_eq(probe.tick_at_call, [OPEN_TICK], "成本在返回父层后才写入日历")
		var cost: int = 2 + draws[0].value
		assert_true(cost >= 2 and cost <= 4)
		# 回调取消不退款：父层仍把已分配成本加到运行tick。
		assert_eq(ctx.state.calendar.tick, OPEN_TICK + cost, "建筑%d" % building)
		assert_eq(ctx.state.calendar.day, day_before)
		assert_eq(ctx.services.city.get_walk_state().relative, Vector2i(10, 11))


## ACC-M04-COST-C09、ACC-M05-SEAMS-C02、ACC-M05-CITY-C17
func test_closed_buildings_cost_zero_without_draw_move_or_hook() -> void:
	for building: int in CLOSED_AT_ZERO:
		var session: GameSession = _session([{"expect": "show_text:ui:city.closed"}], 0)
		var ctx: FlowContext = session.ctx
		var probe: HookProbe = ctx.services.story
		var before: Dictionary = ctx.state.to_dict()
		var result: FlowResult = await PortFlow.visit(ctx, 0, building)
		assert_eq(result.kind, FlowResult.Kind.OK, "建筑%d" % building)
		assert_true(VisitHelpers.building_draws(ctx).is_empty())
		assert_true(probe.calls.is_empty(), "关闭不执行事件与服务")
		assert_eq(ctx.services.city.get_walk_state().relative, Vector2i(10, 10))
		assert_eq(ctx.state.to_dict(), before, "关闭门不写日历或其他状态")
		assert_eq((session.interaction as ScriptedInteraction).remaining(), 0)


## ACC-M04-COST-C18、ACC-M05-SEAMS-C09
func test_load_from_hook_unwinds_before_cost_is_added_but_keeps_draw() -> void:
	var session: GameSession = _session([], OPEN_TICK)
	var ctx: FlowContext = session.ctx
	var probe: HookProbe = ctx.services.story
	probe.answer = FlowResult.Kind.LOAD_REQUESTED
	var result: FlowResult = await PortFlow.visit(ctx, 0, 0)
	assert_eq(result.kind, FlowResult.Kind.LOAD_REQUESTED)
	assert_eq(VisitHelpers.building_draws(ctx).size(), 1, "已抽成本不回滚随机")
	assert_eq(ctx.state.calendar.tick, OPEN_TICK, "F0先退出，不把成本加到日历")
	assert_eq(ctx.state.calendar.day, 0)


## ACC-M04-COST-C10、ACC-M04-COST-C12
func test_lodge_submenus_share_one_entry_cost_and_check_in_sleeps_to_eight() -> void:
	var session: GameSession = _session(
		[
			{"expect": "facility.lodge", "choose": 0},
			{"expect": "facility.lodge", "choose": 1},
			{"expect": "facility.lodge", "choose": 0},
			{"expect": "facility.lodge", "choose": 2}
		],
		30
	)
	var ctx: FlowContext = session.ctx
	var economy: CommandProbe = CommandProbe.new(ctx.state, session.data, ctx.events)
	ctx.services.economy = economy
	var probe: HookProbe = ctx.services.story
	probe.answer = FlowResult.Kind.OK
	var result: FlowResult = await PortFlow.visit(ctx, 0, 4)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(economy.calls, [&"gossip", &"port_info", &"gossip", &"check_in"])
	assert_eq(VisitHelpers.building_draws(ctx).size(), 1, "子菜单反复不重抽成本")
	assert_eq(ctx.state.calendar.day, 1)
	assert_eq(ctx.state.calendar.tick, CalendarRules.REST_START, "就寝日结后从08:00开始")
	assert_eq((session.interaction as ScriptedInteraction).remaining(), 0)


## RC-266：旅馆“休息到指定时刻”把本次进门耗时换成到目标时刻的 tick 数（30 → 20:00 即 60），不设休息位；
## 选午夜跨日后从 00:00 开始（不是就寝的 08:00）；已过的时刻置灰，取消回旅馆菜单。
func test_lodge_rest_until_advances_to_the_chosen_hour() -> void:
	var session: GameSession = _session(
		[{"expect": "facility.lodge", "choose": 3}, {"expect": "lodge.rest_until", "choose": 1}], 30
	)
	var ctx: FlowContext = session.ctx
	var economy: CommandProbe = CommandProbe.new(ctx.state, session.data, ctx.events)
	ctx.services.economy = economy
	var probe: HookProbe = ctx.services.story
	probe.answer = FlowResult.Kind.OK
	var result: FlowResult = await PortFlow.visit(ctx, 0, 4)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(economy.calls, [&"rest_until"])
	assert_eq(ctx.state.calendar.day, 0)
	assert_eq(ctx.state.calendar.tick, 60, "休息到 20:00")
	assert_false(ctx.state.daily.action_condition_128, "不设就寝休息位")
	session = _session(
		[{"expect": "facility.lodge", "choose": 3}, {"expect": "lodge.rest_until", "choose": 3}], 62
	)
	ctx = session.ctx
	ctx.services.economy = CommandProbe.new(ctx.state, session.data, ctx.events)
	(ctx.services.story as HookProbe).answer = FlowResult.Kind.OK
	await PortFlow.visit(ctx, 0, 4)
	assert_eq(ctx.state.calendar.day, 1, "午夜跨日")
	assert_eq(ctx.state.calendar.tick, 0, "从 00:00 开始")
	var menu: MenuSpec = (session.interaction as ScriptedInteraction).menus[1]
	assert_eq(menu.id, &"lodge.rest_until")
	var enabled: Array[bool] = []
	for option: MenuOption in menu.options:
		enabled.append(option.enabled)
	assert_eq(enabled, [false, false, true, true], "20:40 时 18、20 点已过，22 点与午夜可选")


## ACC-M04-COST-C11、ACC-M04-COST-C14、ACC-M05-SEAMS-C04、ACC-X-TIME-SEAM-C02
func test_harbor_sail_consumes_entry_cost_before_leaving_and_decline_keeps_it() -> void:
	var session: GameSession = _session([{"expect": "facility.harbor", "choose": 0}], OPEN_TICK)
	var ctx: FlowContext = session.ctx
	var economy: CommandProbe = CommandProbe.new(ctx.state, session.data, ctx.events)
	economy.depart = true
	ctx.services.economy = economy
	var probe: HookProbe = ctx.services.story
	probe.answer = FlowResult.Kind.OK
	var result: FlowResult = await PortFlow.visit(ctx, 0, 3)
	var departed: bool = result.data.get("resume_voyage", false)
	assert_true(departed)
	var draws: Array[RngTraceEntry] = VisitHelpers.building_draws(ctx)
	assert_eq(draws.size(), 1)
	assert_eq(ctx.state.calendar.tick, OPEN_TICK + 2 + draws[0].value, "离港前先消费港口成本")
	assert_null(ctx.services.city.get_walk_state(), "交付海上后城市会话重建")
	# 拒绝出航：无出港提交，但Harbor入口成本仍保留。
	session = _session(
		[{"expect": "facility.harbor", "choose": 0}, {"expect": "facility.harbor", "choose": 255}],
		OPEN_TICK
	)
	ctx = session.ctx
	economy = CommandProbe.new(ctx.state, session.data, ctx.events)
	ctx.services.economy = economy
	(ctx.services.story as HookProbe).answer = FlowResult.Kind.OK
	result = await PortFlow.visit(ctx, 0, 3)
	departed = result.data.get("resume_voyage", false)
	assert_false(departed)
	draws = VisitHelpers.building_draws(ctx)
	assert_eq(ctx.state.calendar.tick, OPEN_TICK + 2 + draws[0].value)
	assert_not_null(ctx.services.city.get_walk_state(), "未出港保留城市上下文")
	assert_eq((session.interaction as ScriptedInteraction).remaining(), 0)


## ACC-M04-COST-C19
func test_supply_port_harbor_uses_same_entry_cost_and_has_no_sleep_command() -> void:
	var session: GameSession = _session([{"expect": "facility.supply_port", "choose": 255}], 30)
	var ctx: FlowContext = session.ctx
	ctx.state.world.current_port_id = 100
	var economy: CommandProbe = CommandProbe.new(ctx.state, session.data, ctx.events)
	ctx.services.economy = economy
	(ctx.services.story as HookProbe).answer = FlowResult.Kind.OK
	var result: FlowResult = await PortFlow.visit(ctx, 100, 3)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(FacilityMenuFlow.COMMANDS[&"supply_port"], [&"sail", &"supply", &"rename"])
	assert_true(economy.calls.is_empty())
	var draws: Array[RngTraceEntry] = VisitHelpers.building_draws(ctx)
	assert_eq(draws.size(), 1, "补给港沿用Harbor入口R3+2，不按菜单操作重抽")
	assert_eq(ctx.state.calendar.tick, 30 + 2 + draws[0].value)
	assert_eq(ctx.state.calendar.day, 0, "补给港没有就寝项")
	assert_eq((session.interaction as ScriptedInteraction).remaining(), 0)


## RC-357（P2，DEC-MODERNIZE，主导 11-23 定甲）：剧情把设施拦下（normal_return 假）又没出任何文字时，
## 补一张通用短讯（story.building_blocked）；设施不进，进门耗时照原版照扣。说过话或没拦下时不补。
func test_silent_story_block_emits_notice_and_keeps_cost() -> void:
	for case: Array in [[false, false, true], [false, true, false], [true, true, false]]:
		var normal: bool = case[0]
		var speak: bool = case[1]
		var expect_notice: bool = case[2]
		var answers: Array[Dictionary] = []
		if speak:
			answers.append({"expect": "show_text:ui:city.closed"})
		if normal:
			answers.append({"expect": "facility.harbor", "cancelled": true})
		var session: GameSession = _session(answers, OPEN_TICK)
		var ctx: FlowContext = session.ctx
		var probe: HookProbe = ctx.services.story
		probe.answer = FlowResult.Kind.OK
		probe.normal = normal
		probe.speak = speak
		var blocked: Array[Dictionary] = []
		ctx.events.emitted.connect(
			func(event: GameEvent) -> void:
				if event.type == &"story.building_blocked":
					blocked.append(event.data)
		)
		await PortFlow.visit(ctx, 0, 3)
		var what: String = "拦下%s、说话%s" % [not normal, speak]
		assert_eq(blocked.size(), 1 if expect_notice else 0, what)
		if expect_notice and blocked.size() == 1:
			var building: int = blocked[0]["building"]
			var port: int = blocked[0]["port_id"]
			assert_eq(building, 3)
			assert_eq(port, 0)
		var draws: Array[RngTraceEntry] = VisitHelpers.building_draws(ctx)
		assert_eq(draws.size(), 1, what)
		if draws.size() == 1:
			assert_eq(ctx.state.calendar.tick, OPEN_TICK + 2 + draws[0].value, "进门耗时照扣：" + what)
		assert_eq((session.interaction as ScriptedInteraction).remaining(), 0, what)


## UX-034 凌晨小憩只推进到当天早上。
func test_lodge_dawn_rest_until_today_eight() -> void:
	var session: GameSession = _session(
		[{"expect": "facility.lodge", "choose": 3}, {"expect": "lodge.rest_until", "choose": 4}], 12
	)
	var ctx: FlowContext = session.ctx
	ctx.services.economy = CommandProbe.new(ctx.state, session.data, ctx.events)
	(ctx.services.story as HookProbe).answer = FlowResult.Kind.OK
	await PortFlow.visit(ctx, 0, 4)
	assert_eq(ctx.state.calendar.day, 0)
	assert_eq(ctx.state.calendar.tick, 24)
	var menu: MenuSpec = (session.interaction as ScriptedInteraction).menus[0]
	assert_eq(menu.options[2].note.id, &"ui:lodge.next_morning")


func test_lodge_morning_option_expires_at_eight() -> void:
	for tick: int in [0, 23, 24]:
		var session: GameSession = _session(
			[{"expect": "lodge.rest_until", "cancelled": true}], tick
		)
		await LodgeRestUntilFlow.run(session.ctx, 0)
		var menu: MenuSpec = (session.interaction as ScriptedInteraction).menus[0]
		assert_eq(menu.options.size(), 5 if tick < 24 else 4)
		if tick < 24:
			assert_eq(menu.options[4].label.id, &"ui:lodge.rest_until.t08")
