# 验收：无（RC27 第 02 批复测用构造存档，主导 12-08 同意；构造存档，非自然开局，非原版 oracle）
# 三份海上构造档，供 Codex 用 RC27 发布包读档直达要验的分支：
#   rc339：附近有海盗舰队在追若昂但还没接战，读档后可先设航点再出发，之后被拦截进海战。
#   rc334：一支西班牙国家舰队就在两格外追若昂，几个时刻内来袭；船上两格货物、现金带金块，验投降。
#   rc270：海盗舰队停在若昂旁边一格、不会自己来袭；葡萄牙海军停在另一侧作援军，验主动攻击带友军。
# 开局构造同 RC-443 用例：若昂新游戏，补一条 4 型船与满员补给，停在里斯本港外最近的海面。
# 由 tests/flows/world/test_rc27_probe_saves.gd 产出并自检，那份用例同时写出存档文件。
class_name RcProbeSaves
extends RefCounted

const LISBON: int = 0
## 08:00（每格 20 分钟）：白天可主动开战（15..59），也在遭遇门（18..53）里。
const MORNING_TICK: int = 24
const SHIP_TYPE: int = 4
const SPAIN: int = 1
const PORTUGAL: int = 0
## 海盗追击距离：远到读档后有时间设航点，近到几个时刻内追上。
const CHASE_DISTANCE: int = 4
const CHASE_SIDE: Vector2i = Vector2i(-1, 1)
## 国家舰队距离：两格，几个时刻内来袭。
const NATIONAL_DISTANCE: int = 2
## 投降验金块：1 金块 = 10000 金币，22823 显示为 2 金块 2,823 金币。
const SURRENDER_MONEY: int = 22823
## 投降验货物：至少两格货，每格最多 30。
const CARGO_SLOTS: int = 2
const CARGO_MAX: int = 30
## 有货的档把粮水压低，给货腾出载重。
const LIGHT_SUPPLY: int = 30


## 新开若昂并停在里斯本港外海面；返回会话（调用方再按种类摆舰队）。
static func base_session(data: GameData) -> GameSession:
	var session: GameSession = GameSession.new(data, FacilityInteraction.new(), EventBus.new())
	session.adopt(GameState.new_game(data, 0))
	var hero_id: int = data.selectable_heroes()[0]["id"]
	session.ctx.state.player.hero_id = hero_id
	session.ctx.state.meta.hero = hero_id
	NewGameFlow.commit(session)
	var state: GameState = session.ctx.state
	if state.player_fleet().ships.is_empty():
		var uid: int = session.ctx.services.fleet.acquire_ship(SHIP_TYPE, &"rc_probe")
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
	state.world.current_port_id = -1
	state.world.loaded_port_id = -1
	state.party.days_at_sea = 0
	state.calendar.tick = MORNING_TICK
	var port: PortDef = data.port(LISBON)
	var spot: Vector2i = nearest_sea(data.world_map(), Vector2i(port.world_x, port.world_y), [])
	state.player_fleet().world_x = spot.x
	state.player_fleet().world_y = spot.y
	state.player_fleet().heading = 8
	state.voyage.anchored = false
	return session


## 按种类摆好舰队并返回状态副本；摆不出来返回 {"error": 原因}。
static func build(data: GameData, kind: String) -> Dictionary:
	var session: GameSession = base_session(data)
	var state: GameState = session.ctx.state
	var hero_id: int = state.player.hero_id
	var player: Fleet = state.player_fleet()
	var origin: Vector2i = Vector2i(player.world_x, player.world_y)
	var map: WorldMapDef = data.world_map()
	var result: Dictionary = {}
	match kind:
		"rc339":
			var pirate: Fleet = pick(
				state, func(f: Fleet) -> bool: return BattleFleetRoles.reactive_pirate(f.slot)
			)
			if pirate == null:
				return {"error": "没有可用的海盗舰队"}
			# 放在西南（驶向外海、非洲方向的航线前方）：若昂开船比海盗快，从背后追不上。
			var cell: Vector2i = ring_sea(map, origin, CHASE_DISTANCE, [], CHASE_SIDE)
			if cell.x < 0:
				return {"error": "港外 %d 格内没有海面" % CHASE_DISTANCE}
			_chase(pirate, cell, origin, hero_id)
			result = {"enemy": pirate.uid}
		"rc334":
			var navy: Fleet = pick(
				state,
				func(f: Fleet) -> bool:
					return (
						BattleFleetRoles.nation(f.slot) == SPAIN
						and BattleFleetRoles.national(f.slot)
						and not BattleFleetRoles.pirate(f.slot)
					)
			)
			if navy == null:
				return {"error": "没有可用的西班牙舰队"}
			var cell: Vector2i = ring_sea(map, origin, NATIONAL_DISTANCE, [])
			if cell.x < 0:
				return {"error": "港外 %d 格内没有海面" % NATIONAL_DISTANCE}
			_chase(navy, cell, origin, hero_id)
			state.player.money = SURRENDER_MONEY
			var cargo: int = _load_cargo(state, data)
			if cargo <= 0:
				return {"error": "旗舰装不下两格货"}
			result = {"enemy": navy.uid, "cargo": cargo}
		"rc270":
			var pirate: Fleet = pick(
				state, func(f: Fleet) -> bool: return BattleFleetRoles.reactive_pirate(f.slot)
			)
			var ally: Fleet = pick(
				state,
				func(f: Fleet) -> bool:
					return (
						BattleFleetRoles.nation(f.slot) == PORTUGAL
						and BattleFleetRoles.support_candidate(f.slot)
					)
			)
			if pirate == null or ally == null:
				return {"error": "没有可用的海盗或葡萄牙援军舰队"}
			var enemy_cell: Vector2i = ring_sea(map, origin, 1, [])
			var ally_cell: Vector2i = ring_sea(map, origin, 1, [enemy_cell])
			if enemy_cell.x < 0 or ally_cell.x < 0:
				return {"error": "若昂旁边没有两格海面"}
			_park(pirate, enemy_cell, data.port(pirate.home_port_id))
			# 停住的海盗用巡逻任务：近处同格才来袭（NpcRules.encounter_target 模式 4），相邻不来袭。
			pirate.objective = 4
			pirate.objective_argument = pirate.home_port_id
			_park(ally, ally_cell, data.port(ally.home_port_id))
			result = {"enemy": pirate.uid, "ally": ally.uid}
		_:
			return {"error": "未知种类 %s" % kind}
	result["state"] = GameState.from_dict(state.to_dict())
	result["player"] = origin
	return result


## 按舰队序取第一支满足条件、活动且有提督（提督挂在舰队上）的原版舰队。
static func pick(state: GameState, accept: Callable) -> Fleet:
	for fleet: Fleet in NpcRules.ordered(state):
		if fleet == state.player_fleet() or not BattleFleetRoles.original(fleet.slot):
			continue
		if not fleet.status_condition_0 or not accept.call(fleet):
			continue
		var captain: Person = state.person(fleet.admiral_id)
		if captain == null or captain.fleet_link != Person.FleetLink.FLEET:
			continue
		if state.fleet(captain.fleet_uid) != fleet:
			continue
		return fleet
	return null


## 追击若昂：模式 5、目标为主角（同 NpcReactionRules.pursuit 刷新写法），出海不停港。
static func _chase(fleet: Fleet, cell: Vector2i, player: Vector2i, hero_id: int) -> void:
	_place(fleet, cell)
	fleet.objective = 5
	fleet.objective_argument = hero_id
	NpcMissionRules.set_destination(fleet, player)
	fleet.exact_target = true
	fleet.reset_step = false
	# rank 0 的若昂只会被带 bit40 的舰队来袭（EncounterFlow），同 slot_06 构造海战的做法；
	# 新开局的海盗舰队也没有这一位，不置位追到同格会直接回港。
	# 代价（RC-481，12-08 判非缺陷）：原版规则下带这一位的舰队在投降或海战之后不回港、继续追，
	# 玩家停在原地下一时刻会再次被袭；这是构造档的现象，不是缺陷，D:\nk2-rc\saves\rc27-02\说明.md 已写明。
	fleet.status_condition_6 = true


## 停住：目的地设回母港（不等于当前位置，免得抵达进港），再置停船位。
static func _park(fleet: Fleet, cell: Vector2i, home: PortDef) -> void:
	_place(fleet, cell)
	if home != null:
		NpcMissionRules.set_destination(fleet, Vector2i(home.world_x, home.world_y))
	fleet.status_condition_5 = true


static func _place(fleet: Fleet, cell: Vector2i) -> void:
	fleet.world_x = cell.x
	fleet.world_y = cell.y
	fleet.fraction_x = 0
	fleet.fraction_y = 0
	fleet.status_condition_4 = false
	fleet.port_wait_days = 0
	fleet.heading = 8


## 旗舰前两格空货位各装同样多的货（不超载），返回每格数量；装不下返回 0。
static func _load_cargo(state: GameState, data: GameData) -> int:
	var fleet: Fleet = state.player_fleet()
	var flagship: FleetShip = null
	for desc: FleetShip in fleet.ships:
		if desc.slot == 0:
			flagship = desc
	if flagship == null:
		return 0
	var inventory: ShipInventory = ShipRules.inventory(state, flagship.ship_uid)
	var ship: Ship = state.ship(flagship.ship_uid)
	var weight: int = data.gun_cargo_weight(flagship.cannon_type)
	if inventory == null or ship == null or weight < 0:
		return 0
	if inventory.cargo_goods_ids.size() < CARGO_SLOTS:
		return 0
	inventory.food = LIGHT_SUPPLY
	inventory.water = LIGHT_SUPPLY
	var goods: Array[int] = []
	for identifier: int in 64:
		if goods.size() >= CARGO_SLOTS:
			break
		if data.has_id(&"goods", identifier):
			goods.append(identifier)
	if goods.size() < CARGO_SLOTS:
		return 0
	for amount: int in range(CARGO_MAX, 1, -1):
		for index: int in CARGO_SLOTS:
			inventory.cargo_goods_ids[index] = goods[index]
			inventory.cargo_amounts[index] = amount
		var load: int = ShipLoadRules.calculate(inventory, flagship, weight)
		if load <= ship.cargo_capacity:
			inventory.load_cache = load
			return amount
	for index: int in CARGO_SLOTS:
		inventory.cargo_goods_ids[index] = -1
		inventory.cargo_amounts[index] = 0
	return 0


## 离 center 最近的可通行格（11×11 内），同 RC-443 用例。
static func nearest_sea(map: WorldMapDef, center: Vector2i, avoid: Array[Vector2i]) -> Vector2i:
	var best: Vector2i = Vector2i(-1, -1)
	for y: int in 11:
		for x: int in 11:
			var cell: Vector2i = center - Vector2i(5, 5) + Vector2i(x, y)
			if cell in avoid or not MoveRules.passable(map, cell):
				continue
			if best.x < 0 or cell.distance_squared_to(center) < best.distance_squared_to(center):
				best = cell
	return best


## 与 center 横纵距最大值恰为 distance 的可通行格；给了 side 时先取最靠 side 方向的，
## 其余按最西、再最北（外海一侧，结果固定）。
static func ring_sea(
	map: WorldMapDef,
	center: Vector2i,
	distance: int,
	avoid: Array[Vector2i],
	side: Vector2i = Vector2i.ZERO
) -> Vector2i:
	var best: Vector2i = Vector2i(-1, -1)
	for dy: int in range(-distance, distance + 1):
		for dx: int in range(-distance, distance + 1):
			if maxi(absi(dx), absi(dy)) != distance:
				continue
			var cell: Vector2i = center + Vector2i(dx, dy)
			if cell in avoid or not MoveRules.passable(map, cell):
				continue
			if best.x < 0:
				best = cell
				continue
			var lean: int = (dx - best.x + center.x) * side.x + (dy - best.y + center.y) * side.y
			if (
				lean > 0
				or (lean == 0 and (cell.x < best.x or (cell.x == best.x and cell.y < best.y)))
			):
				best = cell
	return best
