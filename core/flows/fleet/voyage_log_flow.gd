# #321 中文2351E..23826：MENU26第8项航海日志窗口。每页6条，从最后一页开始；
# 有前页/后页时给选择，取消退出。只读：不抽随机、不写状态、不推进时间。
class_name VoyageLogFlow
extends RefCounted

const MESSAGES: Dictionary = {
	366: "dos-zh:MESSAGE.DAT:byte:00002B1D",
	367: "dos-zh:MESSAGE.DAT:byte:00002B3C",
	381: "dos-zh:MESSAGE.DAT:byte:00002C38",
	384: "dos-zh:MESSAGE.DAT:byte:00002C65",
	837: "dos-zh:MESSAGE.DAT:byte:00005F6E",
}
## DS:A7F6 "%4d/%2d/%2d "。
const DATE_FORMAT: StringName = &"dos-zh:MAIN.EXE:byte:00047B46"
## DS:A803/A808 前页/后页标记。
const PREVIOUS_PAGE: StringName = &"dos-zh:MAIN.EXE:byte:00047B53"
const NEXT_PAGE: StringName = &"dos-zh:MAIN.EXE:byte:00047B58"
## MENU 52 舰队类别、MENU 53 战斗结果（2367B/2368A载入）。
const FLEET_CLASSES: Array[StringName] = [
	&"dos-zh:MENU.DAT:byte:00000838",
	&"dos-zh:MENU.DAT:byte:0000083B",
	&"dos-zh:MENU.DAT:byte:00000840"
]
const BATTLE_RESULTS: Array[StringName] = [
	&"dos-zh:MENU.DAT:byte:00000847",
	&"dos-zh:MENU.DAT:byte:00000852",
	&"dos-zh:MENU.DAT:byte:00000869"
]


## 中文25E0A..25E23：首条日期为FFFF（日志为空）时第8项禁用。
static func available(state: GameState) -> bool:
	return not state.voyage_log.is_empty()


static func run(ctx: FlowContext, title: TextRef) -> FlowResult:
	var owner: GameState = ctx.state
	var services: Services = ctx.services
	var count: int = owner.voyage_log.size()
	var last: int = VoyageLogRules.last_page(count)
	var page: int = last
	while ctx.state == owner and ctx.services == services:
		var spec: VoyageLogSpec = VoyageLogSpec.new()
		spec.id = &"fleet.information.log"
		spec.title = title
		spec.page = page
		spec.pages = last + 1
		spec.fields.assign(page_fields(ctx, page))
		spec.entries.assign(all_entries(ctx))
		var options: Array[MenuOption] = []
		if page != 0:
			options.append(MenuOption.make(-1, TextRef.of(PREVIOUS_PAGE)))
		if page != last:
			options.append(MenuOption.make(1, TextRef.of(NEXT_PAGE)))
		if not options.is_empty():
			spec.options = options
		var answer: Choice = await ctx.ui.choose(spec)
		if ctx.state != owner or ctx.services != services:
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		# 237DB：FF退出；单页只等键（183F9）后退出。
		if answer.cancelled or options.is_empty():
			return FlowResult.make()
		page = clampi(page + (-1 if answer.value == -1 else 1), 0, last)
	return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)


## 全部条目的只读投影（旧在前），供 HD 日志本自己分摊；日期给年月日，写法由表现层定。
static func all_entries(ctx: FlowContext) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry: VoyageLogEntry in ctx.state.voyage_log:
		var text: TextRef = entry_text(ctx, entry)
		result.append(
			{
				"date": VoyageLogRules.date_parts(entry.date_code),
				"value": text if text != null else "",
				"kind": entry.kind
			}
		)
	return result


static func page_fields(ctx: FlowContext, page: int) -> Array[Dictionary]:
	var fields: Array[Dictionary] = []
	var start: int = page * VoyageLogRules.PAGE_SIZE
	var stop: int = mini(start + VoyageLogRules.PAGE_SIZE, ctx.state.voyage_log.size())
	for index: int in range(start, stop):
		var entry: VoyageLogEntry = ctx.state.voyage_log[index]
		var date: Vector3i = VoyageLogRules.date_parts(entry.date_code)
		var text: TextRef = entry_text(ctx, entry)
		fields.append(
			{
				"label": TextRef.of(DATE_FORMAT, [date.x, date.y, date.z]),
				"value": text if text != null else "",
				"kind": entry.kind
			}
		)
	return fields


## 中文2360D..23750：按kind分派；未列出的kind只印日期（返回null，页内显示空串）。
static func entry_text(ctx: FlowContext, entry: VoyageLogEntry) -> TextRef:
	match entry.kind:
		VoyageLogRules.KIND_ARRIVAL, VoyageLogRules.KIND_DEPARTURE:
			var code: int = 366 if entry.kind == VoyageLogRules.KIND_ARRIVAL else 367
			return _message(code, [entry.subject, _port_name(ctx, IntOps.u8(entry.detail))])
		VoyageLogRules.KIND_BATTLE:
			var nation: int = IntOps.div_trunc(entry.subject, 10)
			if nation >= CombatText.NATION_OFFSETS.size() or entry.detail >= BATTLE_RESULTS.size():
				# 原版越表读取相邻内存，结果不可定义；不猜文字。
				Diagnostics.warn(&"fleet.voyage_log_battle_out_of_table", entry.to_dict())
				return null
			return _message(
				837,
				[
					InvestigationText.nation(nation),
					TextRef.of(FLEET_CLASSES[VoyageLogRules.fleet_class(entry.subject)]),
					TextRef.of(BATTLE_RESULTS[entry.detail])
				]
			)
		VoyageLogRules.KIND_PORT_FOUND:
			return _message(381, [_port_name(ctx, IntOps.u8(entry.subject))])
		VoyageLogRules.KIND_PURCHASE:
			var goods: GoodsDef = ctx.data.goods(entry.subject)
			if goods == null:
				Diagnostics.warn(&"fleet.voyage_log_goods_missing", {"goods_id": entry.subject})
				return null
			return _message(
				384, [goods.name, entry.price_low | (entry.detail << 16), entry.quantity]
			)
	return null


static func _port_name(ctx: FlowContext, port_id: int) -> Variant:
	var port: PortLocation = NationDomain.location(ctx.state, port_id)
	if port == null:
		Diagnostics.warn(&"fleet.voyage_log_port_missing", {"port_id": port_id})
		return ""
	return CityPromptFlow.name_ref(port.custom_name, port.name_text_id)


static func _message(code: int, args: Array) -> TextRef:
	var identifier: String = MESSAGES[code]
	return TextRef.of(StringName(identifier), args)
