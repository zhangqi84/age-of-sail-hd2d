# RC-266（用户定 B，现代化改动，按 DEC-MODERNIZE）：旅馆就寝旁加“休息到指定时刻”。
# 原版只有就寝（推进到次日 08:00）；夜访等有时段要求的目标只能反复进出设施耗时。
# 选傍晚、晚上、深夜或午夜，按现有时间推进结算：港内流程把本次进门的耗时换成到目标时刻的 tick 数。
# 已过的时刻不能选；不设休息位、不抽随机，取消回旅馆菜单。
class_name LodgeRestUntilFlow
extends RefCounted

## 目标时刻（一天 72 tick，每 tick 20 分钟）：18:00、20:00、22:00、午夜 0:00（次日）。
const TARGETS: Array[int] = [54, 60, 66, 72]
const LABELS: Array[String] = ["t18", "t20", "t22", "t24"]


static func run(ctx: FlowContext, _port_id: int) -> FlowResult:
	var owner: GameState = ctx.state
	var now: int = ctx.state.calendar.tick
	var menu: MenuSpec = MenuSpec.make(&"lodge.rest_until")
	menu.title = TextRef.ui("lodge.rest_until.title")
	for index: int in TARGETS.size():
		var option: MenuOption = MenuOption.make(
			index, TextRef.ui("lodge.rest_until." + LABELS[index]), TARGETS[index] > now
		)
		if not option.enabled:
			option.hint = [TextRef.ui("lodge.rest_until.past")]
		menu.options.append(option)
	# 保持原四项编号，凌晨才追加当日上午的选项。
	var targets: Array[int] = TARGETS.duplicate()
	if now < 24:
		menu.options.append(MenuOption.make(targets.size(), TextRef.ui("lodge.rest_until.t08")))
		targets.append(24)
	var selected: Choice = await ctx.ui.choose(menu)
	if ctx.state != owner:
		return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
	if selected.cancelled or selected.value < 0 or selected.value >= targets.size():
		return FlowResult.make(FlowResult.Kind.CANCELLED)
	var ticks: int = ticks_until(now, targets[selected.value])
	if ticks <= 0:
		return FlowResult.make(FlowResult.Kind.CANCELLED)
	var result: FlowResult = FlowResult.make()
	result.data["leave_facility"] = true
	result.data["rest_ticks"] = ticks
	return result


## 从当前 tick 到目标时刻还要多少 tick；目标已过为 0。
static func ticks_until(now: int, target: int) -> int:
	return maxi(0, target - now)
