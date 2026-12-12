# 路线推进器航行模式的静态辅助（#322 第 9 项口径 B）：港口坐标与靠港格、暴风区块、船员目标、
# 修船费、追击判定。只读状态替玩家做判断，不写游戏状态、不抽随机。
class_name RouteSeaChart
extends RefCounted

## 招募船员补到船型最低船员数的这个倍数（分子/分母）。
const CREW_FLOOR_NUM: int = 5
const CREW_FLOOR_DEN: int = 4
## 有爵位（会被海盗追击）时招募补到上限的这个比例。
const CREW_SHARE_NUM: int = 1
const CREW_SHARE_DEN: int = 2
const PURSUIT_OBJECTIVES: Array[int] = [5, 6, 7, 8, 10]
## 主动开战的最晚时刻：与传送版 RouteDriver.BATTLE_TICK 同为 18，留出到日落（tick 63）的完整回合余量
## （卡塔丽娜第 33 步傍晚开战，打到日落以结果码 1 结束，60 号舰队未被击败）。
const ATTACK_LATEST_TICK: int = 18
## 分段规划的航程估计：直线距离按这个比例（分子/分母）放大，和海路图航程取小者。
const DIRECT_FACTOR_NUM: int = 5
const DIRECT_FACTOR_DEN: int = 4


static func repair_cost(ctx: FlowContext, uid: int) -> int:
	var desc: FleetShip = ctx.services.fleet.descriptor(uid)
	var ship: Ship = ctx.state.ship(uid)
	if desc == null or ship == null or ctx.data.ship_type(ship.type_id) == null:
		return 0
	return ShipyardRules.repair_cost(desc, ctx.data.ship_type(ship.type_id))


static func port_point(ctx: FlowContext, port: int) -> Vector2i:
	var definition: PortDef = ctx.data.port(port)
	return Vector2i(definition.world_x, definition.world_y)


## 港口的靠港格（VoyageService.port_call 只认这 12 个偏移）。
static func port_seeds(point: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for offset: Vector2i in ArrivalRules.PORT_NEIGHBORS:
		result.append(point - offset)
	return result


## 当月有暴风标记的天气区块（原始风值 0x80）；按区块中心取样 GameData.weather_region。
static func storm_regions(ctx: FlowContext) -> PackedByteArray:
	var result: PackedByteArray = []
	result.resize(SeaDistance.REGION_COLUMNS * 15)
	for row: int in 15:
		for column: int in SeaDistance.REGION_COLUMNS:
			var center: Vector2i = Vector2i(column * 72 + 36, row * 72 + 36)
			var sample: Vector2i = ctx.data.weather_region(center, ctx.state.calendar.month)
			var stormy: bool = sample.x >= 0 and (sample.x & 0x80) != 0
			result[row * SeaDistance.REGION_COLUMNS + column] = 1 if stormy else 0
	return result


## 港口到终点：取其靠港格在终点距离场里的最小值；都没搜到时为 -1。
static func port_left(field: SeaDistance, point: Vector2i) -> int:
	var best: int = -1
	for seed: Vector2i in port_seeds(point):
		var value: int = field.value(seed)
		if value >= 0 and (best < 0 or value < best):
			best = value
	return best


## 目标舰队的任务是追击主角（任务 5/6/7/8/10，参数是主角编号，见 NpcReactionRules.pursuit）。
static func pursuing_hero(ctx: FlowContext, fleet: Fleet) -> bool:
	return (
		fleet != null
		and fleet.objective in PURSUIT_OBJECTIVES
		and fleet.objective_argument == ctx.state.player.hero_id
	)


## 有现役船的船员少于船型最低船员数。
static func undermanned(ctx: FlowContext) -> bool:
	for desc: FleetShip in SupplyRules.active(ctx.state):
		var ship: Ship = ctx.state.ship(desc.ship_uid)
		var definition: ShipTypeDef = ctx.data.ship_type(ship.type_id) if ship != null else null
		if definition != null and desc.crew < definition.min_crew:
			return true
	return false


## 出港时各现役船的耐久/最大耐久（暴风每次把最大耐久减 1，WeatherRules.damaged_condition）。
static func hulls(ctx: FlowContext) -> Array[String]:
	var result: Array[String] = []
	for desc: FleetShip in SupplyRules.active(ctx.state):
		result.append("%d:%d/%d" % [desc.ship_uid, desc.durability, desc.max_durability])
	return result


## 现役船船员：uid:现有/推进器目标/船型最低船员数（路线摘要排查用）。
static func crews(ctx: FlowContext) -> Array[String]:
	var result: Array[String] = []
	for desc: FleetShip in SupplyRules.active(ctx.state):
		var ship: Ship = ctx.state.ship(desc.ship_uid)
		var definition: ShipTypeDef = ctx.data.ship_type(ship.type_id) if ship != null else null
		var floor_crew: int = definition.min_crew if definition != null else 0
		result.append(
			"%d:%d/%d/%d" % [desc.ship_uid, desc.crew, crew_target(ctx, desc.ship_uid), floor_crew]
		)
	return result


## 远航时船员越多食水越不经用：只补到船型最低船员数的 CREW_FLOOR_NUM/CREW_FLOOR_DEN（不超过上限）。
## 航速按船员/最低船员数折算、满 100% 封顶（SpeedRules.actual_ship），多出的人只吃食水；
## 留 1/4 余量抵途中减员。主角有爵位时会被海盗长期追击（docs/research/pirate-pursuit.md），
## 海战要靠人数，补到上限的 CREW_SHARE_NUM/CREW_SHARE_DEN。
static func crew_target(ctx: FlowContext, uid: int) -> int:
	var ship: Ship = ctx.state.ship(uid)
	if ship == null:
		return 0
	var definition: ShipTypeDef = ctx.data.ship_type(ship.type_id)
	var floor_crew: int = 0
	if definition != null:
		floor_crew = IntOps.div_trunc(
			definition.min_crew * CREW_FLOOR_NUM + CREW_FLOOR_DEN - 1, CREW_FLOOR_DEN
		)
	if NpcMissionRules.rank(ctx.state) != 0:
		floor_crew = maxi(
			floor_crew, IntOps.div_trunc(ship.crew_capacity * CREW_SHARE_NUM, CREW_SHARE_DEN)
		)
	return mini(ship.crew_capacity, floor_crew)


static func crew_shortfall(ctx: FlowContext) -> int:
	var total: int = 0
	for desc: FleetShip in SupplyRules.active(ctx.state):
		total += maxi(0, crew_target(ctx, desc.ship_uid) - desc.crew)
	return total


## 现役船超过 crew_target 的船员总数（酒馆解雇的对象）。
static func crew_excess(ctx: FlowContext) -> int:
	var total: int = 0
	for desc: FleetShip in SupplyRules.active(ctx.state):
		total += maxi(0, desc.crew - crew_target(ctx, desc.ship_uid))
	return total


## 沿海路图航程最近的普通港：跳过 refused 中的港与 skip；找不到时返回 fallback。
static func nearest_port(ctx: FlowContext, refused: Dictionary, skip: int, fallback: int) -> int:
	var here: Vector2i = NpcRules.position(ctx.state.player_fleet())
	var best: int = 1 << 30
	var nearest: int = fallback
	for identifier: int in ctx.data.ids(&"ports"):
		if (
			NationDomain.ordinal(ctx.data, identifier) >= NationDomain.REGULAR_PORTS
			or refused.has(identifier)
			or identifier == skip
		):
			continue
		var length: int = route_length(ctx, here, port_point(ctx, identifier))
		if length < best:
			best = length
			nearest = identifier
	return nearest


## 沿海路图的航程长度（相邻航路点曼哈顿距离之和）。
static func route_length(ctx: FlowContext, from: Vector2i, to: Vector2i) -> int:
	var graph: NpcGraph = ctx.data.npc_graph()
	var path: Array[int] = graph.route(graph.nearest(from), graph.nearest(to))
	var total: int = 0
	var previous: Vector2i = from
	for node: int in path:
		var point: Vector2i = graph.position(node)
		total += gap(ctx.data.world_map().width, point, previous)
		previous = point
	return total + gap(ctx.data.world_map().width, to, previous)


## 分段规划用的航程估计：海路图航程与放大后的直线距离取小者。
static func estimate(ctx: FlowContext, from: Vector2i, to: Vector2i) -> int:
	var direct: int = IntOps.div_trunc(
		gap(ctx.data.world_map().width, from, to) * DIRECT_FACTOR_NUM, DIRECT_FACTOR_DEN
	)
	return mini(route_length(ctx, from, to), direct)


## 东西向按接缝绕回后的横向差（地图宽 width，同 MoveRules 的 map.width 取模）。
static func wrapped_dx(width: int, dx: int) -> int:
	var half: int = IntOps.div_trunc(width, 2)
	if dx > half:
		return dx - width
	if dx < -half:
		return dx + width
	return dx


## 两点的曼哈顿距离（横向按接缝绕回）。
static func gap(width: int, a: Vector2i, b: Vector2i) -> int:
	return absi(wrapped_dx(width, a.x - b.x)) + absi(a.y - b.y)


static func known(ctx: FlowContext, port: int) -> bool:
	for location: PortLocation in ctx.state.port_locations:
		if location.id == port:
			return location.known
	return false


## 能缩短距离的方向里取“航速 × 缩短量”最大者：玩家转向时看航速面板（SpeedRules.actual_speed，
## 与 VoyageService.get_actual_speed 同一算式）挑顺风的一侧，逆风时不硬顶最低航速 2。
## 同分取缩短量大的，再同分取方向序号小的。
static func fastest_descent(
	ctx: FlowContext, field: SeaDistance, here: Vector2i, blocked: Array
) -> int:
	var gains: Dictionary = field.gains(here, blocked)
	if gains.is_empty():
		return -1
	var voyage: VoyageService = ctx.services.voyage as VoyageService
	var ships: Array[SailingShip] = voyage.project_ships(false)
	var control: VoyageControl = ctx.state.voyage
	var best: int = -1
	var best_score: int = -1
	var best_gain: int = 0
	for heading: int in gains:
		var speed: int = SpeedRules.actual_speed(
			ships, control.wind_speed, absi(control.wind_direction - heading)
		)
		var gain: int = gains[heading]
		var score: int = maxi(speed, 1) * gain
		if (
			score > best_score
			or (score == best_score and gain > best_gain)
			or (score == best_score and gain == best_gain and heading < best)
		):
			best = heading
			best_score = score
			best_gain = gain
	return best


static func remaining(ctx: FlowContext, field: SeaDistance, here: Vector2i, goal: Vector2i) -> int:
	var value: int = field.value(here)
	return value if value >= 0 else estimate(ctx, here, goal)


## 玩家主动开战（#326，SeaAttackRules）：目标在 5×5 内且白天时发海上指令 command 打开 MENU28；
## 在范围内但入夜（781）或已过 ATTACK_LATEST_TICK 就抛锚等次日上午（海战打到 tick 63 日落即以
## 结果 1 结束，BattleRoundFlow；傍晚开战来不及分胜负）；不在范围内返回空，由调用方继续驶近。
static func attack_action(ctx: FlowContext, fleet: Fleet) -> StringName:
	if attack_index(ctx.state, fleet) < 0:
		return &""
	var tick: int = ctx.state.calendar.tick
	if SeaAttackRules.daytime(ctx.state.calendar) and tick <= ATTACK_LATEST_TICK:
		return &"command"
	return &"" if ctx.state.voyage.anchored else &"stop"


## 目标舰队在攻击候选列表（15FF0 选目标菜单）中的序号；不在候选中为 -1。
static func attack_index(state: GameState, fleet: Fleet) -> int:
	return SeaAttackRules.candidates(state).find(fleet) if fleet != null else -1


## 主动开战两层菜单的作答：MENU28 选第 2 项“战斗”，选目标菜单选目标舰队的候选序号。
static func attack_choice(menu_id: StringName, state: GameState, fleet: Fleet) -> int:
	return 2 if menu_id == &"sea.menu28" else attack_index(state, fleet)


## 离主角最近（直线格距，东西绕回）的可攻击舰队槽：条件同 SeaAttackRules.candidates，不看距离；
## 没有时为 -1。
static func nearest_fleet(state: GameState, data: GameData) -> int:
	var hero: Fleet = state.player_fleet()
	var here: Vector2i = NpcRules.position(hero)
	var best: int = -1
	var best_gap: int = 1 << 30
	for fleet: Fleet in NpcRules.ordered(state):
		if (
			fleet == hero
			or not fleet.status_condition_0
			or fleet.status_condition_4
			or fleet.ships.is_empty()
			or fleet.admiral_id == state.player.hero_id
			or state.person(fleet.admiral_id) == null
		):
			continue
		var distance: int = gap(data.world_map().width, here, NpcRules.position(fleet))
		if distance < best_gap:
			best = fleet.slot
			best_gap = distance
	return best


## 主动开战时驶向的终点格：目标 5×5 攻击范围（SeaAttackRules.RADIUS）内的可通行格；
## 不攻击或范围内无可通行格时为空（按目标周围默认半径驶近）。
static func attack_seeds(ctx: FlowContext, goal: Vector2i, strike: bool) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if not strike:
		return result
	var map: WorldMapDef = ctx.data.world_map()
	var radius: int = SeaAttackRules.RADIUS
	for dy: int in range(-radius, radius + 1):
		for dx: int in range(-radius, radius + 1):
			# 1819C 不绕东西接缝：只取同侧格。
			var cell: Vector2i = goal + Vector2i(dx, dy)
			if (
				cell.x >= 0
				and cell.x < map.width
				and cell.y >= 0
				and cell.y < map.height
				and MoveRules.passable(map, cell)
			):
				result.append(cell)
	return result


## 是否已到目标身边、该抛锚等待：已进入距离场终点环（目标周围 SeaDistance.SEED_RADIUS 格的方框，
## 再近的格可能不可通行）；主动开战时，已在 5×5 攻击范围内（SeaAttackRules.in_range，不绕回）而目标
## 不在候选中（停在港内，10h 位）、或范围内没有可通行格时才等它出港。
static func beside(ctx: FlowContext, here: Vector2i, goal: Vector2i, strike: bool) -> bool:
	var radius: int = SeaAttackRules.RADIUS
	if strike and absi(here.x - goal.x) <= radius and absi(here.y - goal.y) <= radius:
		return true
	var dx: int = absi(wrapped_dx(ctx.data.world_map().width, here.x - goal.x))
	var near: bool = maxi(dx, absi(here.y - goal.y)) <= SeaDistance.SEED_RADIUS
	return near and (not strike or attack_seeds(ctx, goal, true).is_empty())


## 水先买（港务所补给格水在粮食前）：只买到与“剩余空舱全买粮食”后的粮食同等库存为止。出港天数取
## 水、粮食较小值（HarborRules.departure），两者每 10 份占 1 单位舱位；不限制时多余的水会逐次积压、挤占粮食舱位。
static func water_cap(ctx: FlowContext, uid: int, inventory: ShipInventory) -> int:
	if inventory == null:
		return 0
	var room: int = ctx.services.economy.free_space(uid) * HarborRules.unit(&"food")
	var surplus: int = room + inventory.food - inventory.water
	return maxi(0, IntOps.div_trunc(surplus, 2 * HarborRules.unit(&"water")))
