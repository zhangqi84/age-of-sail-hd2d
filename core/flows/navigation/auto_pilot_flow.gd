# 中文364B3自动到港/3639B任意点：只编排输入，目标字段仍归现有Fleet。
class_name AutoPilotFlow
extends RefCounted

## 中文 855/856：“要委任的话，必须要有会测量的助手。”
const REFUSAL_ALTERNATE: String = "dos-zh:MESSAGE.DAT:byte:0000617E"
const REFUSAL: String = "dos-zh:MESSAGE.DAT:byte:000061A1"
## 交易区名：PubText 385 起 13 条。
const REGION_TEXT: int = 385
const REGION_NAMES: int = 13


static func qualified(state: GameState) -> bool:
	# AEEE依party顺序找首个role3；中文364C9 Person+30 bit10=survey。
	for id: int in state.party.person_ids:
		var person: Person = state.person(id)
		if person != null and person.post == Person.Post.FIRST_MATE:
			return person.skills.has("survey")
	return false


## 中文364D6..364F9：909B 选副官优先的说话者，人物 +2F bit08 置位说 855，
## 没人可说（AL=FF）或该位清时说 856；两句正文相同，只差说话人。失败不抽随机。
static func refuse(ctx: FlowContext) -> void:
	var speaker: Person = ctx.state.person(DialogPortrait.show_advisor(ctx))
	var message: String = (
		REFUSAL_ALTERNATE if speaker != null and speaker.alternate_speech else REFUSAL
	)
	await ctx.ui.show_text(TextRef.of(StringName(message)))
	DialogPortrait.close(ctx)


## 港口所在交易区的名字（伊比利亚、北非……原版 MESSAGE.DAT 13 个区名，酒馆女侍同一套）；
## 委任目的港列表每行右侧显示（A2 定稿帧 06）。没有交易区返回 null。
static func region_name(state: GameState, port_id: int) -> TextRef:
	var port: PortState = NationDomain.port(state, port_id)
	if port == null or port.trade_region_id < 0 or port.trade_region_id >= REGION_NAMES:
		return null
	return PubText.message(REGION_TEXT + port.trade_region_id)


static func auto_port(ctx: FlowContext, _voyage: VoyageService) -> FlowResult:
	if not qualified(ctx.state):
		await refuse(ctx)
		return FlowResult.make()
	var owner: GameState = ctx.state
	var services: Services = ctx.services
	var calendar: CalendarService = services.calendar
	var ids: Array[int] = []
	for location: PortLocation in owner.port_locations:
		if location.known and ctx.data.port(location.id) != null:
			ids.append(location.id)
	ids.sort()
	var menu: MenuSpec = MenuSpec.make(&"voyage.auto_port")
	for id: int in ids:
		var option: MenuOption = MenuOption.make(
			id, TextRef.of(StringName(NationDomain.location(owner, id).name_text_id))
		)
		option.note = region_name(owner, id)
		menu.options.append(option)
	var answer: Choice = await ctx.ui.choose(menu)
	if ctx.state != owner or ctx.services != services or not calendar.owns(ctx):
		return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
	if answer.cancelled and answer.return_menu in [&"sea.29", &"sea.46"]:
		var result: FlowResult = FlowResult.make()
		result.data["return_menu"] = answer.return_menu
		return result
	if answer.cancelled or not ids.has(answer.value):
		return FlowResult.make()
	var port: PortDef = ctx.data.port(answer.value)
	if _voyage != null:
		_voyage.auto_landing_cell = Vector2i(-1, -1)
	AutoPilotRules.select_target(
		owner.player_fleet(), owner.voyage, Vector2i(port.world_x, port.world_y), false
	)
	return FlowResult.make()


static func destination(ctx: FlowContext, voyage: VoyageService) -> FlowResult:
	var owner: GameState = ctx.state
	var services: Services = ctx.services
	var calendar: CalendarService = services.calendar
	var fleet: Fleet = owner.player_fleet()
	if fleet == null or ctx.data.world_map() == null:
		return FlowResult.make(FlowResult.Kind.CANCELLED)
	# CH363A2：取消也保留入口置锚，但不写旧目标/route word/auto。
	owner.voyage.anchored = true
	var origin: Vector2i = SeaViewRules.initialize(NpcRules.position(fleet))
	if ctx.services.world is WorldService:
		var world: WorldService = ctx.services.world
		if world.sea_origin.x >= 0:
			origin = world.sea_origin
	var pick: MapPickSpec = MapPickSpec.new()
	pick.id = &"voyage.destination"
	for y: int in 23:
		for x: int in 23:
			pick.options.append(
				MenuOption.make(
					y * 24 + x, TextRef.ui("voyage.destination.point", [origin.x + x, origin.y + y])
				)
			)
	var answer: Choice = await ctx.ui.pick_on_map(pick)
	if (
		ctx.state != owner
		or ctx.services != services
		or not calendar.owns(ctx)
		or not calendar.can_continue()
	):
		return calendar.replaced()
	if MapPickSpec.is_seam_handoff(answer):
		if voyage != null:
			voyage.auto_landing_cell = Vector2i(-1, -1)
		var handoff: FlowResult = FlowResult.make()
		handoff.data["seam_handoff"] = true
		return handoff
	var direct: Vector2i = MapPickSpec.world_cell(answer)
	var target: Vector2i = direct
	if direct.x < 0:
		var x: int = answer.value % 24
		var y: int = IntOps.div_trunc(answer.value, 24)
		if answer.cancelled or answer.value < 0 or x > 22 or y > 22:
			return FlowResult.make()
		target = origin + Vector2i(x, y)
	elif answer.cancelled:
		return FlowResult.make()
	var map: WorldMapDef = ctx.data.world_map()
	if target.x < 0 or target.y < 0 or target.x >= map.width or target.y >= map.height:
		return FlowResult.make()
	# CH36445..36496：只对港口top-left做12偏移；临时投影复用resolve，不改objective。
	# 远距直接点港超出当前 72×72 窗口时，同样按 PORT_OFFSETS 取邻近可通行的泊位格。
	var tile: int = map.tile(target)
	var landing_village: Vector2i = Vector2i(-1, -1)
	if tile >= 0x74 and tile <= 0x7b:
		var area: Rect2i = NpcRules.window(NpcRules.position(fleet))
		if NpcRules.inside(target, area):
			var copy: Fleet = Fleet.from_dict(fleet.to_dict())
			copy.target_x = target.x
			copy.target_y = target.y
			copy.exact_target = true
			copy.objective = 0
			target = NpcRouteRules.resolve(copy, ctx.data.npc_graph(), map, area)
		else:
			for offset: Vector2i in NpcLocalRoute.PORT_OFFSETS:
				var berth: Vector2i = target + offset
				if MoveRules.passable(map, berth):
					target = berth
					break
	elif tile >= 0x7c and tile <= 0x7f:
		# 现代化交互（DEC-SEA-VILLAGE-DISCOVERY）：点到已发现村落时与点港口一致，自动折算到最近的可达泊位，
		# 到达后弹出村落登陆确认；未发现或本局排除的空位不走此折算。
		var village_cell: Vector2i = ArrivalRules.village_origin(target, map)
		if ArrivalRules.visible_village_at(village_cell, owner, ctx.data) >= 0:
			var berth: Vector2i = ArrivalRules.village_berth(
				village_cell,
				NpcRules.position(fleet),
				map,
				func(cell: Vector2i) -> bool: return reachable(ctx, fleet, cell)
			)
			if berth.x >= 0:
				target = berth
				landing_village = village_cell
	# RC-286（按 DEC-MODERNIZE）：原版点到船开不进的格（陆地、窄水道）也先启航，第一步寻路失败才停船提示；
	# 改为先用舰队副本走一遍第一步寻路，到不了就直接提示、留在入口置锚，不启航。
	if not reachable(ctx, fleet, target):
		await ctx.ui.show_text(TextRef.ui("voyage.point_unreachable"))
		if (
			ctx.state != owner
			or ctx.services != services
			or not calendar.owns(ctx)
			or not calendar.can_continue()
		):
			return calendar.replaced()
		return FlowResult.make()
	# 中文DS1005 bit80只在261F0手动/停船、368E4到达、3691E寻路失败、39F3A/3A044登陆待机清除；
	# 遇敌、暴风、缺粮都不停自动航行（入港20F2C/2126E只置锚，368B4先查C0）。
	if voyage != null:
		voyage.auto_landing_cell = landing_village
	AutoPilotRules.select_target(fleet, owner.voyage, target, true)
	return FlowResult.make()


## 任意点目标格 target 船能否开过去：在舰队与航行控制的副本上设目标、走一遍第一步寻路（与 VoyageService.run_auto_step
## 同一套 AutoPilotRules），寻路失败（清了自动航行位）即到不了。只读，不改状态、不取随机。已在目标格时算到得了。
static func reachable(ctx: FlowContext, fleet: Fleet, target: Vector2i) -> bool:
	if NpcRules.position(fleet) == target:
		return true
	var copy: Fleet = Fleet.from_dict(fleet.to_dict())
	var control: VoyageControl = VoyageControl.new()
	AutoPilotRules.select_target(copy, control, target, true)
	if ctx.data.npc_graph() == null:
		return true  # 没有航路图时无从判断，照旧启航（由第一步寻路处理）
	var graph: NpcGraph = AutoPilotRules.player_graph(
		ctx.data.npc_graph(), ctx.state.world.charted_nodes
	)
	AutoPilotRules.next_heading(copy, control, graph, ctx.data.world_map())
	return control.auto_navigation
