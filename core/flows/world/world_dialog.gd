# K10交互的生命周期守卫：每次await后确认原状态/服务/日历仍归本流程所有。
class_name WorldDialog
extends RefCounted

## 契约 29（portrait-callsites.md 392C1..3A28F 登陆、3327F 锁门）：这些消息由参谋（副官优先）在右下说，
## 印完即关窗。
const ADVISOR_MESSAGES: Array[int] = [
	417, 418, 419, 421, 422, 423, 424, 425, 426, 428, 431, 433, 434, 435, 436, 437, 441, 933
]

var ctx: FlowContext
var world: WorldService
var services: Services
var clock: Calendar
var calendar: CalendarService
var _cursors: Dictionary[StringName, MenuSpec.Cursor] = {}


func _init(context: FlowContext, owner: WorldService) -> void:
	ctx = context
	world = owner
	services = ctx.services
	clock = ctx.state.calendar
	calendar = ctx.services.calendar


func valid() -> bool:
	return world.owns(ctx, services, clock, calendar)


func result() -> FlowResult:
	return FlowResult.make(FlowResult.Kind.OK if valid() else FlowResult.Kind.LOAD_REQUESTED)


func show(message: int, args: Array = []) -> bool:
	var advisor: bool = _advisor(message)
	# RC-259：478、480、494 对主角称“先生”，女主角换成称“小姐”的变体。
	var addressed: TextRef = HeroAddress.world_message(ctx.state, ctx.data, message, args)
	await ctx.ui.show_text(
		addressed if addressed != null else TextRef.ui("world.message", [message] + args)
	)
	_close(advisor)
	return valid()


func confirm(message: int, args: Array = [], card: ConfirmCardSpec = null) -> bool:
	var advisor: bool = _advisor(message)
	var choice: Choice = await ctx.ui.confirm(TextRef.ui("world.confirm", [message] + args), card)
	_close(advisor)
	return valid() and choice.value == 1


## A2 海上确认卡：同 confirm，HD 皮肤画成带参谋头像的纯问句卡；risky 时默认选“否”。
## card_text：卡上改写成一句的问句（线 3 定稿）；不给就用原文。经典皮肤始终是原文。
func ask(message: int, args: Array = [], risky: bool = false, card_text: TextRef = null) -> bool:
	var question: TextRef = TextRef.ui("world.confirm", [message] + args)
	if card_text != null:
		question = card_text
	return await confirm(message, args, DialogPortrait.advisor_card(ctx.state, question, risky))


## 现代界面改写的问句（原句加一行说明）：参谋在场规则仍按原消息号 message 走。
func confirm_text(message: int, question: TextRef, card: ConfirmCardSpec = null) -> bool:
	var advisor: bool = _advisor(message)
	var choice: Choice = await ctx.ui.confirm(question, card)
	_close(advisor)
	return valid() and choice.value == 1


func choose(key: StringName, options: Array[MenuOption], cancellable: bool = true) -> Choice:
	var menu: MenuSpec = MenuSpec.make(key, options)
	menu.cancellable = cancellable
	if not _cursors.has(key):
		_cursors[key] = MenuSpec.Cursor.new()
	var choice: Choice = await _cursors[key].choose(ctx, menu)
	if not valid():
		choice.cancelled = true
	return choice


func number(message: int, maximum: int, args: Array = []) -> Choice:
	var advisor: bool = _advisor(message)
	var choice: Choice = await ctx.ui.input_number(
		TextRef.ui("world.number", [message] + args), 0, maximum
	)
	_close(advisor)
	if not valid():
		choice.cancelled = true
	return choice


func _advisor(message: int) -> bool:
	if message not in ADVISOR_MESSAGES:
		return false
	DialogPortrait.show_advisor(ctx)
	return true


func _close(advisor: bool) -> void:
	if advisor:
		DialogPortrait.close(ctx)
