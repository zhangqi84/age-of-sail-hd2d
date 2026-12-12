# 需求：REQ-M04-CLOCK   验收：ACC-M04-CLOCK、ACC-M04-COST、ACC-M04-RETURN、ACC-X-TIME-SEAM、ACC-M05-SEAMS
extends GutTest


class RecordingWorld:
	extends RefCounted
	var slots: Array[int] = []
	var weather_count: int = 0
	var daily_kind: FlowResult.Kind = FlowResult.Kind.OK
	var daily_calls: int = 0

	func npc_day_slot(ctx: FlowContext) -> FlowResult:
		slots.append(ctx.services.calendar.strategic_slot())
		return FlowResult.make()

	func run_weather(_ctx: FlowContext) -> FlowResult:
		weather_count += 1
		return FlowResult.make()

	func clear_daily_flags(_ctx: FlowContext) -> FlowResult:
		daily_calls += 1
		return FlowResult.make(daily_kind)


func context(tick: int = 0) -> FlowContext:
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	state.calendar.tick = tick
	var services: Services = Services.new()
	services.calendar = CalendarService.new(state)
	services.world = RecordingWorld.new()
	return FlowContext.new(
		state, null, ScriptedInteraction.new([], fail_test), EventBus.new(), services
	)


## ACC-M04-COST-C17、ACC-M04-RETURN-C01、ACC-M04-RETURN-C04、ACC-X-TIME-SEAM-C05、ACC-X-TIME-SEAM-C12
func test_forty_completed_sequences_and_parent_tick_are_separate() -> void:
	var ctx: FlowContext = context(20)
	var calendar: CalendarService = ctx.services.calendar
	for seq: int in 40:
		assert_eq(calendar.battle_round(seq), seq == 39)
	assert_eq(ctx.state.calendar.tick, 21)
	await calendar.finish_battle(ctx, FlowResult.make())
	await calendar.run_advance(ctx, ActionCost.make(ActionCost.Kind.SEA_STEP, 1, &"test"))
	assert_eq(ctx.state.calendar.tick, 22)
	var world: RecordingWorld = ctx.services.world
	assert_eq(world.slots, [20, 21])
	assert_eq(ctx.rng.main.seed_state, 0)


## ACC-M04-COST-C17、ACC-M04-RETURN-C02、ACC-M04-RETURN-C03、ACC-X-TIME-SEAM-C06
func test_night_entry_and_incomplete_round_do_not_add_battle_time() -> void:
	var ctx: FlowContext = context(63)
	for seq: int in 40:
		assert_false(ctx.services.calendar.battle_round(seq))
	assert_eq(ctx.state.calendar.tick, 63)
	await ctx.services.calendar.run_advance(
		ctx, ActionCost.make(ActionCost.Kind.SEA_STEP, 1, &"test")
	)
	assert_eq(ctx.state.calendar.tick, 64)
	ctx = context(20)
	for seq: int in 17:
		assert_false(ctx.services.calendar.battle_round(seq))
	await ctx.services.calendar.finish_battle(ctx, FlowResult.make(FlowResult.Kind.GAME_OVER))
	assert_eq(ctx.state.calendar.tick, 20)
	assert_false(ctx.services.calendar.can_continue())


## ACC-M04-CLOCK-C15、ACC-M04-RETURN-C05、ACC-M04-RETURN-C06、ACC-X-TIME-SEAM-C08
func test_termination_catches_up_before_gate_but_load_does_not() -> void:
	for kind: FlowResult.Kind in [FlowResult.Kind.GAME_OVER, FlowResult.Kind.LOAD_REQUESTED]:
		var ctx: FlowContext = context(20)
		for seq: int in 40:
			ctx.services.calendar.battle_round(seq)
		var answer: FlowResult = await ctx.services.calendar.finish_battle(
			ctx, FlowResult.make(kind)
		)
		assert_eq(answer.kind, kind)
		var world: RecordingWorld = ctx.services.world
		var expected: Array[int] = []
		if kind != FlowResult.Kind.LOAD_REQUESTED:
			expected.append(20)
		assert_eq(world.slots, expected)
		assert_eq(ctx.state.calendar.tick, 21)
		assert_false(ctx.services.calendar.can_continue())


func test_closed_or_busy_battle_parent_preserves_all_terminal_results() -> void:
	for busy: bool in [false, true]:
		for kind: FlowResult.Kind in [FlowResult.Kind.GAME_OVER, FlowResult.Kind.RETURN_TO_TITLE]:
			var ctx: FlowContext = context(20)
			var calendar: CalendarService = ctx.services.calendar
			calendar._busy = busy
			calendar._closed = not busy
			var trigger: FlowResult = FlowResult.make(kind, 0x1a)
			trigger.data["battle_result"] = 7
			var result: FlowResult = await calendar.finish_battle(ctx, trigger)
			assert_same(result, trigger)
			assert_eq(result.kind, kind)
			assert_eq(result.value, 0x1a)
			var battle_result: int = result.data.get("battle_result", -1)
			assert_eq(battle_result, 7)
			assert_eq((ctx.services.world as RecordingWorld).slots, [])


## ACC-M04-CLOCK-C13、ACC-M04-CLOCK-C16、ACC-M04-COST-C03
func test_rest_post_midnight_catchup_skips_70_71_and_runs_despite_terminal_daily_result() -> void:
	var ctx: FlowContext = context(69)
	var world: RecordingWorld = ctx.services.world
	world.daily_kind = FlowResult.Kind.GAME_OVER
	var answer: FlowResult = await ctx.services.calendar.run_advance(
		ctx, ActionCost.make(ActionCost.Kind.CITY_REST, 0, &"test")
	)
	assert_eq(answer.kind, FlowResult.Kind.GAME_OVER)
	var expected: Array[int] = [69]
	for slot: int in 24:
		expected.append(slot)
	assert_eq(world.slots, expected)
	assert_eq(world.daily_calls, 1)
	var before: Dictionary = ctx.state.to_dict()
	answer = await ctx.services.calendar.run_advance(
		ctx, ActionCost.make(ActionCost.Kind.CUSTOM, 1, &"test")
	)
	assert_eq(answer.kind, FlowResult.Kind.CANCELLED)
	assert_eq(ctx.state.to_dict(), before)
	assert_eq(world.daily_calls, 1)
	ctx.services.calendar.on_load_resume()
	assert_false(ctx.services.calendar.can_continue(), "旧服务不能复活半结算状态")


## ACC-M04-CLOCK-C14、ACC-X-TIME-SEAM-C14、ACC-M05-SEAMS-C09
func test_fresh_loaded_state_restores_date_without_replaying_old_work() -> void:
	var ctx: FlowContext = context(37)
	# TIME-3：读档采用不改状态（不再标记当日已检查，A0 由剧情服务补做）。
	var expected: GameState = ctx.state.duplicate_state()
	ctx.services.calendar.on_load_resume()
	assert_eq(ctx.state.to_dict(), expected.to_dict())
	var world: RecordingWorld = ctx.services.world
	assert_true(world.slots.is_empty())
	await ctx.services.calendar.prepare_action(ctx)
	await ctx.services.calendar.run_advance(
		ctx, ActionCost.make(ActionCost.Kind.SEA_STEP, 1, &"test")
	)
	assert_eq(world.slots, [37])
	assert_eq(world.weather_count, 1, "saved start非0每轮环境门")
	ctx = context()
	world = ctx.services.world
	await ctx.services.calendar.prepare_action(ctx)
	await ctx.services.calendar.run_advance(
		ctx, ActionCost.make(ActionCost.Kind.SEA_STEP, 1, &"test")
	)
	await ctx.services.calendar.prepare_action(ctx)
	assert_eq(world.weather_count, 1, "start0只有12倍数环境门")


class ReplacingWorld:
	extends RefCounted
	var where: String = "slot"
	var calls: int = 0

	func replace(ctx: FlowContext) -> FlowResult:
		calls += 1
		ctx.state = GameState.from_dict(SyntheticData.state_dict())
		ctx.state.calendar.tick = 37
		ctx.services.calendar = CalendarService.new(ctx.state)
		return FlowResult.make()

	func npc_day_slot(ctx: FlowContext) -> FlowResult:
		return replace(ctx) if where == "slot" else FlowResult.make()

	func clear_daily_flags(ctx: FlowContext) -> FlowResult:
		return replace(ctx) if where == "daily" else FlowResult.make()


## ACC-M04-CLOCK-C15、ACC-X-TIME-SEAM-C07、ACC-M05-SEAMS-C14
func test_callback_adopting_loaded_state_aborts_old_stack_without_advancing_new_state() -> void:
	for where: String in ["slot", "daily"]:
		var ctx: FlowContext = context(69)
		var old_state: GameState = ctx.state
		var old_calendar: CalendarService = ctx.services.calendar
		var world: ReplacingWorld = ReplacingWorld.new()
		world.where = where
		ctx.services.world = world
		var answer: FlowResult = await old_calendar.run_advance(
			ctx, ActionCost.make(ActionCost.Kind.CITY_REST, 0, &"test.replace")
		)
		assert_eq(answer.kind, FlowResult.Kind.LOAD_REQUESTED)
		assert_eq(world.calls, 1)
		assert_eq(ctx.state.calendar.tick, 37)
		assert_eq(ctx.state.calendar.day, 0)
		assert_eq(ctx.state.party.days_at_sea, 0)
		assert_eq(old_state.party.days_at_sea, 0)
		assert_false(old_calendar.can_continue())
		assert_true(ctx.services.calendar.can_continue())


class DelayWorld:
	extends RecordingWorld
	var delay_msec: int = 0

	func npc_day_slot(ctx: FlowContext) -> FlowResult:
		OS.delay_msec(delay_msec)
		return super(ctx)

	func run_weather(ctx: FlowContext) -> FlowResult:
		OS.delay_msec(delay_msec)
		return super(ctx)


func _timed_run(delay: int) -> Dictionary:
	var ctx: FlowContext = context(20)
	var world: DelayWorld = DelayWorld.new()
	world.delay_msec = delay
	ctx.services.world = world
	var calendar: CalendarService = ctx.services.calendar
	var started: int = Time.get_ticks_msec()
	await calendar.prepare_action(ctx)
	for seq: int in 40:
		calendar.battle_round(seq)
		OS.delay_msec(delay / 10)
	await calendar.finish_battle(ctx, FlowResult.make())
	await calendar.run_advance(ctx, ActionCost.make(ActionCost.Kind.SEA_STEP, 1, &"test.step"))
	await calendar.run_advance(ctx, ActionCost.make(ActionCost.Kind.CITY_REST, 0, &"test.rest"))
	return {
		"state": ctx.state.to_dict(),
		"slots": world.slots.duplicate(),
		"weather": world.weather_count,
		"host_msec": Time.get_ticks_msec() - started
	}


## ACC-M04-CLOCK-C03、ACC-M04-RETURN-C13、ACC-X-TIME-SEAM-C13、ACC-M05-SEAMS-C17
func test_host_wall_clock_delays_do_not_change_game_ticks_catchup_or_random() -> void:
	var quick: Dictionary = await _timed_run(0)
	var slow: Dictionary = await _timed_run(15)
	var slow_msec: int = slow.host_msec
	assert_true(slow_msec >= 15 * 30, "宿主确实经过了可观测的墙钟时间")
	var slow_state: Dictionary = slow.state
	var quick_state: Dictionary = quick.state
	assert_eq(slow_state, quick_state, "日历、随机与全部状态不随宿主计时变化")
	var slow_slots: Array = slow.slots
	var slots: Array = quick.slots
	assert_eq(slow_slots, slots)
	var slow_weather: int = slow.weather
	var quick_weather: int = quick.weather
	assert_eq(slow_weather, quick_weather)
	var expected: Array[int] = [20, 21]
	for slot: int in range(22, 70):
		expected.append(slot)
	for slot: int in 24:
		expected.append(slot)
	assert_eq(slots, expected, "战斗tick、父层INC、就寝日内及日后追赶各按原顺序")
	var calendar: Dictionary = quick_state.calendar
	assert_eq(calendar, {"year_offset": 0, "month": 0, "day": 1, "tick": 24})


## ACC-M04-RETURN-C11
func test_out_of_order_or_out_of_range_battle_sequence_is_rejected_and_restarts() -> void:
	var ctx: FlowContext = context(20)
	var calendar: CalendarService = ctx.services.calendar
	Diagnostics.clear()
	assert_false(calendar.battle_round(0))
	assert_false(calendar.battle_round(2), "跳过序位1")
	var code: StringName = Diagnostics.history()[-1].code
	assert_eq(code, &"time.battle_sequence")
	for seq: int in [-1, 40]:
		assert_false(calendar.battle_round(seq))
	# 拒绝后从序位0重新开始完整回合，才产生一次tick。
	for seq: int in 39:
		assert_false(calendar.battle_round(seq))
	assert_true(calendar.battle_round(39))
	assert_eq(ctx.state.calendar.tick, 21)
	assert_eq(ctx.rng.main.seed_state, 0)


## ACC-M04-RETURN-C16
func test_partial_battle_saved_at_sea_step_loads_with_fresh_round_sequence() -> void:
	var ctx: FlowContext = context(30)
	for seq: int in 17:
		ctx.services.calendar.battle_round(seq)
	await ctx.services.calendar.finish_battle(ctx, FlowResult.make())
	await ctx.services.calendar.run_advance(
		ctx, ActionCost.make(ActionCost.Kind.SEA_STEP, 1, &"test.step")
	)
	var store: SaveStore = SaveStore.new(MemorySaveBackend.new())
	assert_eq(store.save("slot_01", SaveData.capture(ctx.state, 1)), OK)
	var loaded: SaveLoadResult = store.load("slot_01")
	assert_eq(loaded.error, OK)
	assert_eq(loaded.state.calendar.tick, 31, "未完成回合不计时，父层INC一次")
	var calendar: CalendarService = CalendarService.new(loaded.state)
	calendar.on_load_resume()
	Diagnostics.clear()
	for seq: int in 39:
		assert_false(calendar.battle_round(seq))
	assert_true(calendar.battle_round(39))
	assert_eq(loaded.state.calendar.tick, 32)
	for entry: Dictionary in Diagnostics.history():
		var logged: StringName = entry.code
		assert_ne(logged, &"time.battle_sequence")


## ACC-M04-CLOCK-C13
func test_daily_request_count_follows_saved_start_end_and_next_start_formula() -> void:
	# 每舰f当日请求 = 1[s<=f<min(e,70)] + 1[0<=f<min(n,70)]；三组(s,e,n)。
	var samples: Array[Array] = [[0, 72, 0], [0, 72, 24], [24, 72, 0]]
	for sample: Array in samples:
		var start: int = sample[0]
		var end: int = sample[1]
		var next: int = sample[2]
		var ctx: FlowContext = context(start)
		var cost: ActionCost = (
			ActionCost.make(ActionCost.Kind.CITY_REST, 0, &"test.rest")
			if next == CalendarRules.REST_START
			else ActionCost.make(ActionCost.Kind.CUSTOM, end - start, &"test.day")
		)
		var answer: FlowResult = await ctx.services.calendar.run_advance(ctx, cost)
		assert_eq(answer.kind, FlowResult.Kind.OK)
		var world: RecordingWorld = ctx.services.world
		var counts: Array[int] = []
		counts.resize(72)
		for slot: int in world.slots:
			counts[slot] += 1
		for fleet: int in 72:
			var expected: int = (
				(1 if start <= fleet and fleet < mini(end, 70) else 0)
				+ (1 if fleet < mini(next, 70) else 0)
			)
			assert_eq(counts[fleet], expected, "s/e/n=%s 舰%d" % [sample, fleet])
