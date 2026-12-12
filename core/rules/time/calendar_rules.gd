# REQ-M04-CLOCK：time-catalog/dos-v1/clock/calendar.json、transitions.json。
class_name CalendarRules
extends RefCounted

# 英文 DOS 1B115 / 表461C8；月、日零基，显示年与算法年相差1。
const MONTH_DAYS: Array[int] = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
# EN 2052F/1E95E（午夜72，休息次日24）、209E8（开放建筑R3+2）。
const TICKS_PER_DAY: int = 72
const REST_START: int = 24
const BUILDING_COST: Dictionary[String, int] = {"base": 2, "random_bound": 3, "closed": 0}


## MOD04 BATTLE-NORMAL：seq为本回合0..39已完成序位；只有39增加tick。
static func battle_round_ticks(seq: int) -> int:
	return 1 if seq == 39 else 0


static func month_days(year_offset: int, month: int) -> int:
	if month < 0 or month >= MONTH_DAYS.size():
		return 0
	var year: int = 1500 + IntOps.u8(year_offset)
	# EN 1B0DD：保留原版非公历判定，不能“修正”为现代闰年。
	var leap: bool = year % 4 == 0 and year % 100 == 0 and year % 400 != 0
	return MONTH_DAYS[month] + (1 if month == 1 and leap else 0)


static func cost_of(
	kind: ActionCost.Kind, rng: GameRng = null, tick: int = 0, is_open: bool = true
) -> int:
	match kind:
		ActionCost.Kind.CITY_BUILDING:
			if not is_open:
				return BUILDING_COST.closed
			if rng == null:
				Diagnostics.error(&"time.missing_rng")
				return -1
			return BUILDING_COST.base + rng.roll(BUILDING_COST.random_bound, &"time.building")
		ActionCost.Kind.CITY_REST:
			return TICKS_PER_DAY - tick
		ActionCost.Kind.SEA_STEP:
			# EN 20521，仅数值合同；TM4父层门序不在本批实现。
			return 1
		_:
			Diagnostics.warn(&"time.cost_requires_explicit_ticks", {"kind": kind})
			return -1


## 纯日历运算；业务调度用CalendarService逐边界推进，不能先推进多日再补业务。
static func add_ticks(cal: Calendar, count: int) -> Array[StringName]:
	var boundaries: Array[StringName] = []
	if count < 0 or not valid(cal):
		Diagnostics.error(&"time.invalid_advance")
		return boundaries
	cal.tick += count
	while cal.tick >= TICKS_PER_DAY:
		cal.tick -= TICKS_PER_DAY
		cal.day += 1
		boundaries.append(&"day")
		if cal.day >= month_days(cal.year_offset, cal.month):
			cal.day = 0
			cal.month += 1
			boundaries.append(&"month")
			if cal.month == MONTH_DAYS.size():
				cal.month = 0
				cal.year_offset = IntOps.u8(cal.year_offset + 1)
				boundaries.append(&"year")
	return boundaries


static func valid(cal: Calendar) -> bool:
	return (
		cal != null
		and cal.year_offset >= 0
		and cal.year_offset <= 255
		and cal.day >= 0
		and cal.day < month_days(cal.year_offset, cal.month)
		and cal.tick >= 0
		and cal.tick < TICKS_PER_DAY
	)
