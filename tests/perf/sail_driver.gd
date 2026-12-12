# 验收：无（帧率夹具的开船驱动，非业务验收；RC-367：原夹具的海上场景船一直停着，漏测了开船掉帧）
# 开局主角没有船，直接放到海上航速为 -1、船不会走；这里配船、船员、水粮并起锚，每 STEP_USEC 走一步。
# 夹具必须核对 moved_cells()：船没走的数据不算海上数据。
class_name PerfSailDriver
extends RefCounted

## 与游戏海上每 tick 0.2 秒同速。
const STEP_USEC: int = 200000
## 里斯本外海向西（MoveRules.VECTORS 下标）。
const WEST: int = 6
## 起点要求的直线海面长度与搜索半径（格）。
const RUN_CELLS: int = 24
const SEARCH_CELLS: int = 40

var _session: GameSession
var _heading: int = WEST
var _next: int = 0
var _last_cell: Vector2i
var _moved: int = 0
var _steps: int = 0
var _blocked: int = 0


## 配船并起锚。风向取与航向同向，风力固定，免得航速随机。
func setup(session: GameSession) -> void:
	_session = session
	var state: GameState = session.ctx.state
	var fleet: FleetService = session.ctx.services.fleet
	var sailing: bool = false
	for desc: FleetShip in state.player_fleet().ships:
		sailing = sailing or desc.activity == 1
	if not sailing:
		var type_id: int = session.ctx.data.table(&"ship_types")[0]["id"]
		var uid: int = fleet.acquire_ship_at(type_id, 0)
		var inventory: ShipInventory = ShipRules.inventory(state, uid)
		# 没走新游戏提交流程的开局状态里 hero_id 可能还没填，取第一位可选主角当船长。
		var hero: Dictionary = session.ctx.data.selectable_heroes()[0]
		inventory.captain_id = hero["id"]
		inventory.water = 20
		inventory.food = 20
		var ship: Ship = state.ship(uid)
		fleet.descriptor(uid).crew = ship.crew_capacity
	state.voyage.anchored = false
	state.voyage.auto_navigation = false
	state.voyage.wind_speed = 5
	state.voyage.current_speed = 0
	_place()
	# 取最快的风向，航速由船决定、每次一样。
	var best: int = -1
	var best_wind: int = 0
	for wind: int in 8:
		state.voyage.wind_direction = wind
		if speed() > best:
			best = speed()
			best_wind = wind
	state.voyage.wind_direction = best_wind
	_moved = 0
	_last_cell = _cell()


## 从当前格往外找一格：某个方向能连走 RUN_CELLS 格的海面，船放在那里（港格四面常被陆地围住）。
func _place() -> void:
	var map: WorldMapDef = _session.ctx.data.world_map()
	var start: Vector2i = _cell()
	for radius: int in SEARCH_CELLS:
		for y: int in range(-radius, radius + 1):
			for x: int in range(-radius, radius + 1):
				if maxi(absi(x), absi(y)) != radius:
					continue
				var cell: Vector2i = start + Vector2i(x, y)
				var direction: int = _open_direction(map, cell)
				if direction >= 0:
					var fleet: Fleet = _session.ctx.state.player_fleet()
					fleet.world_x = cell.x
					fleet.world_y = cell.y
					_heading = direction
					return


## 能连走 RUN_CELLS 格的方向（先试西、其后顺时针）；没有为 -1。
func _open_direction(map: WorldMapDef, cell: Vector2i) -> int:
	for turn: int in 8:
		var direction: int = (WEST + turn) % 8
		var open: bool = true
		for step: int in RUN_CELLS + 1:
			if not MoveRules.passable(map, cell + MoveRules.VECTORS[direction] * step):
				open = false
				break
		if open:
			return direction
	return -1


## 每帧调用；到点走一步，前方走不通就换下一个方向。
func tick(now: int) -> void:
	if now < _next:
		return
	_next = now + STEP_USEC
	_steps += 1
	_session.ctx.state.player_fleet().heading = _heading
	var voyage: VoyageService = _session.ctx.services.voyage
	if not voyage.move():
		_blocked += 1
		_heading = (_heading + 1) % 8
	var cell: Vector2i = _cell()
	var world: WorldService = _session.ctx.services.world
	if world.sea_origin.x >= 0:
		world.update_sea_view()
	if cell != _last_cell:
		_moved += 1
		_last_cell = cell


## 当前航速；-1 是没有可用的船。
func speed() -> int:
	_session.ctx.state.player_fleet().heading = _heading
	var voyage: VoyageService = _session.ctx.services.voyage
	return voyage.get_actual_speed()


func steps() -> int:
	return _steps


## 走不通、换方向的次数。
func blocked() -> int:
	return _blocked


## 测量期间换过几次所在格。
func moved_cells() -> int:
	return _moved


func _cell() -> Vector2i:
	var fleet: Fleet = _session.ctx.state.player_fleet()
	return Vector2i(fleet.world_x, fleet.world_y)
