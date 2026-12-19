# 中文MAIN.EXE 2F40C/2F47E/2F58A/2F723；SHA5854c3fc…；MENU55完成回环2F7F0。
class_name PalaceGrantFlow
extends RefCounted

const MESSAGE_OFFSETS: Dictionary[int, String] = {
	453: "0000315B",
	454: "00003183",
	883: "000064D4",
	864: "00006273",
	865: "00006292",
	866: "000062BE",
	867: "000062D5",
	868: "00006302",
	869: "0000633B",
	870: "0000634C",
	871: "0000637C",
	872: "0000638D",
	873: "000063AE",
	874: "000063E5",
	875: "00006406",
	876: "0000641D",
	877: "00006447",
	878: "00006463",
}
const REGION_OFFSETS: Array[String] = [
	"000032CE",
	"000032D3",
	"000032DA",
	"000032DF",
	"000032E4",
	"000032E9",
	"000032EE",
	"000032F5",
]
const MENU_OFFSETS: Array[String] = ["0000089B", "000008A4", "000008AF"]
const POWER_HEADER: StringName = &"dos-zh:MESSAGE.DAT:byte:00003343"
const POWER_ROW: StringName = &"dos-zh:MAIN.EXE:byte:00048576"
const POWER_NONE: StringName = &"dos-zh:MESSAGE.DAT:byte:00003192"
const POWER_BROKEN: StringName = &"dos-zh:MESSAGE.DAT:byte:000031A3"
const POWER_INCOME: StringName = &"dos-zh:MESSAGE.DAT:byte:000031B2"


static func run(ctx: FlowContext, port_id: int) -> FlowResult:
	var d: FacilityDialog = FacilityDialog.new(ctx)
	var location: PortLocation = NationDomain.location(ctx.state, port_id)
	var hero: Person = ctx.state.person(ctx.state.player.hero_id)
	if location == null or hero == null:
		return d.result(true)
	# A3 ⑥ 王-03（定稿帧 02，主导 11-16）：国王在晋见层先开口说 453，这句留在菜单下方；
	# 原版在选“势力状况”后才说，选势力状况时不再重复（DEC-MODERNIZE，只挪台词时机，规则不变）。
	ctx.ui.show_portrait(DialogPortrait.Kind.KING, location.nation_id & 7)
	var greeted: bool = await _show(d, 453, [_hero_first(d)])
	if not greeted:
		DialogPortrait.close(ctx)
		return d.result()
	var cursor: MenuSpec.Cursor = MenuSpec.Cursor.new()
	while d.valid():
		var options: Array[MenuOption] = []
		for index: int in 3:
			options.append(MenuOption.make(index, _menu(index), index != 1 or _same(ctx, location)))
		var menu: MenuSpec = MenuSpec.make(&"palace.grant", options)
		var answer: Choice = await cursor.choose(ctx, menu)
		if greeted:
			# 开场白只陪第一次出的晋见菜单；之后各项由各自说话人开口。
			greeted = false
			DialogPortrait.close(ctx)
		if not d.valid():
			return d.result()
		if answer.cancelled or answer.value == 255:
			return d.result(true)
		match answer.value:
			0:
				await _power(d, location)
			1:
				if options[1].enabled:
					await _privateer(d, location)
			2:
				await _tax(d, location)
	return d.result()


static func _same(ctx: FlowContext, location: PortLocation) -> bool:
	return (
		(((location.nation_id & 7) ^ ctx.state.person(ctx.state.player.hero_id).nation_id) & 15)
		== 0
	)


static func _menu(index: int) -> TextRef:
	return TextRef.of(StringName("dos-zh:MENU.DAT:byte:" + MENU_OFFSETS[index]))


static func _text(code: int, args: Array = []) -> TextRef:
	return TextRef.of(StringName("dos-zh:MESSAGE.DAT:byte:" + MESSAGE_OFFSETS[code]), args)


static func _show(d: FacilityDialog, code: int, args: Array = []) -> bool:
	var text: TextRef = _text(code, args)
	# RC-259：870 对主角称“先生”，女主角换成称“小姐”的变体。
	text = TextRef.of(HeroAddress.text_id(d.ctx.state, d.ctx.data, text.id), text.args)
	await d.ctx.ui.show_text(text)
	return d.valid()


static func _identifier(d: FacilityDialog, location: PortLocation, tax: bool) -> int:
	var ordinal: int = PermitRules.permit_id(location, tax)
	var identifier: int = d.ctx.data.id_of(StringName("original:item:%d" % ordinal))
	if identifier < 0 or d.ctx.data.item(identifier) == null:
		d.services.economy.warn_unwired(&"palace.permit_item_missing")
		return -1
	return identifier


static func _privateer(d: FacilityDialog, location: PortLocation) -> void:
	var identifier: int = _identifier(d, location, false)
	if identifier < 0:
		return
	var reason: StringName = PermitRules.can_grant(d.state, identifier)
	if reason in [&"already_held", &"bag_full"]:
		# 契约 29（portrait-callsites.md 2F4D9）：已有许可证由参谋（会计优先）说，2F4ED 关窗。
		# 2F4F9：袋子满了（361h）同样由参谋（会计优先）说，跳回 2F4E1 印出、2F4ED 关窗。
		# （总表把这处的“之后第一句”记成了 362h；反汇编核对，362h 是大臣经 8F03 说的，没有头像。）
		await _advisor_says(d, 864 if reason == &"already_held" else 865)
		return
	if not await _show(d, 866):
		return
	var failure: int = PermitRules.fame_message(d.state)
	if failure != 0:
		await _show(d, failure)
		return
	if not await _show(d, 869):
		return
	# 契约 29（2F543）：7E60 国王窗说 870/871，函数返回时（RET@2F589）关窗。
	d.ctx.ui.show_portrait(DialogPortrait.Kind.KING, location.nation_id & 7)
	var granted: bool = await _show(d, 870, [_hero_first(d)]) and await _show(d, 871)
	DialogPortrait.close(d.ctx)
	if granted and d.services.economy.grant_carried_item_last_empty(identifier):
		# A3 ⑥ 王-08：发证后居中出证书卡（现代化展示，规则不变）。
		await PermitCertificate.present(d, identifier, location.nation_id & 7)


static func _tax(d: FacilityDialog, location: PortLocation) -> void:
	var identifier: int = _identifier(d, location, true)
	if identifier < 0:
		return
	var bag: Array[int] = d.state.party.item_ids.slice(0, 20)
	if bag.has(identifier) or not bag.has(-1):
		# 契约 29（2F5E5）：已有免税证由参谋（会计优先）说，2F5F9 关窗。
		# 2F608：袋子满了（361h）由参谋（会计优先）说，同 2F5E5 关窗；369h 是大臣，无头像。
		await _advisor_says(d, 872 if bag.has(identifier) else 865)
		return
	if not await _show(d, 873):
		return
	if d.state.calendar.month % 6 < 3 and not await _show(d, 874):
		return
	var answer: Choice = await d.ctx.ui.confirm(_text(875))
	if not d.valid() or answer.value == 0:
		return
	if not await _show(d, 869):
		return
	# 契约 29（2F66A/2F6EC）：7E60 国王窗说 876 起；交付时参谋（会计优先）说 871，RET@2F722 关窗。
	d.ctx.ui.show_portrait(DialogPortrait.Kind.KING, location.nation_id & 7)
	await _tax_with_king(d, location, identifier)
	DialogPortrait.close(d.ctx)


static func _tax_with_king(d: FacilityDialog, location: PortLocation, identifier: int) -> void:
	var answer: Choice
	if not await _show(d, 876, [_hero_first(d)]):
		return
	var units: int = PermitRules.tax_units(d.services.economy.hero_rank(), _same(d.ctx, location))
	if units != 0:
		answer = await d.ctx.ui.confirm(
			_text(877, [units]), ConfirmCardSpec.quote(d.services.economy, "tax", units * 10000)
		)
		if not d.valid() or answer.value == 0:
			return
		if not PermitRules.can_pay_tax(d.services.economy.get_money(), units):
			# A3 ⑥（主导 11-17）：878“船长，钱不够了。”是伙伴口吻，原版在国王窗开着时印出；
			# 现代化改为先收起国王窗、由参谋（会计优先，9076 选人：名册里没有该岗位时取最后一个在册者）说。
			DialogPortrait.close(d.ctx)
			await _advisor_says(d, 878)
			return
		d.services.economy.add_money(-10000 * units, &"palace.tax_permit")
	DialogPortrait.show_advisor(d.ctx, DialogPortrait.Kind.ADVISOR_ACCOUNTANT_FIRST)
	if await _show(d, 871) and d.services.economy.grant_carried_item_last_empty(identifier):
		# A3 ⑥ 王-10：发证后居中出证书卡（免税证带原版已告知的两行）。
		await PermitCertificate.present(d, identifier, location.nation_id & 7, true)


## 契约 29（portrait-callsites.md 2F419）：7E60 国王窗讲形势，函数内不关窗，由王宫父流程关。
static func _power(d: FacilityDialog, location: PortLocation) -> void:
	d.ctx.ui.show_portrait(DialogPortrait.Kind.KING, location.nation_id & 7)
	await _power_with_king(d, location)
	DialogPortrait.close(d.ctx)


static func _power_with_king(d: FacilityDialog, location: PortLocation) -> void:
	# 453 已在晋见层说过（见 run）。
	var count: int = 0
	for port: PortLocation in d.state.port_locations:
		# 原2F3BF只扫描原版100个普通港；补给港与扩展内容不计入原版统计。
		var ordinal: int = NationDomain.ordinal(d.ctx.data, port.id)
		if (
			ordinal >= 0
			and ordinal < NationDomain.REGULAR_PORTS
			and (port.nation_id & 7) == (location.nation_id & 7)
		):
			count += 1
	# 原版在这里由国王念 883；总数已写在势力窗（DEC-POWER-COUNT-ONCE），对白不再重复。
	var total: TextRef = _text(883, [count])
	var cursor: MenuSpec.Cursor = MenuSpec.Cursor.new()
	while d.valid():
		var menu: PowerBoardSpec = PowerBoardSpec.new()
		menu.id = &"palace.power"
		menu.title = _menu(0)
		menu.summary = total
		# 没有界面切图、回落到通用列表时，总数写在地域列表的表头。
		menu.columns.append(total)
		menu.header = TextRef.of(POWER_HEADER)
		for row: int in 8:
			var label: TextRef = TextRef.of(
				StringName("dos-zh:MESSAGE.DAT:byte:" + REGION_OFFSETS[row])
			)
			menu.options.append(MenuOption.make(row, label))
			menu.cells.append([label])
			menu.regions.append(_region_rows(d, location.nation_id & 7, row))
			menu.incomes.append(_region_income(d, location.nation_id & 7, row))
		var answer: Choice = await cursor.choose(d.ctx, menu)
		if not d.valid():
			return
		if answer.cancelled or answer.value == 255:
			await _show(d, 454)
			return
		if answer.value >= 0 and answer.value < 8:
			if not await _region_status(d, location.nation_id & 7, answer.value):
				return


## 势力板上该地域的收益：没有本国港为 NO_PORTS，否则同 _region_status 念的收益（航路中断为 BROKEN）。
static func _region_income(d: FacilityDialog, nation: int, region: int) -> int:
	if PalacePowerRules.ports(d.state, d.ctx.data, nation, region).is_empty():
		return PowerBoardSpec.NO_PORTS
	return PalacePowerRules.income(d.state, d.ctx.data, nation, region)


static func _region_rows(d: FacilityDialog, nation: int, region: int) -> Array:
	var rows: Array = []
	for id: int in PalacePowerRules.ports(d.state, d.ctx.data, nation, region):
		rows.append(_port_cells(d, nation, id))
	return rows


## 一个港的 [港名, 支持度, 工业, 商业]。
static func _port_cells(d: FacilityDialog, nation: int, id: int) -> Array:
	var location: PortLocation = NationDomain.location(d.state, id)
	var port: PortState = d.state.port(id)
	var name: Variant = (
		location.custom_name
		if not location.custom_name.is_empty()
		else TextRef.of(StringName(location.name_text_id))
	)
	return [name, port.support[nation] if nation < 6 else 0, port.industry, port.commerce]


## 中文2F0B1：本国在该地域的普通港每页7行（MESSAGE475表头、MAIN 48576格式）；
## 没有则“地域+MESSAGE455”。有港才进2F1E7：收益“地域+457”或“地域+456”航路中断。
## 原版末页表格与汇总同屏；这里末页也等一次键再出汇总。
static func _region_status(d: FacilityDialog, nation: int, region: int) -> bool:
	var area: TextRef = TextRef.of(StringName("dos-zh:MESSAGE.DAT:byte:" + REGION_OFFSETS[region]))
	var ids: Array[int] = PalacePowerRules.ports(d.state, d.ctx.data, nation, region)
	if ids.is_empty():
		return await _region_line(d, area, POWER_NONE)
	for start: int in range(0, ids.size(), PalacePowerRules.PAGE_ROWS):
		var page: TableMenuSpec = TableMenuSpec.new()
		page.id = &"palace.power.ports"
		page.title = TextRef.of(POWER_HEADER)
		page.selectable = false
		for id: int in ids.slice(start, start + PalacePowerRules.PAGE_ROWS):
			var row: TextRef = TextRef.of(POWER_ROW, _port_cells(d, nation, id))
			page.options.append(MenuOption.make(id, row, false))
			page.cells.append([row])
		await d.ctx.ui.choose(page)
		if not d.valid():
			return false
	var income: int = PalacePowerRules.income(d.state, d.ctx.data, nation, region)
	if income == PalacePowerRules.BROKEN:
		return await _region_line(d, area, POWER_BROKEN)
	return await _region_line(d, area, POWER_INCOME, [income])


static func _region_line(
	d: FacilityDialog, area: TextRef, text: StringName, args: Array = []
) -> bool:
	await d.ctx.ui.show_text(TextRef.ui("world.join2", [area, TextRef.of(text, args)]))
	return d.valid()


static func _advisor_says(d: FacilityDialog, code: int) -> void:
	DialogPortrait.show_advisor(d.ctx, DialogPortrait.Kind.ADVISOR_ACCOUNTANT_FIRST)
	await _show(d, code)
	DialogPortrait.close(d.ctx)


## 主角首名：自定义名优先，与EndingFlow._names一致。
static func _hero_first(d: FacilityDialog) -> Variant:
	return InformationText.person_first(d.services.economy.hero())
