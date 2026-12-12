# 中文MESSAGE目录；仅稳定ID元数据，原文不入库。
class_name TaskUi
extends RefCounted
const IDS: Dictionary[int, String] = {
	338: "dos-zh:MESSAGE.DAT:byte:0000284E",
	409: "dos-zh:MESSAGE.DAT:byte:00002DEE",
	410: "dos-zh:MESSAGE.DAT:byte:00002DF7",
	411: "dos-zh:MESSAGE.DAT:byte:00002E08",
	412: "dos-zh:MESSAGE.DAT:byte:00002E17",
	413: "dos-zh:MESSAGE.DAT:byte:00002E2C",
	414: "dos-zh:MESSAGE.DAT:byte:00002E3F",
	415: "dos-zh:MESSAGE.DAT:byte:00002E4A",
	416: "dos-zh:MESSAGE.DAT:byte:00002E53",
	417: "dos-zh:MESSAGE.DAT:byte:00002E62",
	595: "dos-zh:MESSAGE.DAT:byte:000041C7",
	596: "dos-zh:MESSAGE.DAT:byte:000041DA",
	597: "dos-zh:MESSAGE.DAT:byte:000041F3",
	598: "dos-zh:MESSAGE.DAT:byte:0000420F",
	600: "dos-zh:MESSAGE.DAT:byte:00004244",
	601: "dos-zh:MESSAGE.DAT:byte:0000424B",
	604: "dos-zh:MESSAGE.DAT:byte:000042A3",
	605: "dos-zh:MESSAGE.DAT:byte:000042DE",
	606: "dos-zh:MESSAGE.DAT:byte:00004309",
	607: "dos-zh:MESSAGE.DAT:byte:0000432B",
	608: "dos-zh:MESSAGE.DAT:byte:00004342",
	609: "dos-zh:MESSAGE.DAT:byte:0000436A",
	610: "dos-zh:MESSAGE.DAT:byte:000043A1",
	613: "dos-zh:MESSAGE.DAT:byte:00004409",
	614: "dos-zh:MESSAGE.DAT:byte:0000441B",
	879: "dos-zh:MESSAGE.DAT:byte:00006474",
	880: "dos-zh:MESSAGE.DAT:byte:0000648E",
	931: "dos-zh:MESSAGE.DAT:byte:00006869",
	932: "dos-zh:MESSAGE.DAT:byte:00006884",
}


static func text(code: int, args: Array = []) -> TextRef:
	if not IDS.has(code):
		Diagnostics.warn(&"story.task_text_missing", {"code": code})
		return TextRef.ui("story.message", [code] + args)
	return TextRef.of(StringName(IDS[code]), args)


## suffix 接在同一框里（原版 377e 追加，不另等键），如 0x258 后的港口经纬度。
static func message(
	ctx: FlowContext, code: int, args: Array = [], suffix: TextRef = null
) -> FlowResult:
	var owner: GameState = ctx.state
	var services: Services = ctx.services
	var clock: Calendar = owner.calendar
	var calendar: CalendarService = services.calendar
	var shown: TextRef = text(code, args)
	if suffix != null:
		shown = ItemUseRules.concat(shown, suffix)
	var answer: Choice = await ctx.ui.show_text(shown)
	if (
		ctx.state != owner
		or ctx.services != services
		or owner.calendar != clock
		or services.calendar != calendar
	):
		return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
	return FlowResult.make(FlowResult.Kind.CANCELLED if answer.cancelled else FlowResult.Kind.OK)


static func person(ctx: FlowContext, id: int) -> TextRef:
	var value: Person = ctx.state.person(id)
	return TextRef.ui("story.person_missing", [id]) if value == null else value.first_name


static func port(ctx: FlowContext, id: int) -> TextRef:
	var value: PortLocation = NationDomain.location(ctx.state, id)
	return (
		TextRef.ui("story.port_missing", [id])
		if value == null
		else TextRef.of(StringName(value.name_text_id))
	)


static func item(ctx: FlowContext, id: int) -> TextRef:
	var value: ItemDef = ctx.data.item(id)
	return (
		TextRef.ui("story.item_missing", [id])
		if value == null
		else TextRef.of(StringName(value.name_text_id))
	)
