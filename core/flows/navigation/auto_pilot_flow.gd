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
	var area: Rect2i = NpcRules.window(NpcRules.position(fleet))
	var outside_window: bool = not NpcRules.inside(target, area)
	var port_origin: Vector2i = Vector2i(-1, -1)
	var known_port_id: int = -1
	var landing_village: Vector2i = Vector2i(-1, -1)
	if tile >= 0x74 and tile <= 0x7b:
		var base: int = 0x74 if tile <= 0x77 else 0x78
		var dx: int = (tile - base) & 1
		var px: int = posmod(target.x - dx, map.width) if map.width > 0 else target.x - dx
		port_origin = Vector2i(px, target.y - ((tile - base) >> 1))
		known_port_id = _known_port_at(owner, ctx.data, port_origin)
		outside_window = not NpcRules.inside(port_origin, area)
		if not outside_window:
			var copy: Fleet = Fleet.from_dict(fleet.to_dict())
			copy.target_x = port_origin.x
			copy.target_y = port_origin.y
			copy.exact_target = true
			copy.objective = 0
			target = NpcRouteRules.resolve(copy, ctx.data.npc_graph(), map, area)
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
	# UX-006：远距点中已知港口超出 72×72 局部窗时，若有会测量的大副且玩家已探明航路图存在可达路径则衔接全球委任航路；
	# 否则尝试局部直航，失败时按缺测量技能或距离过远给出明确提示，不再笼统报“船开不到那里”。
	var exact: bool = true
	var chosen_target: Vector2i = target
	var can_global: bool = (
		known_port_id >= 0
		and outside_window
		and qualified(owner)
		and _global_port_reachable(ctx, fleet, port_origin)
	)
	if can_global:
		exact = false
		chosen_target = port_origin
		landing_village = Vector2i(-1, -1)
	elif outside_window and port_origin.x >= 0:
		chosen_target = Vector2i(-1, -1)
		for offset: Vector2i in NpcLocalRoute.PORT_OFFSETS:
			var berth: Vector2i = port_origin + offset
			if MoveRules.passable(map, berth) and _berth_connected(ctx, fleet, berth):
				chosen_target = berth
				break
	elif not reachable(ctx, fleet, target, true):
		chosen_target = Vector2i(-1, -1)
	if chosen_target.x < 0:
		var reason: String = "voyage.point_unreachable"
		if known_port_id >= 0 and outside_window:
			reason = (
				"voyage.point_too_far_no_survey" if not qualified(owner) else "voyage.point_too_far"
			)
		elif outside_window:
			reason = "voyage.point_too_far"
		await ctx.ui.show_text(TextRef.ui(reason))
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
	AutoPilotRules.select_target(fleet, owner.voyage, chosen_target, exact)
	return FlowResult.make()


## UX-018：在副本上沿可达航点跨窗，直到能直接洪泛到指定泊位。
## 不调用到港偏移逻辑，防止把另一个泊位的连通性误算到当前候选。循环或超预算则不启航。
static func _berth_connected(ctx: FlowContext, fleet: Fleet, berth: Vector2i) -> bool:
	var map: WorldMapDef = ctx.data.world_map()
	var probe: Fleet = Fleet.from_dict(fleet.to_dict())
	var seen: Dictionary[Vector2i, bool] = {}
	for step: int in 12:
		var pos: Vector2i = NpcRules.position(probe)
		if pos == berth:
			return true
		if seen.has(pos):
			return false
		seen[pos] = true
		var area: Rect2i = NpcRules.window(pos)
		if area.encloses(Rect2i(berth, Vector2i(2, 2))):
			return not NpcLocalRoute.flood(map, area, pos, berth).is_empty()
		if not AutoPilotRules.local(probe, map, area, berth):
			return false
		probe.world_x = posmod(probe.waypoint_x, map.width)
		probe.world_y = probe.waypoint_y
	return false


## 查 2×2 港口左上原点对应的已知港口编号；未知或非港口返回 -1。
static func _known_port_at(owner: GameState, data: GameData, origin: Vector2i) -> int:
	if owner == null or data == null or origin.x < 0 or origin.y < 0:
		return -1
	for location: PortLocation in owner.port_locations:
		if not location.known:
			continue
		var port: PortDef = data.port(location.id)
		if port != null and Vector2i(port.world_x, port.world_y) == origin:
			return location.id
	return -1


## 远距已知港全球委任可达判定：显式校验玩家已探索节点过滤后的填表结果与有效槽（含同节点直达），
## 避免 AutoPilotRules.prepare 忽略 fill 失败后沿旧 route_nodes 槽（如默认 0 号节点）误启航。
static func _global_port_reachable(ctx: FlowContext, fleet: Fleet, target: Vector2i) -> bool:
	if ctx.data.npc_graph() == null or ctx.data.world_map() == null:
		return false
	if NpcRules.position(fleet) == target:
		return true
	var copy: Fleet = Fleet.from_dict(fleet.to_dict())
	var control: VoyageControl = VoyageControl.new()
	AutoPilotRules.select_target(copy, control, target, false)
	var graph: NpcGraph = AutoPilotRules.player_graph(
		ctx.data.npc_graph(), ctx.state.world.charted_nodes
	)
	if not NpcRouteRules.fill(copy, graph):
		return false
	if not copy.exact_target and not copy.route_filled.has(true):
		return false
	AutoPilotRules.next_heading(copy, control, graph, ctx.data.world_map())
	return control.auto_navigation


## 任意点目标格 target 船能否开过去：在舰队与航行控制的副本上设目标、走一遍第一步寻路（与 VoyageService.run_auto_step
## 同一套 AutoPilotRules），寻路失败（清了自动航行位）即到不了。只读，不改状态、不取随机。已在目标格时算到得了。
static func reachable(ctx: FlowContext, fleet: Fleet, target: Vector2i, exact: bool = true) -> bool:
	if not exact:
		return _global_port_reachable(ctx, fleet, target)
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
