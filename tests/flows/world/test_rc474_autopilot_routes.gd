# 验收：无（RC-474：RC-398/RC-430 卡住检测把斜向慢行误判成卡住，里斯本→塞维利亚河口无故停船；影响面统计）
# 新开局（同 RC-443 构造）在真实世界地图上跑常用航线（只跑 run_auto_step，不推进日历、不跑遭遇与天气），风速取开局值、
# 风向取 8 个方位、海流取无流与流速 2 的两个方向，选港与精确停靠点两种选法；途中自动航行被清（停船）就记一次，像玩家一样重新点同一目标继续开。
# 真实可达的航线上不该有停船。需要真实内容：服务器 rgut 设 NEWKOUKAI2_DATA。
extends GutTest

## [出发港, 目的港, 说明]；港口号取原版港名表顺序（MAIN.EXE 432A8 起每项 0x16）。
const ROUTES: Array = [
	[0, 1, "里斯本→塞维利亚"],
	[1, 0, "塞维利亚→里斯本"],
	[0, 29, "里斯本→伦敦"],
	[0, 8, "里斯本→热那亚"],
	[8, 2, "热那亚→伊斯坦布尔"],
	[29, 33, "伦敦→阿姆斯特丹"],
	[1, 18, "塞维利亚→亚历山大"],
	[13, 16, "威尼斯→雅典"],
	[3, 10, "巴塞罗那→那不勒斯"],
]
const MAX_STEPS: int = 20000
const MAX_STOPS: int = 20
## 到港口坐标两格内即算到达（2×2 船停在港口旁海面）。
const ARRIVE: int = 2
## 开局存档无风时用的风速（中等风）。
const WIND_SPEED: int = 4
## 海流方向：-1 无流；5（西南，sail_joao 现场）与 1（东北）各一，流速取现场值 2。
const CURRENTS: Array[int] = [-1, 5, 1]
const CURRENT_SPEED: int = 2
## 海图视窗 23×23 内能点到的最远格距。
const CLICK_REACH: int = 22

var data: GameData
## 留住会话，免得跑航线时被回收。
var sessions: Array[GameSession] = []


func before_all() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if not directory.is_empty():
		data = GameData.load_from(directory)


func _context() -> FlowContext:
	# 同 RC-443 用例的开局构造：新开局第一位主角，补一条船、满员、满补给，让舰队能出海。
	var session: GameSession = GameSession.new(data, FacilityInteraction.new(), EventBus.new())
	session.adopt(GameState.new_game(data, 0))
	var hero_id: int = data.selectable_heroes()[0]["id"]
	session.ctx.state.player.hero_id = hero_id
	session.ctx.state.meta.hero = hero_id
	NewGameFlow.commit(session)
	var state: GameState = session.ctx.state
	if state.player_fleet().ships.is_empty():
		var uid: int = session.ctx.services.fleet.acquire_ship(4, &"rc474")
		ShipRules.inventory(state, uid).captain_id = hero_id
	for member: FleetShip in state.player_fleet().ships:
		member.activity = 1
		var hull: Ship = state.ship(member.ship_uid)
		if hull != null:
			member.crew = maxi(member.crew, hull.crew_capacity)
	for inventory: ShipInventory in state.inventories:
		inventory.food = 200
		inventory.water = 200
		inventory.sailing_crew_percent = 100
	state.world.loaded_port_id = -1
	state.world.charted_nodes.fill(true)
	sessions.append(session)
	return session.ctx


## 跑一条航线一种风向与海流：返回 [途中停船次数, 步数, 是否到达]；精确目标到不了（同 RC-286 启航前检查）返回到达 -1。
## exact 为假：同 AutoPilotFlow.auto_port（菜单“自动航行”选港），港口坐标、非精确目标，走航路图；
## exact 为真：同 AutoPilotFlow.destination 点到港口格，按 resolve 换成停靠点、精确目标（sail_joao 现场即此）。
func _sail(from: int, to: int, wind: int, current: int, exact: bool) -> Array[int]:
	var ctx: FlowContext = _context()
	var state: GameState = ctx.state
	var fleet: Fleet = state.player_fleet()
	var origin: PortDef = data.port(from)
	var port: PortDef = data.port(to)
	state.world.current_port_id = -1
	# 出港不重新摆放船（VoyageService.depart）：船停在进港时的海面格。取港口格旁最近的可通行格（2×2）作出发点。
	var start: Vector2i = _launch(Vector2i(origin.world_x, origin.world_y))
	fleet.world_x = start.x
	fleet.world_y = start.y
	fleet.fraction_x = 0
	fleet.fraction_y = 0
	state.voyage.wind_direction = wind
	if state.voyage.wind_speed <= 0:
		state.voyage.wind_speed = WIND_SPEED
	state.voyage.current_direction = maxi(current, 0)
	state.voyage.current_speed = CURRENT_SPEED if current >= 0 else 0
	var dock: Vector2i = Vector2i(port.world_x, port.world_y)
	var target: Vector2i = _dock(fleet, dock) if exact else dock
	# 点选只能点在 23×23 海图视窗里：停靠点离出发格超过 CLICK_REACH 就不是玩家能直接点出的选法，跳过。
	var reach: int = maxi(absi(target.x - start.x), absi(target.y - start.y))
	if exact and (reach > CLICK_REACH or not AutoPilotFlow.reachable(ctx, fleet, target)):
		return [0, 0, -1]
	AutoPilotRules.select_target(fleet, state.voyage, target, exact)
	var stops: int = 0
	var steps: int = 0
	while steps < MAX_STEPS and stops < MAX_STOPS:
		var cell: Vector2i = NpcRules.position(fleet)
		if (
			state.world.current_port_id == to
			or cell == target
			or maxi(absi(cell.x - dock.x), absi(cell.y - dock.y)) <= ARRIVE
		):
			return [stops, steps, 1]
		if not state.voyage.auto_navigation:
			stops += 1
			gut.p(
				(
					"RC474 停船 %d→%d 风 %d 流 %d 精确 %s 第 %d 步 %s"
					% [from, to, wind, current, exact, steps, NpcRules.position(fleet)]
				)
			)
			AutoPilotRules.select_target(fleet, state.voyage, target, exact)
		await ctx.services.voyage.run_auto_step(ctx)
		steps += 1
	return [stops, steps, 0]


## 港口格周围（由近到远、按行列序）第一个 2×2 可通行的海面格。
func _launch(port: Vector2i) -> Vector2i:
	var map: WorldMapDef = data.world_map()
	for radius: int in range(1, 6):
		for dy: int in range(-radius, radius + 1):
			for dx: int in range(-radius, radius + 1):
				if maxi(absi(dx), absi(dy)) != radius:
					continue
				var cell: Vector2i = port + Vector2i(dx, dy)
				if MoveRules.passable(map, cell):
					return cell
	return port


## 同 AutoPilotFlow.destination：点到港口格时按 resolve 换成停靠点。
func _dock(fleet: Fleet, point: Vector2i) -> Vector2i:
	var map: WorldMapDef = data.world_map()
	var tile: int = map.tile(point)
	if tile < 0x74 or tile > 0x7b:
		return point
	var copy: Fleet = Fleet.from_dict(fleet.to_dict())
	copy.target_x = point.x
	copy.target_y = point.y
	copy.exact_target = true
	copy.objective = 0
	return NpcRouteRules.resolve(
		copy, data.npc_graph(), map, NpcRules.window(NpcRules.position(fleet))
	)


func test_common_routes_never_stop() -> void:
	if data == null:
		pending("需要真实内容（NEWKOUKAI2_DATA）")
		return
	var total: int = 0
	var runs: int = 0
	for route: Array in ROUTES:
		var from: int = route[0]
		var to: int = route[1]
		for exact: bool in [false, true]:
			var stops: int = 0
			for current: int in CURRENTS:
				for wind: int in 8:
					var outcome: Array[int] = await _sail(from, to, wind, current, exact)
					if outcome[2] < 0:
						continue
					runs += 1
					stops += outcome[0]
					var label: String = "%s 精确 %s 流 %d 风 %d" % [route[2], exact, current, wind]
					if outcome[0] > 0 or outcome[2] != 1:
						gut.p("RC474 %s：停船 %d 次，%d 步" % [label, outcome[0], outcome[1]])
					assert_eq(outcome[2], 1, label + " 到达")
			gut.p("RC474 %s 精确 %s：停船 %d 次" % [route[2], exact, stops])
			total += stops
	gut.p("RC474 合计 %d 趟，停船 %d 次" % [runs, total])
	assert_eq(total, 0, "常用航线上不该无故停船")
