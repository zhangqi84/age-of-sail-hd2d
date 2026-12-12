# TM-3：顺序来自 time-catalog/dos-v1/periodic/schedule.csv。
class_name PeriodicFlow
extends RefCounted

# WORLD-MIDNIGHT / EN 1E95E。起始tick由CalendarService处理；重绘交给事件。
# 日内NPC追赶和天气触发是TM4/航行层接口，不能误塞成每午夜一次。
const DAILY_STEPS: Array[StringName] = [
	&"world.clear_daily_flags",
	&"calendar.advance_shared_day",
	&"fleet.daily_consumption",
	&"world.ports_daily",
	&"world.special_ports_daily",
	&"world.balm_daily"
]
# MONTH-WORLD 1E16D，依次展开MONTH-NATION/REBUILD/PERSONNEL，避免重复执行父子步骤。
const MONTHLY_STEPS: Array[StringName] = [
	&"world.season_items_monthly",
	&"world.bank_monthly",
	&"world.ports_monthly",
	&"world.nation_profit_monthly",
	&"world.nation_strategy_monthly",
	&"world.relations_monthly",
	&"world.merchant_rebuild_monthly",
	&"world.convoy_rebuild_monthly",
	&"world.voyager_rebuild_monthly",
	&"world.commander_activate_monthly",
	&"world.aid_monthly",
	&"world.free_personnel_monthly",
	&"world.rival_growth_monthly",
	&"world.ships_monthly",
	&"fleet.pay_wages"
]
# YEAR / EN 1B214：退休判断不跳过人物和Pub递增；退休返回在表执行后处理。
const YEARLY_STEPS: Array[StringName] = [&"fleet.persons_yearly", &"calendar.pub_yearly"]
var _warned: Dictionary[StringName, bool] = {}


## K11拥有日入口去重状态；time仅调服务并发布既有步骤通知。
func run_day_entry(ctx: FlowContext, advancing_day: bool = false) -> FlowResult:
	if ctx.services.story == null:
		if not _warned.has(&"story.run_sea_day_entry"):
			_warned[&"story.run_sea_day_entry"] = true
			Diagnostics.warn(&"time.step_unwired", {"step": &"story.run_sea_day_entry"})
		return FlowResult.make()
	var owner: GameState = ctx.state
	var services: Services = ctx.services
	var clock: Calendar = owner.calendar
	var result: FlowResult = await ctx.services.story.run_sea_day_entry(ctx, advancing_day)
	if ctx.state != owner or ctx.services != services or owner.calendar != clock:
		return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
	if result.data.get("sea_day_hook_ran", false):
		ctx.events.emit(
			&"time.periodic_step", {"step": &"story.run_periodic_hooks", "skipped": false}
		)
	return result


## 外部服务回调统一接收FlowContext，返回FlowResult；null或未实现的方法均不可调用。
func run(ctx: FlowContext, steps: Array[StringName]) -> FlowResult:
	var owner: GameState = ctx.state
	var clock: Calendar = owner.calendar
	var calendar: CalendarService = ctx.services.calendar
	for step: StringName in steps:
		var skipped: bool = false
		var result: FlowResult = FlowResult.make()
		match step:
			&"calendar.advance_shared_day":
				# EN 1E95E shared day BYTE++；字段历史名days_at_sea，实际日结无港口门。
				ctx.state.party.days_at_sea = IntOps.u8(ctx.state.party.days_at_sea + 1)
			&"calendar.pub_yearly":
				PubAgingRules.yearly(ctx.state.pub_npcs)
			&"fleet.daily_consumption":
				skipped = ctx.services.fleet == null
				if not skipped:
					result = await ctx.services.fleet.run_daily_consumption(ctx)
				elif not _warned.has(step):
					Diagnostics.warn(&"time.step_unwired", {"step": step})
					_warned[step] = true
			_:
				var pieces: PackedStringArray = String(step).split(".")
				var service: RefCounted = ctx.services.get(pieces[0])
				skipped = service == null or not service.has_method(pieces[1])
				if skipped:
					if not _warned.has(step):
						Diagnostics.warn(&"time.step_unwired", {"step": step})
						_warned[step] = true
				else:
					result = await Callable(service, pieces[1]).call(ctx)
		if ctx.state != owner or owner.calendar != clock or ctx.services.calendar != calendar:
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		ctx.events.emit(&"time.periodic_step", {"step": step, "skipped": skipped})
		if result == null:
			Diagnostics.error(&"time.invalid_step_result", {"step": step})
			return FlowResult.make(FlowResult.Kind.CANCELLED)
		if result.kind != FlowResult.Kind.OK:
			return result
	return FlowResult.make()
