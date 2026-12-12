# 验收：无（RC30 复测用构造存档，主导 12-09 派；构造存档，非自然开局，非原版 oracle）
# 四份港外档，供 Codex 用 RC30 发布包读档后专测 #1837 进港耗时（每港 20 次）：
#   长崎 99、河内 96、果阿 85、棉兰老 108。若昂停在该港的靠港格（港口格 + ArrivalRules.PORT_NEIGHBORS 之一）上，
#   港口已标为已知，读档后一个“靠港”指令即进港；近窗（NpcRules.window）内没有别的舰队，没有异常天气，粮水各 200。
# 一份单挑档 duel_pirate，供 Codex 验 RC-096 对手垫步（正式单挑，不经“敌船人多转白兵战”）：
#   若昂停在里斯本港外，旁边一格停一支海盗舰队（同 rc270 停法，不会自己来袭），不放援军。海盗国籍 6，
#   单挑对手按“海盗”原型出场（content/hd2d/scenes/duel.json 的 pirate_nations），#1840 已有该原型的垫步。
#   玩家单挑门 DuelRules.player_gate：我方船员 + R(运气) >= 敌方船员，R 取 0..运气-1 不为负；
#   敌旗舰船员压到我方旗舰船员的一半以下，留足海战途中伤亡的余量，单挑卡答“是”必过、不弹 771。
#   存档恢复点只有 port/sea/city/ending_choice，存不到海战中，所以读档后要手动走几步海战（见说明）。
# 开局构造同 RcProbeSaves.base_session：若昂新游戏，补满员与补给，再挪到目标港外。
# 由 tests/flows/world/test_rc30_probe_saves.gd 产出并自检，那份用例同时写出存档文件。
class_name Rc30ProbeSaves
extends RefCounted

const PORTS: Dictionary[String, int] = {
	"port99_nagasaki": 99, "port96_hanoi": 96, "port85_goa": 85, "port108_mindanao": 108
}
const DUEL: String = "duel_pirate"
## 海盗国籍（duel.json pirate_nations）。
const PIRATE_NATION: int = 6
## 敌旗舰船员不超过我方旗舰船员的这个比例（百分比）。
const ENEMY_CREW_PERCENT: int = 50
## 若昂换的船型：9 号（与敌旗舰同型，船员上限 100，工业 ≥600 的船厂可造），不装炮。
const DUEL_SHIP_TYPE: int = 9
## 单挑档旗舰的食物、淡水（内部量）：100 人每天各耗 101，约 20 天；两项共占货舱 420，9 号船货舱 450。
const DUEL_SUPPLY_UNITS: int = 2100
## 港口格的地图块（ArrivalRules.port_at 只认这两种）。
const PORT_TILES: Array[int] = [0x74, 0x78]
## 香油效果天数（游戏里用香油得 10～15 天）：有效期内天气准入不出暴风雨（WeatherRules.admit_kind）。
const BALM_DAYS: int = 15
## 港外档每条在役船的食物、淡水（内部量，顶栏显示十分之一）：15 名水手每天各耗 16，约 25 天。
const SUPPLY_UNITS: int = 400


## 摆好港外档或单挑档并返回状态副本；摆不出来返回 {"error": 原因}。
static func build(data: GameData, kind: String) -> Dictionary:
	if kind == DUEL:
		return build_duel(data)
	if not PORTS.has(kind):
		return {"error": "未知种类 %s" % kind}
	var port_id: int = PORTS[kind]
	var port: PortDef = data.port(port_id)
	if port == null:
		return {"error": "没有 %d 号港" % port_id}
	var map: WorldMapDef = data.world_map()
	var port_cell: Vector2i = Vector2i(port.world_x, port.world_y)
	if map.tile(port_cell) not in PORT_TILES:
		return {"error": "%d 号港的港口格不是港口地图块" % port_id}
	var spot: Vector2i = arrival_cell(map, port_cell)
	if spot.x < 0:
		return {"error": "%d 号港四周没有可通行的靠港格" % port_id}
	var session: GameSession = RcProbeSaves.base_session(data)
	var state: GameState = session.ctx.state
	fix_crew_split(state)
	stock_supplies(state)
	var player: Fleet = state.player_fleet()
	player.world_x = spot.x
	player.world_y = spot.y
	player.fraction_x = 0
	player.fraction_y = 0
	player.heading = 8
	state.voyage.anchored = true
	calm_weather(state)
	# 海上视窗原点（saved_sea_x/y）随船位重算，否则读档后画面还对着原来的里斯本。
	(session.ctx.services.world as WorldService).initialize_sea_view()
	var location: PortLocation = NationDomain.location(state, port_id)
	if location == null:
		return {"error": "%d 号港没有港口位置记录" % port_id}
	location.known = true
	var moved: Array[int] = clear_window(state, data, spot)
	var nearby: Array[int] = fleets_near(state, spot)
	if not nearby.is_empty():
		return {"error": "%d 号港外近窗内仍有舰队 %s" % [port_id, nearby]}
	return {
		"state": GameState.from_dict(state.to_dict()),
		"moved": moved,
		"port": port_id,
		"spot": spot,
		"port_cell": port_cell
	}


## 港口格周围第一个可通行的靠港格（站在这格上 port_call 能看到该港），按 PORT_NEIGHBORS 次序，结果固定。
## 在役船的食物、淡水各补到 SUPPLY_UNITS（港外档要够 20 天以上）。
static func stock_supplies(state: GameState) -> void:
	for desc: FleetShip in SupplyRules.active(state):
		var inventory: ShipInventory = ShipRules.inventory(state, desc.ship_uid)
		inventory.food = maxi(inventory.food, SUPPLY_UNITS)
		inventory.water = maxi(inventory.water, SUPPLY_UNITS)


## 清掉异常天气并给香油效果：读档后第一天的天气准入不会立刻起暴风雨。
static func calm_weather(state: GameState) -> void:
	state.voyage.anomaly = 0
	state.voyage.announcement_pending = false
	state.voyage.announced = false
	state.voyage.balm_days = BALM_DAYS


static func arrival_cell(map: WorldMapDef, port_cell: Vector2i) -> Vector2i:
	for offset: Vector2i in ArrivalRules.PORT_NEIGHBORS:
		var cell: Vector2i = port_cell - offset
		if MoveRules.passable(map, cell):
			return cell
	return Vector2i(-1, -1)


## RcProbeSaves.base_session 把航海水手比例设成 100，与原有的战斗比例相加超过 100，HarborRules.sailing_crew
## 算成 0（出港判“没有水手”、补给天数 0）。这里改成 100 减战斗比例，三项比例和为 100。
static func fix_crew_split(state: GameState) -> void:
	for inventory: ShipInventory in state.inventories:
		inventory.sailing_crew_percent = 100 - clampi(inventory.secondary_crew_percent, 0, 100)


## 近窗内（不在港的）别的舰队送回各自母港停泊（同 NpcPortFlow.arrival 的到港写法，等待取上限 15 天），
## 读档后不会在港外撞上；返回挪动过的舰队 uid。母港本身也在近窗内的不挪（照实留给 fleets_near 报出）。
static func clear_window(state: GameState, data: GameData, cell: Vector2i) -> Array[int]:
	var area: Rect2i = NpcRules.window(cell)
	var moved: Array[int] = []
	for uid: int in fleets_near(state, cell):
		var fleet: Fleet = state.fleet(uid)
		var home: PortDef = data.port(fleet.home_port_id)
		if home == null or area.has_point(Vector2i(home.world_x, home.world_y)):
			continue
		fleet.world_x = home.world_x
		fleet.world_y = home.world_y
		fleet.fraction_x = 0
		fleet.fraction_y = 0
		fleet.objective_argument = fleet.home_port_id
		fleet.status_condition_4 = true
		fleet.status_condition_5 = true
		fleet.port_wait_days = 15
		moved.append(uid)
	return moved


## 玩家近窗（NpcRules.window）内的其他舰队 uid。
static func fleets_near(state: GameState, cell: Vector2i) -> Array[int]:
	var area: Rect2i = NpcRules.window(cell)
	var found: Array[int] = []
	for fleet: Fleet in state.fleets:
		if fleet == state.player_fleet():
			continue
		if area.has_point(Vector2i(fleet.world_x, fleet.world_y)):
			found.append(fleet.uid)
	return found


## 单挑档：里斯本港外，旁边一格停海盗舰队（不来袭），敌旗舰船员压到我方旗舰的一半。
static func build_duel(data: GameData) -> Dictionary:
	var session: GameSession = RcProbeSaves.base_session(data)
	var state: GameState = session.ctx.state
	fix_crew_split(state)
	var player: Fleet = state.player_fleet()
	var origin: Vector2i = Vector2i(player.world_x, player.world_y)
	calm_weather(state)
	var pirate: Fleet = RcProbeSaves.pick(
		state, func(f: Fleet) -> bool: return BattleFleetRoles.reactive_pirate(f.slot)
	)
	if pirate == null:
		return {"error": "没有可用的海盗舰队"}
	var admiral: Person = state.person(pirate.admiral_id)
	if admiral == null or admiral.nation_id != PIRATE_NATION:
		return {"error": "海盗提督国籍不是 %d" % PIRATE_NATION}
	var cell: Vector2i = RcProbeSaves.ring_sea(data.world_map(), origin, 1, [])
	if cell.x < 0:
		return {"error": "若昂旁边没有海面"}
	RcProbeSaves._park(pirate, cell, data.port(pirate.home_port_id))
	# 停住的海盗用巡逻任务：近处同格才来袭（NpcRules.encounter_target 模式 4），相邻不来袭。
	pirate.objective = 4
	pirate.objective_argument = pirate.home_port_id
	var own: FleetShip = flagship(player)
	var foe: FleetShip = flagship(pirate)
	if own == null or foe == null:
		return {"error": "找不到旗舰"}
	own = upgrade_flagship(state, data)
	if own == null:
		return {"error": "若昂换船失败"}
	# 敌旗舰船员 = 我方一半：远高于撤退线（船舱 40%，AiRules.morale），又保证我方 ≥ 敌方 ×2。
	var before: int = foe.crew
	foe.crew = mini(foe.crew, IntOps.div_trunc(own.crew * ENEMY_CREW_PERCENT, 100))
	var removed: Array[int] = remove_escorts(pirate)
	return {
		"state": GameState.from_dict(state.to_dict()),
		"enemy": pirate.uid,
		"player": origin,
		"enemy_cell": cell,
		"crew": own.crew,
		"enemy_crew": foe.crew,
		"enemy_crew_before": before,
		"removed": removed
	}


## 测试档：若昂旗舰按换购写法（ShipRules.acquire_at 覆盖槽 0）换成 DUEL_SHIP_TYPE，满员、不装炮，
## 仍由若昂当船长，粮水补到约 20 天，船员分配沿用旧船。返回新旗舰；失败返回 null。
static func upgrade_flagship(state: GameState, data: GameData) -> FleetShip:
	var old: FleetShip = flagship(state.player_fleet())
	var cargo: ShipInventory = ShipRules.inventory(state, old.ship_uid) if old != null else null
	if cargo == null:
		return null
	var kept: ShipInventory = ShipInventory.from_dict(cargo.to_dict())
	var uid: int = ShipRules.acquire_at(state, data, DUEL_SHIP_TYPE, 0, true)
	if uid < 0 or not ShipSlotRules.assign_captain(state, state.player.hero_id, uid):
		return null
	var desc: FleetShip = ShipRules.descriptor(state, uid)
	var fresh: ShipInventory = ShipRules.inventory(state, uid)
	desc.crew = state.ship(uid).crew_capacity
	desc.cannons = 0
	desc.cannon_type = 0
	fresh.food = maxi(kept.food, DUEL_SUPPLY_UNITS)
	fresh.water = maxi(kept.water, DUEL_SUPPLY_UNITS)
	fresh.secondary_crew_percent = kept.secondary_crew_percent
	fresh.sailing_crew_percent = kept.sailing_crew_percent
	return desc


## 测试档：护卫船按海战击沉的写回方式（AttackFlow._finish → persist(target, 0)：耐久 0、活动 0）清掉，
## 只留旗舰；海战初始化只摆活动为 1 的船（BattleInitializer）。返回清掉的船 uid。
static func remove_escorts(fleet: Fleet) -> Array[int]:
	var removed: Array[int] = []
	for desc: FleetShip in fleet.ships:
		if desc.slot == 0 or desc.activity != 1:
			continue
		desc.crew = 0
		desc.durability = 0
		desc.activity = 0
		removed.append(desc.ship_uid)
	return removed


## 舰队里活动中的船（activity 1）的槽号。
static func active_slots(fleet: Fleet) -> Array[int]:
	var slots: Array[int] = []
	for desc: FleetShip in fleet.ships:
		if desc.activity == 1:
			slots.append(desc.slot)
	return slots


## 舰队里槽 0 的船（旗舰）。
static func flagship(fleet: Fleet) -> FleetShip:
	for desc: FleetShip in fleet.ships:
		if desc.slot == 0:
			return desc
	return null
