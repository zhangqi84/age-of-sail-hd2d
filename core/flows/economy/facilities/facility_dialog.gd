# EC7共用交互边界；每个await之后验证原服务/日历/状态所有权。
class_name FacilityDialog
extends RefCounted

var ctx: FlowContext
var services: Services
var state: GameState
var calendar: CalendarService
var leave_after_fee: bool = false
## 本次教会所在港的图块组；组 4 的教会显示道观台词（FacilityText.church）。
var church_tileset: int = -1
var _cursors: Dictionary[StringName, MenuSpec.Cursor] = {}


func _init(context: FlowContext) -> void:
	ctx = context
	services = ctx.services
	state = ctx.state
	calendar = services.calendar


func valid() -> bool:
	return (
		ctx.state == state
		and ctx.services == services
		and calendar.owns(ctx)
		and calendar.can_continue()
	)


func result(cancelled: bool = false, leave: bool = false) -> FlowResult:
	var value: FlowResult = FlowResult.make(
		FlowResult.Kind.CANCELLED if cancelled else FlowResult.Kind.OK
	)
	if not valid():
		value.kind = FlowResult.Kind.LOAD_REQUESTED
	value.data["leave_facility"] = leave
	return value


func show(code: int, args: Array = []) -> bool:
	await ctx.ui.show_text(FacilityText.message(code, args))
	return valid()


func confirm(code: int, args: Array = [], card: ConfirmCardSpec = null) -> bool:
	var choice: Choice = await ctx.ui.confirm(FacilityText.message(code, args), card)
	return valid() and choice.value == 1


func choose(key: StringName, options: Array[MenuOption]) -> Choice:
	var menu: MenuSpec = MenuSpec.make(key, options)
	if not _cursors.has(key):
		_cursors[key] = MenuSpec.Cursor.new()
	var choice: Choice = await _cursors[key].choose(ctx, menu)
	if not valid():
		choice.cancelled = true
	return choice


func church(port_id: int) -> int:
	var definition: PortDef = ctx.data.port(port_id)
	if definition == null:
		return -1
	church_tileset = definition.tileset_id
	var mode: int = 1 if definition.tileset_id == 2 else 0
	if (mode == 1) != (services.economy.hero().nation_id == 2):
		await show_church(802 if mode == 1 else 90)
		return -1
	return mode


func church_text(code: int, args: Array = []) -> TextRef:
	return FacilityText.church(code, church_tileset, args)


func show_church(code: int, args: Array = []) -> bool:
	await ctx.ui.show_text(church_text(code, args))
	return valid()


func fortune_fee() -> bool:
	var fee: TextRef = TextRef.ui("facility.fortune_teller")
	if not await confirm(299, [], ConfirmCardSpec.quote(services.economy, "goods", 50, [fee])):
		return false
	if not services.economy.can_pay(50):
		leave_after_fee = true
		await show(300)
		return false
	services.economy.add_money(-50, &"fortune.fee")
	return await show(301)
