# K07 NV1/2：领域编排读取只读定义与自身舰队位置；人物/船只不在此写入。
class_name VoyageService
extends RefCounted

## RC-398（RCW-0234 RC18，多瑙河弯道）：船占 2×2 格，撞岸时 MoveRules.attempt 只改格内分数、整格不动却报成功
## （贴岸滑行）；原版只在移动失败时重算航点（CH29468），旧航点被弯角挡住就永远不重算，船在弯前来回转向、白耗时日。
## 现代化差异（登差异台账）：整格连续不变超过“以当前航速走完一格的步数 + STALL_SLACK”，先从当前格重算一次局部航点；
## 重算后仍不动就按 DEC-AUTOPILOT-FAIL-STOP 停船提示。一格 60 个分数单位（MoveRules.attempt），航速 20 时 3 步走完一格，
## 逆流时按航速减流速算；再加 STALL_SLACK 2 步余量（偏航备选会慢一两步），即 5 步不出格才算卡住；航速 0（无风）不计数。只读地图与舰队，不取随机。
## RC-430（RCW-0245 RC19，西非岬角）：卡住不一定是同一格——旧航点是在上一个 72 格窗口里按窗口边裁出来的点
## （NpcLocalRoute.clip），单格是水、2×2 的船却进不去，船在它旁边两格之间来回（偏航备选一步过去、一步回来），
## 整格每步都变，按“同一格”计数永远不触发。改按“离当前要去的点（航点、目标或航路节点）的格距”有没有缩短计：
## 预算内没缩短就算卡住。重算时丢掉这个旧航点，从当前格的窗口按航路目标重新取（与 prepare 同一套 resolve + local），
## 不再朝旧航点泛洪（朝它泛洪只会再给回同一点）。
## RC-474（sail_joao 塞维利亚河口）：只看整格格距会把贴岸慢行误判成卡住——船横向被岸挡住、航向 0/1 交替，
## 格内纵向分数每两步净靠近航点 8，6 步预算内整格没变就被停船，再走三步本可出格。改按格内分数精度量离要去的点的
## 距离（同样取两轴较大者），比历来最近还近就算在走、计数归零；真贴岸时分数钉住或只往外漂，照样计数。
## “已重算”仍只在整格格距缩短时清，避免每次重算后挪一点分数就无限重算、永不停船。
const STALL_SLACK: int = 2
const CELL_FRACTION: int = 60

var landing_site: int = -1
var landing_water: int = -1
## 点击已发现村落开启自动航行时记录的村落 2×2 左上原点（只在本服务内，不进存档）；到达泊位时自动触发登陆确认。
var auto_landing_cell: Vector2i = Vector2i(-1, -1)
var _state: GameState
var _data: GameData
var _events: EventBus
var _warned: Dictionary[StringName, bool] = {}
## RC-398/RC-430 自动航行卡住检测（只在本服务里，不进存档）：当前要去的点、到它的最近格距、
## 连着几步没缩短、缩短之前是否已重算过航点。
var _stall_goal: Vector2i = Vector2i(-1, -1)
var _stall_best: int = 0
var _stall_near: int = 0
var _stall_steps: int = 0
var _stall_retried: bool = false


func _init(state: GameState, data: GameData, events: EventBus) -> void:
	_state = state
	_data = data
	_events = events
	# #308 / R6:DOS-CH:LANDING:SITE：恢复存档的地点；NAV-20 同时恢复现代持久水域。
	landing_site = state.voyage.current_landing_site_id
	landing_water = state.voyage.current_landing_water


## RC-429（DEC-MODERNIZE，登差异台账）：村落/野外登陆选“等待”后船处于登陆待机（landing_kind≠0、下锚）。
## 原版唯一出口是回登陆菜单选“出航”；现代界面多出的根层“停船/出航”钮、方向键、点海面只清锚，
## 待机没清，船开走后状态条仍写“登陆待机”、航海子菜单前三项灰着。船一离开待机（不再下锚或设了自动航行）
## 或进港，就由 VoyageFlow 在这里一并清掉登陆待机、地点与水域（地点清掉后“登陆”也不再重开远处那个村落）；
## 登陆菜单“出航”仍按原版走 LandingFlow。
func leave_landing_wait() -> void:
	var control: VoyageControl = _state.voyage
	if control.landing_kind == 0:
		return
	control.landing_kind = 0
	control.current_landing_site_id = -1
	control.current_landing_water = -1
	landing_site = -1
	landing_water = -1


func run_voyage(ctx: FlowContext, from_port: int) -> VoyageEnd:
	if ctx.state != _state or ctx.data != _data or _state.player_fleet() == null:
		return VoyageEnd.interrupted(FlowResult.make(FlowResult.Kind.CANCELLED))
	if _data.world_map() == null or ctx.services.calendar == null:
		warn_once(&"voyage.required_input_missing")
		return VoyageEnd.interrupted(FlowResult.make(FlowResult.Kind.CANCELLED))
	var calendar: CalendarService = ctx.services.calendar
	if not calendar.can_continue() or not calendar.owns(ctx):
		return VoyageEnd.interrupted(FlowResult.make(FlowResult.Kind.CANCELLED))
	# 中文39ED7：海上航行例程（2fd9:14F3C）入口先 lcall 2fd9:333A 重算已探明航路节点，出港与海上读档都经此。
	if ctx.services.world is WorldService:
		(ctx.services.world as WorldService).refresh_charted_nodes()
	if from_port >= 0:
		if _state.world.current_port_id != from_port:
			return VoyageEnd.interrupted(FlowResult.make(FlowResult.Kind.CANCELLED))
		await depart(ctx, from_port)
		if not calendar.owns(ctx):
			return VoyageEnd.interrupted(calendar.replaced())
	return await VoyageFlow.run(ctx, self)


## MOD05 departure：父层已扣城市成本；不重新摆放、不加SEA_STEP，不重入A0。
func depart(ctx: FlowContext, port_id: int) -> void:
	auto_landing_cell = Vector2i(-1, -1)
	var calendar: CalendarService = ctx.services.calendar
	_state.party.days_at_sea = 0
	_state.player_fleet().heading = 8
	_state.voyage.anchored = false
	if ctx.services.fleet == null:
		warn_once(&"voyage.supplies_unwired")
	else:
		for message: TextRef in ctx.services.fleet.daily_consumption(ctx.rng.main, true):
			await ctx.ui.show_text(message)
			if not calendar.owns(ctx):
				return
	_state.world.current_port_id = -1
	_state.world.loaded_port_id = -1
	if ctx.services.world is WorldService:
		var world: WorldService = ctx.services.world
		world.cache_departure_items()
		world.refresh_lookout()
		world.initialize_sea_view()
	_events.emit(&"voyage.departed", {"port_id": port_id})


func get_player_position() -> Vector2i:
	var fleet: Fleet = _state.player_fleet()
	return Vector2i(fleet.world_x, fleet.world_y) if fleet != null else Vector2i(-1, -1)


## #124 输入辅助复用已核2x2通行，不改变航向、速度或随机。
func is_passable(position: Vector2i) -> bool:
	return MoveRules.passable(_data.world_map(), position)


func is_at_sea() -> bool:
	return _state.world.current_port_id == -1


func get_panel_speed() -> int:
	return SpeedRules.panel_estimate(project_ships(true))


func get_actual_speed() -> int:
	var fleet: Fleet = _state.player_fleet()
	if fleet == null:
		return -1
	# CH368B4先查自动位，368BB仅手动路径受锚位约束。
	if fleet.heading == 8 or (_state.voyage.anchored and not _state.voyage.auto_navigation):
		return 0
	return SpeedRules.actual_speed(
		project_ships(false),
		_state.voyage.wind_speed,
		absi(_state.voyage.wind_direction - fleet.heading)
	)


func project_ships(panel: bool) -> Array[SailingShip]:
	var result: Array[SailingShip] = []
	var fleet: Fleet = _state.player_fleet()
	if fleet == null:
		return result
	var difference: int = absi(_state.voyage.wind_direction - fleet.heading)
	for desc: FleetShip in fleet.ships:
		if desc.activity != 1:
			continue
		var ship: Ship = _state.ship(desc.ship_uid)
		var inventory: ShipInventory = null
		for candidate: ShipInventory in _state.inventories:
			if candidate.ship_uid == desc.ship_uid:
				inventory = candidate
		var value: SailingShip = SailingShip.new()
		result.append(value)  # 悬空引用保留非法投影，使整船队拒绝，不能偷偷漏掉慢船。
		if ship == null or inventory == null:
			continue
		var definition: ShipTypeDef = _data.ship_type(ship.type_id)
		var captain: Person = _state.person(inventory.captain_id)
		if definition == null or captain == null:
			continue
		value.ship_uid = ship.uid
		value.crew = desc.crew
		value.navigation_percent = inventory.sailing_crew_percent
		value.minimum_crew = definition.min_crew
		var gun_weight: int = _data.gun_cargo_weight(desc.cannon_type)
		if gun_weight < 0:
			value.minimum_crew = 0
			continue
		# K09已核负重规则按当前货舱/船员投影，不使用可能滞后的存档缓存。
		value.load = ShipLoadRules.calculate(inventory, desc, gun_weight)
		value.capacity = definition.capacity
		value.power = desc.sails
		value.tacking = desc.rudder
		value.nav_level = captain.nav_level
		value.seamanship = captain.seamanship
		value.wind_floor_disabled = ship.wind_floor_disabled
		value.coefficient = _data.wind_coefficient(
			difference, ship.type_id if panel else definition.wind_matrix_column, panel
		)
	return result


func move(course: Vector2i = Vector2i.ZERO) -> bool:
	return _move(-1) if course == Vector2i.ZERO else _advance(-1, course)


func _move(effective_heading: int) -> bool:
	return _advance(effective_heading, Vector2i.ZERO)


func _advance(effective_heading: int, course: Vector2i) -> bool:
	var fleet: Fleet = _state.player_fleet()
	var speed: int = get_actual_speed()
	if fleet == null or speed < 0:
		return false
	var heading: int = 8 if _state.voyage.anchored else fleet.heading
	if effective_heading >= 0:
		heading = effective_heading
	var current: Vector2i = (
		MoveRules.VECTORS[_state.voyage.current_direction & 7] * _state.voyage.current_speed
	)
	var moved: bool = MoveRules.step(fleet, _data.world_map(), heading, speed, current, course)
	_events.emit(&"voyage.speed_changed", {"value": speed})
	# #130 review1：只扩展观察载荷，原MoveRules.step结果不重算、不改提交顺序。
	_events.emit(
		&"voyage.moved", {"pos": get_player_position(), "heading": fleet.heading, "moved": moved}
	)
	if not moved and _state.voyage.auto_navigation:
		AutoPilotRules.retry(fleet, _state.voyage, _data.world_map())
	return moved


func run_auto_step(ctx: FlowContext) -> FlowResult:
	var services: Services = ctx.services
	var calendar: CalendarService = services.calendar
	if calendar == null or not calendar.owns(ctx) or not calendar.can_continue():
		return FlowResult.make(FlowResult.Kind.CANCELLED)
	var fleet: Fleet = _state.player_fleet()
	if fleet == null or ctx.state != _state:
		return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
	# CH368CC/368D3: exact arrival尝试入港；拒绝或没有港口时清auto。
	# RC-417（DEC-AUTOPILOT-ARRIVE-END，按 DEC-MODERNIZE；用户 2026-11-27 定“改成到达即结束”）：偏离原版“拒绝入港后重开任意点选点”，
	# 到达即结束：下锚停在目标格（同原版重开选点时 AutoPilotFlow.destination 入口置锚、取消后的状态），
	# 回到普通海上输入，时间照走、方向键直接开船（手动移动清锚）。点海面与菜单“任意点”两个入口同走这里。
	if NpcRules.position(fleet) == Vector2i(fleet.target_x, fleet.target_y):
		return await _arrive_auto(ctx, services, calendar)
	# 每步快照已探索图，确保本步揭图/读档后的过滤即时生效；不缓存可变知识。
	var graph: NpcGraph = AutoPilotRules.player_graph(_data.npc_graph(), _state.world.charted_nodes)
	var heading: int = AutoPilotRules.next_heading(fleet, _state.voyage, graph, _data.world_map())
	var speed: int = get_actual_speed()
	_move(heading)  # CH368B4：自动路径优先，不清取消选点留下的锚位。
	var reason: String = "voyage.route_not_found"
	if _state.voyage.auto_navigation:
		_check_stall(fleet, graph, speed)
		if not _state.voyage.auto_navigation:
			reason = "voyage.coast_blocked"
			if _current_cancels(heading, speed) or _short_crew(fleet):
				reason = "voyage.no_progress"
	if not _state.voyage.auto_navigation:
		# DEC-AUTOPILOT-FAIL-STOP：原版 3691E 寻路失败只清 80，之后按旧航向继续开；
		# 产品差异改为停船（锚位，手动改向即解除）并提示。提示走继续标记，不取随机。
		auto_landing_cell = Vector2i(-1, -1)
		_state.voyage.anchored = true
		await ctx.ui.show_text(TextRef.ui(reason))
	return FlowResult.make()


# 与 MoveRules 一样使用八向整数向量，投影到本步自动航向，斜向的自身点积为 2。
func _current_cancels(heading: int, speed: int) -> bool:
	var bow: Vector2i = MoveRules.VECTORS[heading]
	var drift: Vector2i = MoveRules.VECTORS[_state.voyage.current_direction & 7]
	var opposing: int = -(bow.x * drift.x + bow.y * drift.y) * _state.voyage.current_speed
	return opposing > 0 and opposing >= speed * bow.length_squared()


# 旗舰按主角任船长的活动船认定，调换船位后不一定在首槽。
func _short_crew(fleet: Fleet) -> bool:
	var ship: Ship = InformationProjection.flagship(_state, fleet, true)
	if ship == null:
		return false
	var definition: ShipTypeDef = _data.ship_type(ship.type_id)
	for entry: FleetShip in fleet.ships:
		if entry.ship_uid == ship.uid:
			return definition != null and entry.crew < definition.min_crew
	return false


func _arrive_auto(ctx: FlowContext, services: Services, calendar: CalendarService) -> FlowResult:
	var result: FlowResult = FlowResult.make()
	var village_arrival: bool = auto_landing_cell.x >= 0
	if village_arrival:
		var land_cell: Vector2i = auto_landing_cell
		auto_landing_cell = Vector2i(-1, -1)
		_state.voyage.anchored = true
		result = await SeaLandingFlow.run_at(ctx, self, land_cell)
	else:
		await port_call(ctx)
	if ctx.services != services or not calendar.owns(ctx):
		return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
	_state.voyage.auto_navigation = false
	if not village_arrival and is_at_sea():
		_state.voyage.anchored = true
	return result


## RC-398/RC-430：离当前要去的点的格距超过预算没缩短，先丢掉旧航点从当前格重算一次，重算后仍不缩短就清自动航行
## （随后停船提示）。要去的点换了（到了航点、换了航路节点）只重新起算，不清“已重算”；格距缩短才算真走动了。
func _check_stall(fleet: Fleet, graph: NpcGraph, speed: int) -> void:
	var cell: Vector2i = NpcRules.position(fleet)
	var goal: Vector2i = NpcRouteRules.effective(fleet, graph)
	var distance: int = maxi(absi(goal.x - cell.x), absi(goal.y - cell.y))
	var near: int = _fraction_distance(fleet, goal)
	if goal != _stall_goal or speed <= 0:
		_stall_goal = goal
		_stall_best = distance
		_stall_near = near
		_stall_steps = 0
		return
	if distance < _stall_best:
		_stall_best = distance
		_stall_near = near
		_stall_steps = 0
		_stall_retried = false
		return
	if near < _stall_near:
		_stall_near = near
		_stall_steps = 0
		return
	_stall_steps += 1
	# 逆流时净前进按航速减流速算（至少 1），不把顶流慢行误当卡住。
	var net: int = maxi(1, speed - _state.voyage.current_speed)
	if _stall_steps < IntOps.div_trunc(CELL_FRACTION + net - 1, net) + STALL_SLACK:
		return
	_stall_steps = 0
	if not _stall_retried and _replan(fleet, graph):
		_stall_retried = true
		return
	AutoPilotRules.stop(fleet, _state.voyage)


## RC-474：船（格内分数精度）到要去那一格中心的距离，取两轴较大者，单位为格内分数（一格 CELL_FRACTION）。
func _fraction_distance(fleet: Fleet, goal: Vector2i) -> int:
	var half: int = IntOps.div_trunc(CELL_FRACTION, 2)
	var dx: int = goal.x * CELL_FRACTION + half - (fleet.world_x * CELL_FRACTION + fleet.fraction_x)
	var dy: int = goal.y * CELL_FRACTION + half - (fleet.world_y * CELL_FRACTION + fleet.fraction_y)
	return maxi(absi(dx), absi(dy))


## 丢掉旧航点，从当前格的窗口朝航路目标（精确目标或当前航路节点，与 prepare 同一套 resolve）重算一次局部航点：
## 与寻路同一套 local（窗口内泛洪，越界时切区或裁到窗口边）；重算不出返回 false。
func _replan(fleet: Fleet, graph: NpcGraph) -> bool:
	var cell: Vector2i = NpcRules.position(fleet)
	var area: Rect2i = NpcRules.window(cell)
	fleet.waypoint_active = false
	var target: Vector2i = NpcRouteRules.resolve(fleet, graph, _data.world_map(), area)
	if target == cell:
		return false
	return AutoPilotRules.local(fleet, _data.world_map(), area, target)


## MOD05 port-call：每点精确marker/港口门，拒绝恢复FF；不在确认后跳过本步剩余阶段。
## asked 为玩家明说要靠港（“靠港”指令、登陆选到港口格）；委任或任意点航行到达时为 false。
func port_call(ctx: FlowContext, asked: bool = false) -> int:
	var owner: Services = ctx.services
	var calendar: CalendarService = ctx.services.calendar
	var ports: Array[PortDef] = []
	for identifier: int in _data.ids(&"ports"):
		ports.append(_data.port(identifier))
	var known: Array[int] = []
	for location: PortLocation in _state.port_locations:
		if location.known:
			known.append(location.id)
	var accepted: int = -1
	var origin: Vector2i = get_player_position()
	for offset: Vector2i in ArrivalRules.PORT_NEIGHBORS:
		var port_id: int = ArrivalRules.port_at(origin + offset, _data.world_map(), ports, known)
		if port_id < 0:
			continue
		_state.world.current_port_id = port_id
		# 契约 29（portrait-callsites.md 2114D）：参谋（副官优先）问 16Dh 靠港，21170 关窗。
		DialogPortrait.show_advisor(ctx)
		var question: TextRef = TextRef.ui("voyage.enter_port", [port_id])
		var answer: Choice = await ctx.ui.confirm(
			question, DialogPortrait.advisor_card(_state, TextRef.ui("sea.dock.ask", [port_id]))
		)
		DialogPortrait.close(ctx)
		if ctx.services != owner or not calendar.owns(ctx):
			calendar.replaced()
			return -1
		if answer.value != 1:
			_state.world.current_port_id = -1
			return -1
		accepted = port_id
		# #321 中文21273..21285：接受入港后、20F16之前写日志type0（航海天数BYTE、港口）。
		if ctx.services.world is WorldService:
			(ctx.services.world as WorldService).append_voyage_log(
				VoyageLogRules.KIND_ARRIVAL, IntOps.u8(_state.party.days_at_sea), port_id
			)
		if ctx.services.economy != null:
			ctx.services.economy.begin_harbor_supply(port_id)
		# 中文20F28：入港先把港口位置标志 OR 50h（已知 10h、来访 40h），与新游戏母港 1BB7C 同一写法。
		var location: PortLocation = NationDomain.location(_state, port_id)
		if location != null:
			location.known = true
			location.visited = true
		# MOD08 rats-scurvy/weather-lifecycle：PortCall flags &= C0；保留两公告位。
		# 中文20F16/20F36：接受入港立即清除暴风雨。
		AudioCues.sfx_clear(ctx)
		_state.voyage.anomaly = 0
		_state.voyage.rats = false
		_state.voyage.scurvy = false
		_state.voyage.anchored = true
		if ctx.services.city != null:
			ctx.services.city.reset()
		if not await _arrival_rewards(ctx, owner, calendar):
			return -1
		# 中文20FF1：到港奖励循环之后 lcall 2fd9:333A，按已揭海图重算已探明航路节点（RC-143/144）。
		if ctx.services.world is WorldService:
			(ctx.services.world as WorldService).refresh_charted_nodes()
		# RC-326 中文/DOS-EN 21070..211BB：普通港（current_port < 100）进港即进三港中古船 LRU：命中移到队首不取随机，
		# 未命中挤掉最久未访问的一条并当场生成 3 本地 + 2 共享（buildings.md Used Ship）。补给港没有 PortState，跳过。
		if _state.port(port_id) != null and owner.fleet != null:
			owner.fleet.visit_shipyard(port_id)
		_events.emit(&"voyage.arrived", {"port_id": port_id})
		# CH/EN port-call成功后继续扫描其余邻点；拒绝才立即返回。
	if accepted < 0:
		await _no_port_notice(ctx, ports, origin, asked)
	return accepted


## RC-431（RCW RC19diag，DEC-MODERNIZE 交互提示，登差异台账）：原版邻格里没有已知港时静默返回，玩家在“？”港旁
## 点“靠港”或开到它的红锚都没有任何反应。现改为：邻格里有未知港（海上显示“？”，含剧情锁住的港）时说
## “这个港口情况不明，暂时靠不了港。”；玩家明说要靠港而邻格里一个港都没有时说“附近没有港口。”。
## 只加提示，规则照旧：未知港仍不能入港，不改 known，不取随机；委任或任意点航行到达海面时不提示。
func _no_port_notice(
	ctx: FlowContext, ports: Array[PortDef], origin: Vector2i, asked: bool
) -> void:
	var map: WorldMapDef = _data.world_map()
	var unknown: bool = false
	for offset: Vector2i in ArrivalRules.PORT_NEIGHBORS:
		var cell: Vector2i = origin + offset
		if map == null or map.tile(cell) not in [0x74, 0x78]:
			continue
		for port: PortDef in ports:
			if Vector2i(port.world_x, port.world_y) == cell:
				unknown = true
	if unknown:
		await ctx.ui.show_text(TextRef.ui("voyage.port_unknown"))
	elif asked:
		await ctx.ui.show_text(TextRef.ui("voyage.no_port_nearby"))


## #311 / 中文20F6C..20FE9：主角后按原名册槽序；不去重、不按人物ID排序。
## 每人只调用一次既有增长服务；其4+3R3与main/ext分流完整保留。
func _arrival_rewards(ctx: FlowContext, owner: Services, calendar: CalendarService) -> bool:
	if owner.fleet == null:
		warn_once(&"voyage.port_rewards_unwired")
		return true
	var identifiers: Array[int] = [_state.player.hero_id]
	identifiers.append_array(_state.party.person_ids)
	for index: int in identifiers.size():
		var identifier: int = identifiers[index]
		if identifier == -1 or identifier == StateReferenceSpecs.NONE_BYTE:
			continue
		var person: Person = _state.person(identifier)
		if person == null:
			warn_once(&"voyage.arrival_person_missing")
			continue
		var doubled: bool = (
			index == 0 or person.post in [Person.Post.CAPTAIN, Person.Post.FIRST_MATE]
		)
		var days: int = mini(IntOps.u8(_state.party.days_at_sea), 70 if doubled else 100)
		var amount: int = IntOps.u16(days * days * (2 if doubled else 1))
		var raised: Array[int] = []
		var messages: Array[TextRef] = owner.fleet.add_experience(
			identifier, &"navigation", amount, raised
		)
		if messages.is_empty():
			continue
		# M7-18 / 中文20E14：每升级一人响一次5号音效，97 IRQ后清除，再等键关窗。
		# 原版先画升级文字再发音；现代show_text等键，故先发音再显示同一文字。
		await AudioCues.port_level_up(ctx)
		if ctx.services != owner or not calendar.owns(ctx):
			calendar.replaced()
			return false
		# 中文20E35：909B 选副官优先的说话者画在右下，20EFA（796D）关窗。
		var speaker: int = DialogPortrait.show_advisor(ctx)
		await ctx.ui.show_text(level_up_text(_state, identifier, index == 0, speaker, raised))
		DialogPortrait.close(ctx)
		if ctx.services != owner or not calendar.owns(ctx):
			calendar.replaced()
			return false
	return true


## FLEET-13 / 中文20E14..20ED3：主语按 20E3C..20E5F：说话者就是升级者→“助手”（DSA652），
## 否则主角调用（AX=0）→“船长”（DSA657），否则人物名；接“的航海等级有所提高。”（DSA65C）。
## 后三次 R3 增量非 0 的依次接“%s、”（DSA672，标签 DS8F6），20EC1 光标退一格印“上升。”（DSA677），
## 即最后一项的“、”被盖掉；三项都没涨时只有第一行。
static func level_up_text(
	state: GameState, person_id: int, hero_call: bool, speaker: int, raised: Array[int]
) -> TextRef:
	var subject: Variant
	if speaker != -1 and speaker == person_id:
		subject = InformationText.main(0x479a2)
	elif hero_call:
		subject = InformationText.main(0x479a7)
	else:
		subject = InformationText.person_first(state.person(person_id))
	var parts: Array = []
	for index: int in mini(raised.size(), 3):
		if raised[index] != 0:
			parts.append(TextRef.of(InformationProjection.ABILITY_LABELS[index]))
	var args: Array = [subject, InformationText.main(0x479ac)]
	for index: int in 3:
		if index >= parts.size():
			args.append("")
		elif index == parts.size() - 1:
			args.append(parts[index])
		else:
			args.append(InformationText.main(0x479c2, [parts[index]]))
	args.append(InformationText.main(0x479c7) if not parts.is_empty() else "")
	return TextRef.ui("fleet.nav_level_up", args)


func warn_once(code: StringName) -> void:
	if not _warned.has(code):
		_warned[code] = true
		Diagnostics.warn(code)
