# MOD04 day.environment/day.catchup/day.postcatchup；DOS没有Windows墙钟等待。
class_name DaySchedule
extends RefCounted

# 中文20484..205B5：只调度70个原时隙；70/71无记录，非舰队身份上界。
const ORIGINAL_SCHEDULE_SLOTS: int = 70

var start_tick: int = 0
var cursor: int = 0
var active_slot: int = -1
var active_fleet_uid: int = -1
var _warned: Dictionary[StringName, bool] = {}


func restore(tick: int) -> void:
	# 新采用的存档日期既是起点；不重放之前的战略/天气/输入。
	start_tick = tick
	cursor = tick


func environment(ctx: FlowContext) -> FlowResult:
	if start_tick == 0 and ctx.state.calendar.tick % 12 != 0:
		return FlowResult.make()
	var owner: GameState = ctx.state
	var services: Services = ctx.services
	var clock: Calendar = owner.calendar
	var calendar: CalendarService = ctx.services.calendar
	var service: RefCounted = ctx.services.world
	var skipped: bool = service == null or not service.has_method("run_weather")
	var result: FlowResult = FlowResult.make()
	if skipped:
		warn_once(&"time.weather_unwired")
	else:
		result = await Callable(service, "run_weather").call(ctx)
	if (
		ctx.state != owner
		or owner.calendar != clock
		or ctx.services != services
		or ctx.services.calendar != calendar
		or ctx.services.world != service
	):
		return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
	if result == null:
		Diagnostics.error(&"time.invalid_weather_result")
		return FlowResult.make(FlowResult.Kind.CANCELLED)
	ctx.events.emit(&"time.environment", {"tick": ctx.state.calendar.tick, "skipped": skipped})
	return result


func catch_up(ctx: FlowContext, target: int) -> FlowResult:
	var owner: GameState = ctx.state
	var clock: Calendar = owner.calendar
	var calendar: CalendarService = ctx.services.calendar
	var pending: FlowResult = FlowResult.make()
	while cursor < mini(target, CalendarRules.TICKS_PER_DAY):
		active_slot = cursor
		active_fleet_uid = -1
		cursor += 1  # 回调可中断，已交付时隙不重放。
		if active_slot >= ORIGINAL_SCHEDULE_SLOTS:
			continue  # 原调度70/71没有对应记录；不是扩展实体ID上界。
		for fleet: Fleet in ctx.state.fleets:
			if fleet.slot == active_slot:
				active_fleet_uid = fleet.uid
				break
		var service: RefCounted = ctx.services.world
		var skipped: bool = service == null or not service.has_method("npc_day_slot")
		if skipped:
			warn_once(&"time.npc_day_slot_unwired")
		else:
			var result: FlowResult = await Callable(service, "npc_day_slot").call(ctx)
			if ctx.state != owner or owner.calendar != clock or ctx.services.calendar != calendar:
				return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
			if result == null:
				result = FlowResult.make(FlowResult.Kind.CANCELLED)
			if result.kind == FlowResult.Kind.LOAD_REQUESTED:
				return result  # F0先于追赶和G；新上下文不能继续旧调用栈。
			if (
				result.kind == FlowResult.Kind.GAME_OVER
				and result.data.get("reason", "") == "ending"
			):
				return result  # F4不返回MAIN，后续时隙不可写结局快照。
			if result.kind != FlowResult.Kind.OK and pending.kind == FlowResult.Kind.OK:
				pending = result
		ctx.events.emit(
			&"time.strategic_slot",
			{"slot": active_slot, "fleet_uid": active_fleet_uid, "skipped": skipped}
		)
	active_slot = -1
	active_fleet_uid = -1
	return pending


func warn_once(code: StringName) -> void:
	if not _warned.has(code):
		_warned[code] = true
		Diagnostics.warn(code)
