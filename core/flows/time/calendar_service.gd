# gdlint: disable=max-returns
# 各日/月/年与await替换门就地退出，避免继续提交旧上下文。
class_name CalendarService
extends RefCounted

var _state: GameState
var _periodic: PeriodicFlow = PeriodicFlow.new()
var _schedule: DaySchedule = DaySchedule.new()
var _closed: bool = false
var _busy: bool = false
var _clock: Calendar
var _battle_next: int = 0


func _init(state: GameState) -> void:
	_state = state
	_clock = state.calendar
	_schedule.restore(_clock.tick)


func get_date() -> GameDate:
	return GameDate.from_calendar(_state.calendar)


## #122 CH 1E95A色表取时；只读，不推进日程。
func get_clock() -> int:
	return _state.calendar.tick


func run_advance(ctx: FlowContext, cost: ActionCost) -> FlowResult:
	if (
		not owns(ctx)
		or _closed
		or _busy
		or cost == null
		or cost.ticks < 0
		or not CalendarRules.valid(_state.calendar)
	):
		Diagnostics.error(&"time.invalid_advance")
		return FlowResult.make(FlowResult.Kind.CANCELLED)
	_busy = true
	var answer: FlowResult = await _advance(ctx, cost)
	_busy = false
	return answer


func _advance(ctx: FlowContext, cost: ActionCost) -> FlowResult:
	var rest: bool = cost.kind == ActionCost.Kind.CITY_REST
	var remaining: int = (
		CalendarRules.cost_of(cost.kind, null, _state.calendar.tick) if rest else cost.ticks
	)
	while remaining > 0:
		var cal: Calendar = _state.calendar
		var used: int = mini(remaining, CalendarRules.TICKS_PER_DAY - cal.tick)
		cal.tick += used
		remaining -= used
		ctx.events.emit(&"time.tick", {"date": cal.to_dict(), "source": cost.source})
		if not owns(ctx):
			return replaced()
		var caught: FlowResult = await _schedule.catch_up(ctx, cal.tick)
		if not owns(ctx):
			return replaced()
		if caught.kind != FlowResult.Kind.OK:
			_warn_interrupted()
			return caught
		if cal.tick < CalendarRules.TICKS_PER_DAY:
			break
		# 205D6日结先于1B2E9日期递增；月业务看到原月份，年业务看到递增后的年。
		var result: FlowResult = await _periodic.run(ctx, PeriodicFlow.DAILY_STEPS)
		if not owns(ctx):
			return replaced()
		# 日结G中断也不省略已定次日起点的0..23追赶；Load另有F0门。
		if result.kind != FlowResult.Kind.LOAD_REQUESTED:
			_schedule.start_tick = CalendarRules.REST_START if rest else 0
			_schedule.cursor = 0
			caught = await _schedule.catch_up(ctx, _schedule.start_tick)
			if not owns(ctx):
				return replaced()
			if caught.kind == FlowResult.Kind.LOAD_REQUESTED or result.kind == FlowResult.Kind.OK:
				result = caught
		if result.kind != FlowResult.Kind.OK:
			_warn_interrupted()
			return result
		cal.tick = CalendarRules.REST_START if rest else 0
		cal.day += 1
		if cal.day >= CalendarRules.month_days(cal.year_offset, cal.month):
			result = await _periodic.run(ctx, PeriodicFlow.MONTHLY_STEPS)
			if not owns(ctx):
				return replaced()
			if result.kind != FlowResult.Kind.OK:
				_warn_interrupted()
				return result
			cal.day = 0
			cal.month += 1
			if cal.month == CalendarRules.MONTH_DAYS.size():
				cal.month = 0
				cal.year_offset = IntOps.u8(cal.year_offset + 1)
				result = await _periodic.run(ctx, PeriodicFlow.YEARLY_STEPS)
				if not owns(ctx):
					return replaced()
				ctx.events.emit(&"time.year_changed", {"date": cal.to_dict()})
				if not owns(ctx):
					return replaced()
				if result.kind != FlowResult.Kind.OK:
					_warn_interrupted()
					return result
				# 中文1B32D..1B338（英文EN1B21F）：年偏移>52退休，Pub已递增。
				if cal.year_offset > 52:
					_closed = true
					return FlowResult.make(FlowResult.Kind.GAME_OVER, 0x10)
			ctx.events.emit(&"time.month_changed", {"date": cal.to_dict()})
			if not owns(ctx):
				return replaced()
		ctx.events.emit(&"time.day_changed", {"date": cal.to_dict()})
		if not owns(ctx):
			return replaced()
		result = await _periodic.run_day_entry(ctx, true)
		if not owns(ctx):
			return replaced()
		if result.kind != FlowResult.Kind.OK:
			_warn_interrupted()
			return result
	return FlowResult.make()


func _warn_interrupted() -> void:
	_closed = true
	# TODO(needs-research): NR-M3B-TIME-01：任意可取消周期的可重入点未发布。
	# 保守废弃旧服务，保留已写入副作用；不得将半结算状态继续或作为正常存档。
	Diagnostics.warn(&"time.context_closed")


func can_continue() -> bool:
	return not _closed and not _busy and _state.calendar == _clock and CalendarRules.valid(_clock)


## K13采用新状态后新建Services再调用；不修改日期，不允许复活旧半结算上下文。
func on_load_resume() -> void:
	if _closed or _busy or _state.calendar != _clock or not CalendarRules.valid(_clock):
		Diagnostics.error(&"time.resume_requires_new_context")
		return
	_schedule.restore(_clock.tick)
	_battle_next = 0
	# TIME-3：不再把当日标为已检查；海上日剧情检查由 StoryService.request_load_rerun 补做一次。


func strategic_slot() -> int:
	return _schedule.active_slot


func strategic_fleet_uid() -> int:
	return _schedule.active_fleet_uid


## 中文204BA..20512：海上（CAE=FF）先走日入口，港内跳过；环境门1F211港内海上共用，随后才是行动分派203D2。
func prepare_action(ctx: FlowContext, at_sea: bool = true) -> FlowResult:
	if can_continue() and owns(ctx):
		_busy = true
		var result: FlowResult = FlowResult.make()
		if at_sea:
			result = await _periodic.run_day_entry(ctx)
		if owns(ctx) and result.kind == FlowResult.Kind.OK:
			result = await _schedule.environment(ctx)
		_busy = false
		if not owns(ctx):
			return replaced()
		if result.kind != FlowResult.Kind.OK:
			_closed = true
		return result
	return FlowResult.make(FlowResult.Kind.CANCELLED)


## 原夜幕在入口/重轮检查，seq0..39为完成序位；未完成回合不调用余下序位。
func battle_round(seq: int) -> bool:
	if not can_continue() or _clock.tick >= 63:
		_battle_next = 0
		return false
	if seq != _battle_next or seq < 0 or seq > 39:
		Diagnostics.warn(&"time.battle_sequence", {"expected": _battle_next, "actual": seq})
		_battle_next = 0
		return false
	_battle_next = (seq + 1) % 40
	var ticks: int = CalendarRules.battle_round_ticks(seq)
	_clock.tick += ticks
	return ticks != 0


## 战斗结束先追已耗时隙后检查终止；正常返回的海上父层仍需另一次SEA_STEP。
func finish_battle(ctx: FlowContext, result: FlowResult) -> FlowResult:
	_battle_next = 0
	if not owns(ctx):
		return replaced()
	# CombatService与海上父层可能再次展开同一结果；即使服务已关闭也必须透传。
	# 若F4发生于catch_up内，_busy也可能仍为true，不得在此降级成CANCELLED。
	if result.kind == FlowResult.Kind.GAME_OVER and result.data.get("reason", "") == "ending":
		_closed = true
		return result
	if _closed or _busy:
		if result.kind in [FlowResult.Kind.GAME_OVER, FlowResult.Kind.RETURN_TO_TITLE]:
			_closed = true
			return result
		return FlowResult.make(FlowResult.Kind.CANCELLED)
	if result.kind == FlowResult.Kind.LOAD_REQUESTED:
		_closed = true
		return result
	_busy = true
	var caught: FlowResult = await _schedule.catch_up(ctx, _clock.tick)
	_busy = false
	if not owns(ctx):
		return replaced()
	if caught.kind != FlowResult.Kind.OK:
		_warn_interrupted()
		result = caught
	if result.kind in [FlowResult.Kind.GAME_OVER, FlowResult.Kind.RETURN_TO_TITLE]:
		_closed = true
	return result


## await前后都验证状态与服务所有权，读档替换后旧栈不能写新状态。
func owns(ctx: FlowContext) -> bool:
	return (
		ctx.state == _state
		and _state.calendar == _clock
		and (ctx.services.calendar == null or ctx.services.calendar == self)
	)


func replaced() -> FlowResult:
	_closed = true
	return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)


## #106 中文1BA1A：仅恢复调度缓存，不推进日期、不播种海上日标记。
func on_new_game_resume() -> void:
	_schedule.restore(_clock.tick)
	_battle_next = 0
