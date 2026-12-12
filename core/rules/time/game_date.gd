class_name GameDate
extends RefCounted

var year: int
var month: int
var day: int
var hour: int
var minute: int


static func from_calendar(cal: Calendar) -> GameDate:
	var result: GameDate = GameDate.new()
	# time-catalog/dos-v1/clock：显示1501起；日内72tick，每tick20分钟。
	result.year = 1501 + cal.year_offset
	result.month = cal.month + 1
	result.day = cal.day + 1
	result.hour = IntOps.div_trunc(cal.tick, 3)
	result.minute = cal.tick % 3 * 20
	return result


## RC-065：状态栏显示用日期。原版月结期间日字节就是“当月天数”，时刻已清零（时序不改）。
## 这一刻实际是下月 1 日零时，显示也写下月 1 日：写月末日就成了“7月31日 00:00”，时间往回跳。
static func for_display(cal: Calendar) -> GameDate:
	var result: GameDate = from_calendar(cal)
	var days: int = CalendarRules.month_days(cal.year_offset, cal.month)
	if days > 0 and cal.day >= days:
		result.day = 1
		result.month += 1
		if result.month > CalendarRules.MONTH_DAYS.size():
			result.month = 1
			result.year += 1
	return result
