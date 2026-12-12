# 需求：REQ-M09-VM   验收：ACC-M09-VM、ACC-X-STORY-STATIC
# #75 / 中文204BA：海上日入口、持久去重、读档补做（TIME-3）和取消保护。
extends GutTest


class RecordingStory:
	extends StoryService
	var calls: int = 0
	var stop: bool = false
	var replacement: bool = false

	func run_periodic_hooks(ctx: FlowContext) -> FlowResult:
		calls += 1
		if replacement:
			ctx.state = GameState.new()
		return FlowResult.make(FlowResult.Kind.GAME_OVER if stop else FlowResult.Kind.OK)


## ACC-M09-VM-C08
## ACC-M09-VM-C53
## TIME-3：中文1B445→204C0 读档重进日循环时补做一次当日 A0，之后同日不再重复。
func test_multiple_actions_do_not_repeat_and_load_reruns_day_hook_once() -> void:
	var ctx: FlowContext = _context(0, -1)
	var story: RecordingStory = ctx.services.story
	await ctx.services.calendar.prepare_action(ctx)
	await ctx.services.calendar.prepare_action(ctx)
	assert_eq(story.calls, 1)
	var loaded: GameState = GameState.from_dict(ctx.state.to_dict())
	assert_not_null(loaded)
	var services: Services = Services.new()
	services.story = story
	services.calendar = CalendarService.new(loaded)
	var restored: FlowContext = FlowContext.new(
		loaded, null, ScriptedInteraction.new([], fail_test), EventBus.new(), services
	)
	restored.services.calendar.on_load_resume()
	story.request_load_rerun(loaded)
	await restored.services.calendar.prepare_action(restored)
	await restored.services.calendar.prepare_action(restored)
	assert_eq(story.calls, 2)
	assert_eq(restored.state.calendar.tick, 0)


## ACC-M09-VM-C08、ACC-M09-VM-C53、ACC-X-TIME-SEAM-C17、ACC-M05-SEAMS-C05
## TIME-3：午间出港当天不补跑 A0；在海上存档再读档后补做一次，只一次。
func test_noon_departure_skips_but_sea_load_reruns_once() -> void:
	var ctx: FlowContext = _context(30, 0)
	var story: RecordingStory = ctx.services.story
	await ctx.services.calendar.prepare_action(ctx)
	ctx.state.world.current_port_id = -1
	await ctx.services.calendar.prepare_action(ctx)
	assert_eq(story.calls, 0)
	var loaded: GameState = GameState.from_dict(ctx.state.to_dict())
	assert_not_null(loaded)
	var services: Services = Services.new()
	services.story = story
	services.calendar = CalendarService.new(loaded)
	var restored: FlowContext = FlowContext.new(
		loaded, null, ScriptedInteraction.new([], fail_test), EventBus.new(), services
	)
	services.calendar.on_load_resume()
	assert_eq(loaded.to_dict(), ctx.state.to_dict(), "读档采用本身不改状态")
	story.request_load_rerun(loaded)
	await services.calendar.prepare_action(restored)
	await services.calendar.prepare_action(restored)
	assert_eq(story.calls, 1)
	assert_eq(loaded.calendar.tick, 30)


## TIME-3：在港读档不请求补做；出港当天仍按午间出港不跑 A0。
func test_port_load_does_not_request_rerun() -> void:
	var ctx: FlowContext = _context(30, 0)
	var story: RecordingStory = ctx.services.story
	ctx.services.calendar.on_load_resume()
	story.request_load_rerun(ctx.state)
	ctx.state.world.current_port_id = -1
	await ctx.services.calendar.prepare_action(ctx)
	assert_eq(story.calls, 0)


## ACC-M09-VM-C08
func test_new_day_entry_once_after_date_increment_and_before_weather() -> void:
	var ctx: FlowContext = _context(71, -1)
	var story: RecordingStory = ctx.services.story
	var result: FlowResult = await ctx.services.calendar.run_advance(
		ctx, ActionCost.make(ActionCost.Kind.SEA_STEP, 1, &"test")
	)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(story.calls, 1)
	assert_eq(ctx.state.calendar.tick, 0)
	await ctx.services.calendar.prepare_action(ctx)
	assert_eq(story.calls, 1)
	var order: Array[StringName] = []
	for event: GameEvent in ctx.events.history():
		if event.type == &"time.periodic_step" and event.data.step == &"story.run_periodic_hooks":
			order.append(&"a0")
		if event.type == &"time.environment":
			order.append(&"environment")
	assert_eq(order, [&"a0", &"environment"])


## ACC-M09-VM-C54
func test_hook_gameover_closes_calendar_and_replacement_does_not_touch_new_state() -> void:
	var ctx: FlowContext = _context(0, -1)
	var story: RecordingStory = ctx.services.story
	story.stop = true
	var result: FlowResult = await ctx.services.calendar.prepare_action(ctx)
	assert_eq(result.kind, FlowResult.Kind.GAME_OVER)
	assert_false(ctx.services.calendar.can_continue())
	ctx = _context(0, -1)
	story = ctx.services.story
	story.replacement = true
	result = await ctx.services.calendar.prepare_action(ctx)
	assert_eq(result.kind, FlowResult.Kind.LOAD_REQUESTED)
	assert_null(ctx.state.story)


## ACC-M09-VM-C54
func test_date_event_replacement_never_marks_or_runs_new_day_hook() -> void:
	for event_type: StringName in [
		&"time.tick", &"time.day_changed", &"time.month_changed", &"time.year_changed"
	]:
		var ctx: FlowContext = _context(71, -1)
		ctx.state.calendar.month = 11
		ctx.state.calendar.day = 30
		var replacement: FlowContext = _context(0, -1)
		var before: Dictionary = replacement.state.to_dict()
		ctx.events.emitted.connect(
			func(event: GameEvent) -> void:
				if event.type == event_type:
					ctx.state = replacement.state
					ctx.services = replacement.services
		)
		var result: FlowResult = await ctx.services.calendar.run_advance(
			ctx, ActionCost.make(ActionCost.Kind.SEA_STEP, 1, &"test")
		)
		assert_eq(result.kind, FlowResult.Kind.LOAD_REQUESTED, String(event_type))
		assert_eq(replacement.state.to_dict(), before)
		var story: RecordingStory = replacement.services.story
		assert_eq(story.calls, 0)
		for connection: Dictionary in ctx.events.emitted.get_connections():
			var callback: Callable = connection["callable"]
			ctx.events.emitted.disconnect(callback)


func _context(tick: int, port: int) -> FlowContext:
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	state.calendar.tick = tick
	state.world.current_port_id = port
	var services: Services = Services.new()
	services.calendar = CalendarService.new(state)
	services.story = RecordingStory.new()
	return FlowContext.new(
		state, null, ScriptedInteraction.new([], fail_test), EventBus.new(), services
	)
