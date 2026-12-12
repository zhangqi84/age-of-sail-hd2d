# 需求：REQ-M04-CLOCK   验收：ACC-M04-CLOCK、ACC-M04-COST
extends GutTest


class InterruptingWorld:
	extends RefCounted

	func clear_daily_flags(_ctx: FlowContext) -> FlowResult:
		return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)


## ACC-M07-PEOPLE-C37、ACC-M04-CLOCK-C10
func test_year_seam_runs_ordered_steps_and_wraps_age() -> void:
	var path: String = "res://core/flows/time/calendar_service.gd"
	assert_true(ResourceLoader.exists(path), "时间流程尚未实现")
	if not ResourceLoader.exists(path):
		return
	var ctx: FlowContext = FlowContext.new(
		GameState.from_dict(SyntheticData.state_dict()),
		null,
		ScriptedInteraction.new([], fail_test),
		EventBus.new(),
		Services.new()
	)
	ctx.state.calendar.month = 11
	ctx.state.calendar.day = 30
	ctx.state.calendar.tick = 71
	var pub: PubNpc = PubNpc.new()
	pub.id = 901
	pub.age = 255
	ctx.state.pub_npcs = [pub]
	var service_script: GDScript = load(path)
	var service: RefCounted = service_script.new(ctx.state)
	var cost_script: GDScript = load("res://core/rules/time/action_cost.gd")
	var cost: RefCounted = cost_script.call("make", 4, 1, &"test")
	var result: FlowResult = await service.call("run_advance", ctx, cost)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(pub.age, 0)
	assert_eq(ctx.state.calendar.to_dict(), {"year_offset": 1, "month": 0, "day": 0, "tick": 0})
	var steps: Array[String] = []
	for event: GameEvent in ctx.events.history():
		if event.type == &"time.periodic_step":
			steps.append(event.data["step"])
	assert_eq(
		steps,
		[
			"world.clear_daily_flags",
			"calendar.advance_shared_day",
			"fleet.daily_consumption",
			"world.ports_daily",
			"world.special_ports_daily",
			"world.balm_daily",
			"world.season_items_monthly",
			"world.bank_monthly",
			"world.ports_monthly",
			"world.nation_profit_monthly",
			"world.nation_strategy_monthly",
			"world.relations_monthly",
			"world.merchant_rebuild_monthly",
			"world.convoy_rebuild_monthly",
			"world.voyager_rebuild_monthly",
			"world.commander_activate_monthly",
			"world.aid_monthly",
			"world.free_personnel_monthly",
			"world.rival_growth_monthly",
			"world.ships_monthly",
			"fleet.pay_wages",
			"fleet.persons_yearly",
			"calendar.pub_yearly"
		]
	)
	var skipped: int = 0
	for event: GameEvent in ctx.events.history():
		if event.type == &"time.periodic_step" and event.data["skipped"]:
			skipped += 1
	# 未装配K11时只有诊断，不伪造已调用剧情钩子的步骤通知。
	assert_eq(skipped, 21)
	assert_eq(ctx.rng.main.seed_state, 0, "未接入业务不能偷偷消耗随机")


func _context() -> FlowContext:
	return FlowContext.new(
		GameState.from_dict(SyntheticData.state_dict()),
		null,
		ScriptedInteraction.new([], fail_test),
		EventBus.new(),
		Services.new()
	)


## ACC-M04-CLOCK-C12、ACC-M04-COST-C10
func test_rest_crosses_once_starts_eight_and_diagnostics_only_once() -> void:
	var ctx: FlowContext = _context()
	var service: CalendarService = CalendarService.new(ctx.state)
	ctx.state.calendar.tick = 35
	Diagnostics.clear()
	var result: FlowResult = await service.run_advance(
		ctx, ActionCost.make(ActionCost.Kind.CITY_REST, 0, &"test.rest")
	)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(ctx.state.calendar.tick, 24)
	assert_eq(ctx.state.calendar.day, 1)
	assert_eq(service.get_date().hour, 8)
	var warnings: int = Diagnostics.history().size()
	await service.run_advance(ctx, ActionCost.make(ActionCost.Kind.CITY_REST, 0, &"test.rest"))
	assert_eq(Diagnostics.history().size(), warnings)
	assert_eq(ctx.state.calendar.day, 2)
	assert_eq(ctx.state.party.days_at_sea, 2)


## ACC-M04-CLOCK-C16
func test_retirement_still_increments_pub_and_interrupt_stops_following_steps() -> void:
	var ctx: FlowContext = _context()
	var service: CalendarService = CalendarService.new(ctx.state)
	var pub: PubNpc = PubNpc.new()
	pub.age = 255
	ctx.state.pub_npcs = [pub]
	ctx.state.calendar.year_offset = 52
	ctx.state.calendar.month = 11
	ctx.state.calendar.day = 30
	ctx.state.calendar.tick = 71
	var result: FlowResult = await service.run_advance(
		ctx, ActionCost.make(ActionCost.Kind.CUSTOM, 1, &"test.retire")
	)
	assert_eq(result.kind, FlowResult.Kind.GAME_OVER)
	assert_eq(result.value, 0x10)
	assert_eq(pub.age, 0)
	ctx = _context()
	ctx.services.world = InterruptingWorld.new()
	service = CalendarService.new(ctx.state)
	ctx.state.calendar.tick = 71
	result = await service.run_advance(ctx, ActionCost.make(ActionCost.Kind.CUSTOM, 2, &"test"))
	assert_eq(result.kind, FlowResult.Kind.LOAD_REQUESTED)
	assert_eq(ctx.state.party.days_at_sea, 0, "中断后没有执行下一周期步骤")
	assert_eq(ctx.state.calendar.day, 0)


## ACC-M04-CLOCK-C09
func test_multiple_days_and_invalid_advance_do_not_mutate() -> void:
	var ctx: FlowContext = _context()
	var service: CalendarService = CalendarService.new(ctx.state)
	await service.run_advance(ctx, ActionCost.make(ActionCost.Kind.CUSTOM, 145, &"test"))
	assert_eq(ctx.state.calendar.day, 2)
	assert_eq(ctx.state.calendar.tick, 1)
	var before: Dictionary = ctx.state.to_dict()
	var result: FlowResult = await service.run_advance(
		ctx, ActionCost.make(ActionCost.Kind.CUSTOM, -1, &"test.invalid")
	)
	assert_eq(result.kind, FlowResult.Kind.CANCELLED)
	assert_eq(ctx.state.to_dict(), before)


func _aging_context() -> FlowContext:
	Diagnostics.clear()
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	state.world.current_port_id = 0
	state.rng.main.seed_state = 123
	state.rng.story.seed_state = 456
	state.rng.ext.seed_state = 789
	var events: EventBus = EventBus.new()
	var services: Services = Services.new()
	services.fleet = FleetService.new(state, null, events)
	services.calendar = CalendarService.new(state)
	return FlowContext.new(state, null, ScriptedInteraction.new([], fail_test), events, services)


func _year_end(ctx: FlowContext, year_offset: int) -> void:
	ctx.state.calendar.year_offset = year_offset
	ctx.state.calendar.month = 11
	ctx.state.calendar.day = 30
	ctx.state.calendar.tick = 71


func _rngs(ctx: FlowContext) -> Array[int]:
	return [ctx.rng.main.seed_state, ctx.rng.story.seed_state, ctx.rng.ext.seed_state]


func _yearly_steps(ctx: FlowContext) -> int:
	var count: int = 0
	for event: GameEvent in ctx.events.history():
		if event.type == &"time.periodic_step" and event.data["step"] == &"fleet.persons_yearly":
			count += 1
	return count


## ACC-M04-CLOCK-C01
func test_year_51_to_52_continues_and_month_boundary_skips_yearly() -> void:
	var ctx: FlowContext = _aging_context()
	_year_end(ctx, 51)
	ctx.state.persons[0].age = 30
	var result: FlowResult = await ctx.services.calendar.run_advance(
		ctx, ActionCost.make(ActionCost.Kind.CUSTOM, 1, &"test.year52")
	)
	assert_eq(result.kind, FlowResult.Kind.OK, "52不大于52，不退休")
	assert_eq(ctx.state.calendar.to_dict(), {"year_offset": 52, "month": 0, "day": 0, "tick": 0})
	assert_true(ctx.services.calendar.can_continue())
	assert_eq(_yearly_steps(ctx), 1)
	assert_eq(ctx.state.persons[0].age, 31)
	# 1月31日→2月1日：只有日/月结，不重入年结。
	ctx.state.calendar.day = 30
	ctx.state.calendar.tick = 71
	result = await ctx.services.calendar.run_advance(
		ctx, ActionCost.make(ActionCost.Kind.CUSTOM, 1, &"test.month")
	)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(ctx.state.calendar.to_dict(), {"year_offset": 52, "month": 1, "day": 0, "tick": 0})
	assert_eq(_yearly_steps(ctx), 1)
	assert_eq(ctx.state.persons[0].age, 31)
	# 同日内推进不触发任何周期步骤。
	var seen: int = ctx.events.history().size()
	await ctx.services.calendar.run_advance(
		ctx, ActionCost.make(ActionCost.Kind.CUSTOM, 5, &"test.intraday")
	)
	assert_eq(ctx.state.calendar.tick, 5)
	var periodic: int = 0
	for event: GameEvent in ctx.events.history().slice(seen):
		if event.type == &"time.periodic_step":
			periodic += 1
	assert_eq(periodic, 0)


## ACC-M04-COST-C01、ACC-M04-COST-C02、ACC-M04-COST-C03
## ACC-M04-CLOCK-C03
func test_year_end_wraps_both_byte_ages_before_retirement_and_never_reapplies() -> void:
	var ctx: FlowContext = _aging_context()
	_year_end(ctx, 52)
	var person_ages: Array[int] = [0, 1, 254, 255]
	for index: int in person_ages.size():
		ctx.state.persons[index].age = person_ages[index]
	var pubs: Array[PubNpc] = []
	for age: int in [16, 38, 254, 255]:
		var pub: PubNpc = PubNpc.new()
		pub.age = age
		pubs.append(pub)
	ctx.state.pub_npcs = pubs
	var rngs: Array[int] = _rngs(ctx)
	var result: FlowResult = await ctx.services.calendar.run_advance(
		ctx, ActionCost.make(ActionCost.Kind.CUSTOM, 1, &"test.retire")
	)
	assert_eq(result.kind, FlowResult.Kind.GAME_OVER)
	assert_eq(result.value, 0x10)
	assert_eq(ctx.state.calendar.to_dict(), {"year_offset": 53, "month": 0, "day": 0, "tick": 0})
	var expected_people: Array[int] = [1, 2, 255, 0]
	for index: int in expected_people.size():
		assert_eq(ctx.state.persons[index].age, expected_people[index])
	var pub_ages: Array[int] = []
	for pub: PubNpc in ctx.state.pub_npcs:
		pub_ages.append(pub.age)
	assert_eq(pub_ages, [17, 39, 255, 0])
	assert_eq(_rngs(ctx), rngs, "年度人物/Pub不取三条随机流")
	# 年度两步之后只发年变更，不夹带业务事件。
	var tail: Array[StringName] = []
	var started: bool = false
	for event: GameEvent in ctx.events.history():
		var step: StringName = event.data.get("step", &"")
		if event.type == &"time.periodic_step" and step == &"fleet.persons_yearly":
			started = true
		if started:
			tail.append(step if event.type == &"time.periodic_step" else event.type)
	assert_eq(tail, [&"fleet.persons_yearly", &"calendar.pub_yearly", &"time.year_changed"])
	# 退休后旧服务关闭：重入不再提交年结，也不回退已完成的递增。
	var snapshot: Dictionary = ctx.state.to_dict()
	result = await ctx.services.calendar.run_advance(
		ctx, ActionCost.make(ActionCost.Kind.CUSTOM, 72 * 365, &"test.reenter")
	)
	assert_eq(result.kind, FlowResult.Kind.CANCELLED)
	assert_eq(ctx.state.to_dict(), snapshot)


## ACC-M04-CLOCK-C04、ACC-M04-COST-C04
func test_year_end_saved_at_boundary_loads_and_continues_without_second_yearly() -> void:
	var ctx: FlowContext = _aging_context()
	_year_end(ctx, 10)
	ctx.state.persons[0].age = 40
	assert_false(ctx.state.pub_npcs.is_empty(), "合成夹具保留合法Pub记录以便存档校验")
	ctx.state.pub_npcs[0].age = 20
	await ctx.services.calendar.run_advance(
		ctx, ActionCost.make(ActionCost.Kind.CUSTOM, 1, &"test.year")
	)
	assert_eq(ctx.state.calendar.year_offset, 11)
	var store: SaveStore = SaveStore.new(MemorySaveBackend.new())
	assert_eq(store.save("slot_01", SaveData.capture(ctx.state, 100)), OK)
	var loaded: SaveLoadResult = store.load("slot_01")
	assert_eq(loaded.error, OK)
	var state: GameState = loaded.state
	assert_eq(state.calendar.to_dict(), {"year_offset": 11, "month": 0, "day": 0, "tick": 0})
	var events: EventBus = EventBus.new()
	var services: Services = Services.new()
	services.fleet = FleetService.new(state, null, events)
	services.calendar = CalendarService.new(state)
	services.calendar.on_load_resume()
	var resumed: FlowContext = FlowContext.new(
		state, null, ScriptedInteraction.new([], fail_test), events, services
	)
	var result: FlowResult = await services.calendar.run_advance(
		resumed, ActionCost.make(ActionCost.Kind.CUSTOM, 1, &"test.after_load")
	)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(state.calendar.to_dict(), {"year_offset": 11, "month": 0, "day": 0, "tick": 1})
	assert_eq(state.persons[0].age, 41, "读档不重复年结")
	assert_eq(state.pub_npcs[0].age, 21)
	assert_eq(_yearly_steps(resumed), 0)


## ACC-M04-CLOCK-C11
func test_game_date_projects_1501_base_and_twenty_minute_ticks() -> void:
	var cal: Calendar = Calendar.new()
	var date: GameDate = GameDate.from_calendar(cal)
	assert_eq([date.year, date.month, date.day, date.hour, date.minute], [1501, 1, 1, 0, 0])
	cal.year_offset = 52
	cal.month = 11
	cal.day = 30
	cal.tick = 71
	date = GameDate.from_calendar(cal)
	assert_eq([date.year, date.month, date.day, date.hour, date.minute], [1553, 12, 31, 23, 40])
	cal.tick = CalendarRules.REST_START + 1
	date = GameDate.from_calendar(cal)
	assert_eq([date.hour, date.minute], [8, 20])
	assert_eq(CalendarRules.TICKS_PER_DAY * 20, 24 * 60, "一日72tick×20分钟")
