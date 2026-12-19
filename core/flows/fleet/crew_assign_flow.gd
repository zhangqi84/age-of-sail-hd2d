# MOD07:C:DOS-EN:RULE:duty-percent/reassign-health。
# 比例每箭头即提交，取消退出保留；人数每确认提交，取消数字仅返回选船。
# 剩余池退出需确认解散，拒绝继续分配；不回滚先前的健康加权和人数。
# FLEET-8：比例面板显示三组比例与 floor 后人数（余数归第三组）；选船列表显示各船人数与待分配池。
class_name CrewAssignFlow
extends RefCounted

## 三岗位文案统一沿用原版表头（MAIN 48257：“驾驶/瞭望/甲板”），与酒馆招募右卡及船只情报一致（RCW-0269）。
const GROUP_LABELS: Array[String] = [
	"pub.crew.panel.drive", "pub.crew.panel.lookout", "pub.crew.panel.deck"
]
## 直接设比例的回答基数（滑条拖动用）：基数 + 0..100，与原 0..5 单步箭头互不冲突。
const RATIO_SET_BASE: Array[int] = [1000, 2000, 3000]


static func decode_ratio_set(value: int) -> Array[int]:
	for group: int in RATIO_SET_BASE.size():
		var base: int = RATIO_SET_BASE[group]
		if value >= base and value <= base + 100:
			return [group, value - base]
	return []


static func run(ctx: FlowContext, fleet: FleetService, ship_uid: int) -> FlowResult:
	var desc: FleetShip = fleet.descriptor(ship_uid)
	if desc == null or desc.activity != 1 or ShipRules.inventory(ctx.state, desc.ship_uid) == null:
		return FlowResult.make(FlowResult.Kind.CANCELLED)
	var options: Array[MenuOption] = []
	for selected: int in 3:
		for direction: int in 2:
			options.append(
				MenuOption.make(
					2 * selected + direction,
					TextRef.ui("fleet.ratio_arrow", [selected, 1 if direction == 0 else -1])
				)
			)
	while true:
		var choice: Choice = await ctx.ui.choose(ratio_panel(ctx.state, desc, options))
		if choice.cancelled:
			return FlowResult.make(FlowResult.Kind.CANCELLED)
		var direct: Array[int] = decode_ratio_set(choice.value)
		if not direct.is_empty():
			fleet.set_crew_ratio(ship_uid, direct[0], direct[1])
			continue
		if choice.value < 0 or choice.value > 5:
			continue
		fleet.adjust_crew_ratio(
			ship_uid, IntOps.div_trunc(choice.value, 2), 1 if choice.value % 2 == 0 else -1
		)
	return FlowResult.make()


## side：人事子菜单（A3 ⑩ 定稿帧 18 的面板标题取它第 2 项、顶栏取它的标题）；可空。
static func run_reassign(
	ctx: FlowContext, fleet: FleetService, pool: CrewRules, side: MenuSpec = null
) -> FlowResult:
	while true:
		var options: Array[MenuOption] = []
		var rows: Array[Dictionary] = []
		for desc: FleetShip in SupplyRules.active(ctx.state):
			var ship: Ship = ctx.state.ship(desc.ship_uid)
			var capacity: int = ship.crew_capacity if ship != null else 0
			# A3 ⑩ 定稿帧 18：船图、现有与定员只作展示（只读）。
			rows.append(
				{
					"ship_type": ship.type_id if ship != null else -1,
					"crew": desc.crew,
					"capacity": capacity
				}
			)
			options.append(
				MenuOption.make(
					desc.ship_uid,
					TextRef.ui(
						"fleet.crew.ship_count",
						[TextRef.ui("fleet.ship", [desc.ship_uid]), desc.crew, capacity]
					)
				)
			)
		var menu: FleetPanelSpec = FleetPanelSpec.make_panel(
			&"fleet.crew.ship", options, FleetPanelSpec.CREW, rows
		)
		menu.title = TextRef.ui("fleet.crew.pool", [pool.people])
		menu.pool = pool.people
		if side != null:
			menu.section = side.title
			var crew_id: StringName = InformationText.menu(0x3ee).id
			for option: MenuOption in side.options:
				if option.label != null and option.label.id == crew_id:
					menu.heading = option.label
					break
			if menu.heading == null and side.options.size() > 2:
				menu.heading = side.options[2].label
		var choice: Choice = await ctx.ui.choose(menu)
		if choice.cancelled:
			if pool.people > 0:
				var discard: Choice = await ctx.ui.confirm(
					TextRef.ui("fleet.dismiss_pool", [pool.people])
				)
				if discard.cancelled or discard.value != 1:
					continue
				pool.people = 0
				pool.health = 0
			return FlowResult.make()
		var desc: FleetShip = fleet.descriptor(choice.value)
		var ship: Ship = ctx.state.ship(choice.value)
		if desc == null or desc.activity != 1 or ship == null:
			continue
		var count: Choice = await ctx.ui.input_number(
			TextRef.ui("fleet.crew.count"), 0, mini(ship.crew_capacity, desc.crew + pool.people)
		)
		if not count.cancelled:
			fleet.reassign_crew(choice.value, count.value, pool)
	return FlowResult.make()


static func ratio_panel(
	state: GameState, desc: FleetShip, options: Array[MenuOption]
) -> InfoPanelSpec:
	var inventory: ShipInventory = ShipRules.inventory(state, desc.ship_uid)
	var counts: Array[int] = CrewRules.distribution(desc.crew, inventory)
	var percents: Array[int] = [
		inventory.sailing_crew_percent,
		inventory.secondary_crew_percent,
		100 - inventory.sailing_crew_percent - inventory.secondary_crew_percent
	]
	var spec: InfoPanelSpec = InfoPanelSpec.new()
	spec.id = &"fleet.crew.ratio"
	spec.title = TextRef.ui("fleet.ship", [desc.ship_uid])
	var ship: Ship = state.ship(desc.ship_uid)
	if ship != null:
		spec.picture = StringName("original:ship_type:%d:card" % ship.type_id)
		spec.context = {"ship_name": InformationText.ship_name(ship), "crew": desc.crew}
	for group: int in 3:
		(
			spec
			. fields
			. append(
				{
					"label": TextRef.ui(GROUP_LABELS[group]),
					"value": TextRef.ui("fleet.crew.ratio_value", [percents[group], counts[group]]),
					# RC-264：加减行（只用鼠标也能调）。答案值同 options：2×组为增加、2×组+1 为减少。
					"minus": 2 * group + 1,
					"plus": 2 * group,
					"ratio_set": RATIO_SET_BASE[group],
					"current": percents[group],
					"arrows": true
				}
			)
		)
	spec.options.assign(options)
	return spec
