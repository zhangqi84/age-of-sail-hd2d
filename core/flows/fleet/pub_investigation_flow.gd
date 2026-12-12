# #310：调查请求通过K08提交；K09只读舰队报告，不改派舰队或揭示地图。
class_name PubInvestigationFlow
extends RefCounted

const CLASS_EDGES: Array[int] = [1, 5, 7, 10]


static func run(ctx: FlowContext, npc_id: int) -> FlowResult:
	var d: FacilityDialog = FacilityDialog.new(ctx)
	var npc: PubNpc = d.services.economy.investigation_npc(npc_id)
	if npc == null:
		return d.result(true)
	if npc.investigation_target != -1:
		if npc.investigation_days != 0:
			await show(d, 537)
			return d.result()
		return await report(d, npc)
	var special: bool = d.services.economy.hero().national_command_modifier
	if not special and npc.favor < IntOps.div_trunc(80, 1 + npc.role):
		# 中文2C10D..2C125：好感不足说215h「不行呀！我正忙著呢！」。
		await show(d, 533)
		return d.result(true)
	return await request(d, npc)


## 中文2fd9:6e4c：委托调查本体（选国家、类别、写天数）。“工作的情报”mode 4/12直接调用，
## 不经好感门，也不看已有委托（STORY-27）。
static func request(d: FacilityDialog, npc: PubNpc) -> FlowResult:
	var ctx: FlowContext = d.ctx
	var npc_id: int = npc.id
	var special: bool = d.services.economy.hero().national_command_modifier
	var options: Array[MenuOption] = []
	for identifier: int in range(NationDomain.KINGDOMS + 1):
		options.append(MenuOption.make(identifier, InvestigationText.nation(identifier)))
	var nation: Choice = await choose(d, &"pub.investigation.nation", 534, options)
	if nation.cancelled:
		return d.result(true)
	if nation.value < 0 or nation.value > NationDomain.PIRATES:
		return d.result(true)
	options.clear()
	for category: int in range(3):
		options.append(
			MenuOption.make(category, InvestigationText.fleet_class(nation.value, category))
		)
	var category: Choice = await choose(d, &"pub.investigation.class", 535, options)
	if not d.valid():
		return d.result()
	if category.cancelled or category.value < 0 or category.value >= 3:
		d.services.economy.commit_pub_investigation(npc_id, -1, -1, npc.investigation_days)
		return d.result(true)
	var denominator: int = 5 * (17 if special else 1)
	var days: int = IntOps.u8(
		(
			ctx.rng.main.roll(3, &"pub.investigation.delay")
			+ IntOps.div_trunc(110 - npc.favor, denominator)
		)
	)
	d.services.economy.commit_pub_investigation(npc_id, nation.value, category.value, days)
	await show(d, 536, [days])
	return d.result()


static func choose(
	d: FacilityDialog, key: StringName, code: int, options: Array[MenuOption]
) -> Choice:
	var menu: MenuSpec = MenuSpec.make(key, options)
	menu.title = InvestigationText.message(code)
	var answer: Choice = await d.ctx.ui.choose(menu)
	if not d.valid():
		answer.cancelled = true
	return answer


static func show(d: FacilityDialog, code: int, args: Array = []) -> bool:
	await d.ctx.ui.show_text(InvestigationText.message(code, args))
	return d.valid()


## 已核DOS-EN 2CAA5..2CCD6；原十槽分组。中文消息按本版稳定目录适配。
## A3 酒-13（主导 11-19 定 A）：女侍只说开头一句 538，其余并成一张信息卡（result_card）；
## 报告内容、次序、失踪诊断与清请求的时机照原版，不取随机。
static func report(d: FacilityDialog, npc: PubNpc) -> FlowResult:
	var nation: int = npc.investigation_target
	var category: int = npc.investigation_class
	if nation < 0 or nation > NationDomain.PIRATES or category < 0 or category >= 3:
		Diagnostics.warn(&"fleet.investigation_request_invalid")
		return d.result(true)
	if not await show(d, 538):
		return d.result()
	var card: InfoCardSpec = result_card(d, nation, category)
	if card == null:
		return d.result(true)
	await d.ctx.ui.choose(card)
	if not d.valid():
		return d.result()
	d.services.economy.commit_pub_investigation(npc.id, -1, -1, 255)
	return d.result()


## 调查结果卡：标题“××××情报”（原版 539＋540 的国别与舰队类别），本国国旗；每支舰队一行正文——
## 在役的写“第N舰队　某某船长：目的。货物。在北纬×度、西经×度附近。”（目的、货物用原版 542～551、544 句），
## 全歼的写原版 556“第N舰队被全歼了。”。资料缺失照原版诊断并放弃整份报告（返回空）。
static func result_card(d: FacilityDialog, nation: int, category: int) -> InfoCardSpec:
	var pirates: bool = nation == NationDomain.PIRATES
	var title: TextRef = TextRef.ui(
		"pub.investigation.title",
		[
			"" if pirates else InvestigationText.nation(nation),
			InvestigationText.fleet_class(nation, category)
		]
	)
	var card: InfoCardSpec = InfoCardSpec.card(
		title, &"" if pirates else LodgePortInfoFlow.flag(nation)
	)
	var lines: Array[TextRef] = []
	for position: int in range(CLASS_EDGES[category], CLASS_EDGES[category + 1]):
		var fleet: Fleet = NationDomain.fleet_at(d.state, NationDomain.fleet_slot(nation, position))
		if fleet == null:
			Diagnostics.warn(
				&"fleet.investigation_fleet_missing", {"nation": nation, "slot": position}
			)
			return null
		var index: int = position - CLASS_EDGES[category] + 1
		if not fleet.status_condition_0:
			lines.append(InvestigationText.message(556, [index]))
			continue
		var line: TextRef = fleet_line(d, fleet, index)
		if line == null:
			return null
		lines.append(line)
	card.lines(lines)
	return card


## 在役舰队一行；提督、目标港或目标人物、货物缺资料时诊断并返回空。
static func fleet_line(d: FacilityDialog, fleet: Fleet, index: int) -> TextRef:
	var admiral: Person = d.state.person(fleet.admiral_id)
	if admiral == null:
		Diagnostics.warn(&"fleet.investigation_person_missing", {"id": fleet.admiral_id})
		return null
	var objective: Variant = objective_ref(d, fleet)
	if objective == null:
		return null
	var goods: Variant = ""
	if fleet.goods_id != -1:
		var definition: GoodsDef = d.ctx.data.goods(fleet.goods_id)
		if definition == null:
			Diagnostics.warn(&"fleet.investigation_goods_missing", {"id": fleet.goods_id})
			return null
		goods = InvestigationText.message(544, [definition.name])
	var at: Dictionary = coordinates(fleet)
	var north: bool = at["north"]
	var west: bool = at["west"]
	return TextRef.ui(
		"pub.investigation.fleet",
		[
			index,
			last_name(admiral),
			objective,
			goods,
			InvestigationText.message(126 if north else 127, [at["latitude"]]),
			InvestigationText.message(129 if west else 128, [at["longitude"]])
		]
	)


## 报告里的经纬度（度）：纬度 126 北 / 127 南，经度 128 东 / 129 西。
static func coordinates(fleet: Fleet) -> Dictionary:
	var longitude: int = posmod(fleet.world_x + 1981, 2160)
	var west: bool = longitude > 1080
	if west:
		longitude = 2160 - longitude
	return {
		"latitude": IntOps.div_trunc(absi(640 - fleet.world_y) * 8, 57),
		"north": fleet.world_y <= 640,
		"longitude": IntOps.div_trunc(longitude, 6),
		"west": west
	}


## A3 调查结果卡（只读，不清请求）：state 为 &"none" 没有委托、&"pending" 还没到期（days 天）、
## &"ready" 可报告。ready 时按报告的同一分组列出各支舰队：index 为该类内序号（从 1 起），destroyed
## 为已全歼（556 句）；其余给提督、目的（objective 与 objective_message：542/543/548/549/550/551，
## 目标港 target_port_id 或目标人物 target_person_id）、货物 goods_id（-1 无）与 coordinates。
static func snapshot(state: GameState, npc: PubNpc) -> Dictionary:
	if npc == null or npc.investigation_target == -1:
		return {"state": &"none"}
	var nation: int = npc.investigation_target
	var category: int = npc.investigation_class
	var result: Dictionary = {"nation": nation, "class": category, "days": npc.investigation_days}
	if npc.investigation_days != 0:
		result["state"] = &"pending"
		return result
	result["state"] = &"ready"
	var fleets: Array[Dictionary] = []
	if nation >= 0 and nation <= NationDomain.PIRATES and category >= 0 and category < 3:
		for position: int in range(CLASS_EDGES[category], CLASS_EDGES[category + 1]):
			var fleet: Fleet = NationDomain.fleet_at(
				state, NationDomain.fleet_slot(nation, position)
			)
			if fleet == null:
				continue
			var row: Dictionary = {
				"index": position - CLASS_EDGES[category] + 1,
				"destroyed": not fleet.status_condition_0
			}
			if fleet.status_condition_0:
				row["admiral_id"] = fleet.admiral_id
				row["objective"] = fleet.objective
				row["objective_message"] = objective_message(fleet.objective)
				row["target_port_id"] = (
					fleet.objective_argument if fleet.objective in [0, 1, 2, 3, 9] else -1
				)
				row["target_person_id"] = (
					fleet.objective_argument if fleet.objective in [5, 6, 7, 8] else -1
				)
				row["goods_id"] = fleet.goods_id
				row.merge(coordinates(fleet))
			fleets.append(row)
	result["fleets"] = fleets
	return result


## 目的对应的原版句：0..3、9 驶往港口（542；3 为 550、9 为 548），4 为 551，5..8 追人物（543；8 为 549）；
## 其他值为 0（不报目的）。
static func objective_message(objective: int) -> int:
	match objective:
		0, 1, 2, 3, 9:
			return 550 if objective == 3 else (548 if objective == 9 else 542)
		4:
			return 551
		5, 6, 7, 8:
			return 549 if objective == 8 else 543
	return 0


static func last_name(person: Person) -> Variant:
	return (
		person.custom_last_name
		if not person.custom_last_name.is_empty()
		else TextRef.of(StringName(person.last_name_text_id))
	)


## 目的句（原版 542～551）；不报目的时为空串，目标港或人物缺资料时诊断并返回空。
static func objective_ref(d: FacilityDialog, fleet: Fleet) -> Variant:
	var code: int = 0
	var args: Array = []
	match fleet.objective:
		0, 1, 2, 3, 9:
			code = objective_message(fleet.objective)
			var port: PortDef = d.ctx.data.port(fleet.objective_argument)
			if port == null:
				Diagnostics.warn(
					&"fleet.investigation_port_missing", {"id": fleet.objective_argument}
				)
				return null
			args.append(TaskUi.port(d.ctx, port.id))
		4:
			code = objective_message(fleet.objective)
		5, 6, 7, 8:
			code = objective_message(fleet.objective)
			var person: Person = d.state.person(fleet.objective_argument)
			if person == null:
				Diagnostics.warn(
					&"fleet.investigation_person_missing", {"id": fleet.objective_argument}
				)
				return null
			args.append(last_name(person))
		_:
			Diagnostics.warn(
				&"fleet.investigation_objective_invalid",
				{
					"fleet": fleet.uid,
					"objective": fleet.objective,
					"argument": fleet.objective_argument
				}
			)
			# 目的正文与货物/坐标独立；未知值只诊断，继续后续报告并正常清请求。
	return "" if code == 0 else InvestigationText.message(code, args)
