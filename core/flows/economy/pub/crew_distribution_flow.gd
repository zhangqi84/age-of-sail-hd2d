# MOD07 C recruit-refund/reassign-health：新总数确认即时写；数字取消保留局部池。
# 返回未分配人数供招募退款；退出确认不撤回先前船。中文 2A9D6：招募（AX=人数，2AB43）
# 与解雇（AX=0，2ABD9）共用；解雇模式不允许增加，每船减员先确认，列表退出直接返回。
class_name PubCrewDistributionFlow
extends RefCounted

## 剖面图最后的回退船型：西班牙大帆船（ui-hd2d.md §6.5.1）。
const GALLEON: int = 10


## price：招募每人单价（解雇传 0），剩人确认卡上算退款用。
static func run(ctx: FlowContext, count: int, dismiss: bool, price: int = 0) -> int:
	var pool: CrewRules = CrewRules.new(count, 60)
	var focus_uid: int = -1
	while true:
		var choice: Choice = await ShipyardUi.pick_ship(ctx, &"pub.crew.ship", -1, {}, focus_uid)
		if choice.cancelled:
			# 中文2AA02..2AA0E：解雇模式（人数 0）或余池为 0 直接返回。
			if not dismiss and pool.people > 0:
				# 契约 29（portrait-callsites.md 2AA11）：参谋问 23h“还剩下一些水手，不用了吗？”。
				# A3 酒-05（分镜 4.7）：问句卡左放参谋头像，附注写明未分配人数与退款额，默认焦点“否”。
				var question: TextRef = TextRef.ui("pub.confirm", [35])
				var card: ConfirmCardSpec = DialogPortrait.advisor_card(ctx.state, question, true)
				if price > 0:
					var refund: int = PubRules.recruit_refund(count, pool.people, price)
					card.caption = TextRef.ui(
						"pub.crew.refund_note", [pool.people, DisplayFormat.purse(refund)]
					)
				var leave: bool = await PubUi.confirm(ctx, 35, [], card)
				if not leave:
					continue
			return pool.people
		focus_uid = choice.value
		var desc: FleetShip = ctx.services.fleet.descriptor(choice.value)
		var ship: Ship = ctx.state.ship(choice.value)
		if desc == null or ship == null or desc.activity != 1:
			continue
		var maximum: int = (
			desc.crew if dismiss else mini(ship.crew_capacity, desc.crew + pool.people)
		)
		# 中文MSG857=61C4：船名在前，人数上限在后。prompt 两种模式都传，作流程与测试标识。
		var name: Variant = InformationText.listed_ship_name(ctx.state, ship)
		if not dismiss:
			await _assign(ctx, desc, ship, name, maximum, pool)
			continue
		# 契约 29（2AA76）：解雇模式参谋问 359h 改为几人，2AAD7 关窗。
		# A3 酒-06（主导 11-19）：同酒-04 的紧凑卡——问句由参谋在对白框说（去掉“(0-N)”范围，滑条给），
		# 卡上同时显示留船数与解雇数，避免把输入误解为解雇人数。
		DialogPortrait.show_advisor(ctx)
		var ask: TextRef = TextRef.ui("facility.say.pub.dismiss_ask", [name])
		await ctx.ui.append_text(ask)
		var number: Choice = await ctx.ui.input_number(
			ask,
			0,
			maximum,
			0,
			desc.crew,
			null,
			TextRef.ui("pub.dismiss_keep"),
			TextRef.ui("pub.dismiss_now", [desc.crew]),
			func(kept: int) -> TextRef:
				return TextRef.ui("pub.dismiss_result", [kept, desc.crew - kept])
		)
		var commit: bool = not number.cancelled
		if commit and number.value != desc.crew:
			# 中文2AAA8..2AAD2：解雇模式人数有变先问 35Ah“准备解雇 N 个水手”，否则不提交回选船。
			commit = await PubUi.confirm(ctx, 858, [desc.crew - number.value])
		DialogPortrait.close(ctx)
		if commit:
			ctx.services.fleet.reassign_crew(choice.value, number.value, pool)
	return pool.people


## RC-155 C 打磨 V2（DEC-CREW-ASSIGN-SCREEN）：招募模式一屏定总人数与岗位比例。原版 2AA6C 先画
## 2A8EB 面板、不问 857、无参谋，直接输数；比例原本在舰队“水手比例”1fea:F49D 里调，每按一次即时写回。
## 比例箭头作答后在这里写回并重画；确定总人数照原版提交；取消回选船，已改的比例保留。
static func _assign(
	ctx: FlowContext, desc: FleetShip, ship: Ship, name: Variant, maximum: int, pool: CrewRules
) -> void:
	while true:
		var answer: Choice = await ctx.ui.choose(assign_spec(ctx, desc, ship, name, maximum, pool))
		if answer.cancelled:
			return
		var ratio: Array[int] = CrewAssignSpec.ratio_of(answer.value)
		if not ratio.is_empty():
			ctx.services.fleet.adjust_crew_ratio(ship.uid, ratio[0], ratio[1])
			continue
		var direct: Array[int] = CrewAssignSpec.ratio_set_of(answer.value)
		if not direct.is_empty():
			ctx.services.fleet.set_crew_ratio(ship.uid, direct[0], direct[1])
			continue
		if answer.value >= 0 and answer.value <= maximum:
			ctx.services.fleet.reassign_crew(ship.uid, answer.value, pool)
		return


static func assign_spec(
	ctx: FlowContext, desc: FleetShip, ship: Ship, name: Variant, maximum: int, pool: CrewRules
) -> CrewAssignSpec:
	var spec: CrewAssignSpec = CrewAssignSpec.make_assign(
		TextRef.of(&"dos-zh:MAIN.EXE:byte:00048242", [name])
	)
	spec.ship_uid = ship.uid
	spec.ship_type = ship.type_id
	var inventory: ShipInventory = ShipRules.inventory(ctx.state, ship.uid)
	var captain: Person = ctx.state.person(inventory.captain_id) if inventory != null else null
	if captain != null:
		spec.captain = TextRef.of(
			&"dos-zh:MAIN.EXE:byte:00048248", [InformationText.person_name(captain)]
		)
	if inventory != null:
		spec.ratios.assign(CrewRules.ratios(inventory))
	spec.current = desc.crew
	spec.maximum = maximum
	spec.capacity = ship.crew_capacity
	var definition: ShipTypeDef = ctx.data.ship_type(ship.type_id)
	spec.required = definition.min_crew if definition != null else 0
	spec.ship_type_name = definition.name if definition != null else null
	spec.profile_candidates = profile_candidates(ctx.data, definition)
	spec.pool = pool.people
	spec.prompt = TextRef.ui("pub.crew.total", [name, maximum])
	spec.panel = crew_panel(ctx, desc, ship, name)
	return spec


## 剖面图回退：本船型、同帆型（wind_matrix_column）里最多船员（max_crew_tens）最接近的、最后大帆船 10。
## 船型数据的 profile_fallback 字段待内容规格加入后排在本船型之后。
static func profile_candidates(data: GameData, definition: ShipTypeDef) -> Array[int]:
	var result: Array[int] = []
	if definition == null:
		result.append(GALLEON)
		return result
	result.append(definition.id)
	var peers: Array[ShipTypeDef] = []
	for row: Dictionary in data.table(&"ship_types"):
		var other: ShipTypeDef = ShipTypeDef.new(row)
		if other.id != definition.id and other.wind_matrix_column == definition.wind_matrix_column:
			peers.append(other)
	var crew: int = definition.max_crew_tens
	peers.sort_custom(
		func(a: ShipTypeDef, b: ShipTypeDef) -> bool:
			var gap_a: int = absi(a.max_crew_tens - crew)
			var gap_b: int = absi(b.max_crew_tens - crew)
			return gap_a < gap_b or (gap_a == gap_b and a.id < b.id)
	)
	for other: ShipTypeDef in peers:
		result.append(other.id)
	if GALLEON not in result:
		result.append(GALLEON)
	return result


## 中文 2A8EB 船只水手面板：船名“{0:s}号”（MAIN 48242，作标题）、“船长:{0:s}”（48248）、
## 表头“驾驶/瞭望/甲板”（48257，拆成三栏对齐）与人数：驾驶 = 水手×[+9]÷100、瞭望 = 水手×[+8]÷100
## （无符号整除），甲板为余数（4826D）；“需要水手数:{0:3d}名”取船型最少水手（4827F）。
static func crew_panel(
	ctx: FlowContext, desc: FleetShip, ship: Ship, name: Variant
) -> InfoPanelSpec:
	var panel: InfoPanelSpec = InfoPanelSpec.new()
	panel.title = TextRef.of(&"dos-zh:MAIN.EXE:byte:00048242", [name])
	# 原版 2A91F..2A957 先在面板顶部画该船型的船图（8050，船型 +0Fh 取图）；现代图键按船型，未交图画空卡。
	panel.picture = StringName("original:ship_type:%d:card" % ship.type_id)
	var inventory: ShipInventory = ShipRules.inventory(ctx.state, ship.uid)
	var captain: Person = ctx.state.person(inventory.captain_id) if inventory != null else null
	# 原版 2A96A 无条件画“船长:%s”（48248）；没有船长时名字留空，行照画（用户 10-31 要求补上）。
	var captain_name: Variant = InformationText.person_name(captain) if captain != null else ""
	panel.fields.append({"value": TextRef.of(&"dos-zh:MAIN.EXE:byte:00048248", [captain_name])})
	var sailing: int = inventory.sailing_crew_percent if inventory != null else 0
	var secondary: int = inventory.secondary_crew_percent if inventory != null else 0
	var drive: int = IntOps.div_trunc(desc.crew * sailing, 100)
	var lookout: int = IntOps.div_trunc(desc.crew * secondary, 100)
	panel.fields.append(
		{
			"columns":
			[
				TextRef.ui("pub.crew.panel.drive"),
				TextRef.ui("pub.crew.panel.lookout"),
				TextRef.ui("pub.crew.panel.deck")
			]
		}
	)
	panel.fields.append(
		{
			"columns":
			[
				TextRef.ui("pub.crew.panel.count", [drive]),
				TextRef.ui("pub.crew.panel.count", [lookout]),
				TextRef.ui("pub.crew.panel.count", [desc.crew - drive - lookout])
			]
		}
	)
	var definition: ShipTypeDef = ctx.data.ship_type(ship.type_id)
	if definition != null:
		panel.fields.append(
			{"value": TextRef.of(&"dos-zh:MAIN.EXE:byte:0004827F", [definition.min_crew])}
		)
	return panel
