# 验收：无（RC-404 回归：天气门节奏照原版 1F211/20501，研究 dos-joao-clock.md 与 mod03/mod12 的 CAD 语义）
# 海上每步一次环境门：当天起点 tick（CAD）为 0 时每 4 小时（tick%12==0）结算；休息或读档当天起点非 0，到午夜前每格结算。
extends GutTest


class CountingWorld:
	extends RefCounted
	var weather_ticks: Array[int] = []

	func npc_day_slot(_ctx: FlowContext) -> FlowResult:
		return FlowResult.make()

	func run_weather(ctx: FlowContext) -> FlowResult:
		weather_ticks.append(ctx.state.calendar.tick)
		return FlowResult.make()

	func clear_daily_flags(_ctx: FlowContext) -> FlowResult:
		return FlowResult.make()


func context(tick: int) -> FlowContext:
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	state.calendar.tick = tick
	var services: Services = Services.new()
	services.calendar = CalendarService.new(state)
	services.world = CountingWorld.new()
	return FlowContext.new(
		state, null, ScriptedInteraction.new([], fail_test), EventBus.new(), services
	)


## 同 VoyageFlow：每个海上步先过环境门，再推进 1 格。
func sail(ctx: FlowContext, steps: int) -> void:
	for _step: int in steps:
		var gate: FlowResult = await ctx.services.calendar.prepare_action(ctx)
		assert_eq(gate.kind, FlowResult.Kind.OK)
		var moved: FlowResult = await ctx.services.calendar.run_advance(
			ctx, ActionCost.make(ActionCost.Kind.SEA_STEP, 1, &"test")
		)
		assert_eq(moved.kind, FlowResult.Kind.OK)


func ticks(ctx: FlowContext) -> Array[int]:
	var world: CountingWorld = ctx.services.world
	return world.weather_ticks


func test_normal_days_across_midnights_check_every_four_hours_only() -> void:
	var ctx: FlowContext = context(0)
	await sail(ctx, 72 * 3)
	var expected: Array[int] = []
	for _day: int in 3:
		expected.append_array([0, 12, 24, 36, 48, 60])
	assert_eq(ticks(ctx), expected, "连续航行三天：每天 6 次，跨午夜不漏不重")


func test_rest_day_checks_every_step_until_midnight_then_every_four_hours() -> void:
	var ctx: FlowContext = context(50)
	var rested: FlowResult = await ctx.services.calendar.run_advance(
		ctx, ActionCost.make(ActionCost.Kind.CITY_REST, 0, &"test")
	)
	assert_eq(rested.kind, FlowResult.Kind.OK)
	assert_eq(ctx.state.calendar.tick, CalendarRules.REST_START)
	await sail(ctx, 48 + 72)
	var expected: Array[int] = []
	for tick: int in range(CalendarRules.REST_START, CalendarRules.TICKS_PER_DAY):
		expected.append(tick)
	expected.append_array([0, 12, 24, 36, 48, 60])
	assert_eq(ticks(ctx), expected, "原版 CAD=24：休息当天每格检查，次日恢复每 4 小时")


func test_loaded_mid_day_checks_every_step_until_midnight_then_every_four_hours() -> void:
	var ctx: FlowContext = context(5)
	await sail(ctx, 12)
	var expected: Array[int] = []
	for tick: int in range(5, 17):
		expected.append(tick)
	assert_eq(ticks(ctx), expected, "读档于非整 4 小时：CAD 取存档 tick，午夜前每格检查")
	await sail(ctx, 72 - 17 + 72)
	for tick: int in range(17, CalendarRules.TICKS_PER_DAY):
		expected.append(tick)
	expected.append_array([0, 12, 24, 36, 48, 60])
	assert_eq(ticks(ctx), expected, "午夜 CAD 清 0 后恢复每 4 小时")


func test_loaded_on_a_four_hour_boundary_behaves_like_any_mid_day_load() -> void:
	var ctx: FlowContext = context(12)
	await sail(ctx, 3)
	assert_eq(ticks(ctx), [12, 13, 14] as Array[int], "起点非 0 即每格检查，与是否整 4 小时无关")
