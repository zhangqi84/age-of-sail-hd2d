# EC-6：每次交互后校验原上下文；读档不能把旧选择写到新状态。
class_name HarborDialog
extends RefCounted

## 契约 29（portrait-callsites.md 2CB79 粮食不足、2D2EC 只剩旗舰、2D433 没人能当船长）：参谋（副官优先）说。
const ADVISOR_MESSAGES: Array[int] = [59, 279, 285]

var ctx: FlowContext
var services: Services
var calendar: CalendarService
## A3 码-03：上一次带卡的问话里玩家点了卡上的文字钮（调配给）。
var linked: bool = false
var quick_supply: bool = false
var _cursors: Dictionary[StringName, MenuSpec.Cursor] = {}


func _init(context: FlowContext) -> void:
	ctx = context
	services = ctx.services
	calendar = services.calendar


func valid() -> bool:
	return ctx.services == services and calendar.owns(ctx) and calendar.can_continue()


func result() -> FlowResult:
	return FlowResult.make(FlowResult.Kind.OK if valid() else FlowResult.Kind.LOAD_REQUESTED)


## reason 非空时在原版台词之后另起一框写明原因（DEC-DEPART-REASON）。原因是旁白、台词是参谋开口，
## 分两框才能一框挂名牌、一框不挂（RC-165，主导 11-02）；文字框不取随机，分框不影响原版随机顺序。
## card：HD 皮肤改用清单卡（A3 码-03），只影响表现；卡上点了文字钮时 linked 为真。
func show(
	code: int, args: Array = [], reason: TextRef = null, card: ConfirmCardSpec = null
) -> bool:
	var advisor: bool = code in ADVISOR_MESSAGES
	if advisor:
		DialogPortrait.show_advisor(ctx)
	var line: TextRef = TextRef.ui("harbor.message", [code] + args)
	# RC-035（用户 11-09）：原台词与原因合成一句，由店员一次说完，不另起一页。
	if reason != null:
		line = TextRef.ui("harbor.message_reason", [line, reason])
	var seen: Choice = await ctx.ui.show_text(line, card)
	linked = card != null and seen.value == ConfirmCardSpec.LINK
	quick_supply = card != null and card.action != null and seen.value == ConfirmCardSpec.ACTION
	if advisor:
		DialogPortrait.close(ctx)
	return valid()


## A3 码-05：两句原台词并成一页（船坞现有几条、最多保管几条）。
func show_pair(code: int, args: Array, second: int, second_args: Array) -> bool:
	await ctx.ui.show_text(
		TextRef.ui(
			"harbor.message_pair",
			[
				TextRef.ui("harbor.message", [code] + args),
				TextRef.ui("harbor.message", [second] + second_args)
			]
		)
	)
	return valid()


func confirm(code: int, args: Array = [], card: ConfirmCardSpec = null) -> bool:
	var choice: Choice = await ctx.ui.confirm(TextRef.ui("harbor.confirm", [code] + args), card)
	linked = card != null and choice.value == ConfirmCardSpec.LINK
	quick_supply = card != null and card.action != null and choice.value == ConfirmCardSpec.ACTION
	return valid() and not choice.cancelled and choice.value == 1


func choose(key: StringName, options: Array[MenuOption]) -> Choice:
	var menu: MenuSpec = MenuSpec.make(key, options)
	if not _cursors.has(key):
		_cursors[key] = MenuSpec.Cursor.new()
	var choice: Choice = await _cursors[key].choose(ctx, menu)
	if not valid():
		choice.cancelled = true
	return choice
