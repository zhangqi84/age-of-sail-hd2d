# #317 中文25787：港内MENU28第3项队形变更。依次为1..n号舰选船，取消撤销上一选；确认“否”从头重来。
# 不抽随机、不推进时间。
# RC-291（RC14 RCW-0205，主导定并入定稿帧 17）：一艘都没选就取消，直接回上一级、不问“可以吗？”
# （原版此处进入确认；现代化差异，DEC-MODERNIZE）。
# A3 ⑩ 定稿帧 17：选船题改用 FleetPanelSpec（只读展示：船图、船名、已排队形、舰位数）；面板“完成”回答 DONE，
# 剩下的船按原顺序补在后面再进确认（等同依次点完，规则不变）。
class_name FormationFlow
extends RefCounted

const MESSAGES: Dictionary = {
	217: "dos-zh:MESSAGE.DAT:byte:00001E24",
	218: "dos-zh:MESSAGE.DAT:byte:00001E31",
	219: "dos-zh:MESSAGE.DAT:byte:00001E44",
}
## 面板“完成”：剩下的船按原顺序补齐后进确认。
const DONE: int = -2


## side：指令子菜单（面板标题取“队形变更”那一项、顶栏取它的标题）；可空。
static func run(ctx: FlowContext, side: MenuSpec = null) -> FlowResult:
	var owner: GameState = ctx.state
	var fleet: FleetService = ctx.services.fleet
	while ctx.state == owner:
		var original: Array[int] = []
		for desc: FleetShip in SupplyRules.active(owner):
			original.append(desc.slot)
		if original.is_empty():
			return FlowResult.make()
		if original.size() == 1:
			await ctx.ui.show_text(message(217))
			return _finish(ctx, owner)
		var picked: Array[int] = []
		while picked.size() < original.size():
			var remaining: Array[int] = FormationRules.remaining(original, picked)
			var menu: FleetPanelSpec = panel(owner, remaining, picked, original.size(), side)
			menu.title = message(218, [picked.size() + 1])
			var answer: Choice = await ctx.ui.choose(menu)
			if ctx.state != owner:
				return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
			if answer.cancelled:
				# 2581B..25832：已有选择撤销最后一项。RC-291：尚未选择直接回上一级（原版进确认）。
				if picked.is_empty():
					return FlowResult.make()
				picked.pop_back()
				continue
			if answer.value == DONE:
				picked.append_array(remaining)
				break
			if remaining.has(answer.value):
				picked.append(answer.value)
		# 用户 11-21：HD 皮肤弹设施同款羊皮纸问句卡（原句“可以吗？”，默认焦点“是”同原版 1989C 首项）。
		var question: TextRef = message(219)
		var card: ConfirmCardSpec = ConfirmCardSpec.question(question)
		var confirmed: Choice = await ctx.ui.confirm_cancellable(question, card)
		if ctx.state != owner:
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		# 问句取消同“否”：从头重来（此时 picked 不会为空，未选就取消已在上面直接退出）。
		if confirmed.cancelled or confirmed.value != 1:
			continue
		if not picked.is_empty():
			fleet.apply_formation(picked)
		return FlowResult.make()
	return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)


## 选船题：待选的船（选项值为槽号）与已排的队形，都带船图与船名（只读展示）。
static func panel(
	state: GameState, remaining: Array[int], picked: Array[int], places: int, side: MenuSpec
) -> FleetPanelSpec:
	var options: Array[MenuOption] = []
	var rows: Array[Dictionary] = []
	for slot: int in remaining:
		var row: FleetShip = ShipSlotRules.at_slot(state, slot)
		options.append(MenuOption.make(slot, TextRef.ui("fleet.ship", [row.ship_uid])))
		rows.append(_ship_row(state, row))
	var spec: FleetPanelSpec = FleetPanelSpec.make_panel(
		&"city.sidebar.formation.ship", options, FleetPanelSpec.FORMATION, rows
	)
	for slot: int in picked:
		spec.lineup.append(_ship_row(state, ShipSlotRules.at_slot(state, slot)))
	spec.places = places
	if side != null:
		spec.section = side.title
		var label_id: StringName = InformationText.menu(0x429).id
		for option: MenuOption in side.options:
			if option.label != null and option.label.id == label_id:
				spec.heading = option.label
				break
		if spec.heading == null:
			for option: MenuOption in side.options:
				if option.value == 3:
					spec.heading = option.label
					break
	return spec


static func _ship_row(state: GameState, row: FleetShip) -> Dictionary:
	var ship: Ship = state.ship(row.ship_uid)
	return {
		"ship_type": ship.type_id if ship != null else -1,
		"name": TextRef.ui("fleet.ship", [row.ship_uid]),
	}


static func message(code: int, args: Array = []) -> TextRef:
	var identifier: String = MESSAGES[code]
	return TextRef.of(StringName(identifier), args)


static func _finish(ctx: FlowContext, owner: GameState) -> FlowResult:
	if ctx.state != owner:
		return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
	return FlowResult.make()
