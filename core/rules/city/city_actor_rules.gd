# 中文MAIN DD3B..DE53初态、B469..B6C6逐步更新；原版MAIN随机BD88。
class_name CityActorRules
extends RefCounted
const PAIRS: Array[int] = [0, 1, 2, 4]
## 中文1fea:BBB8..BBC7：每帧F1计时CA4 bit01置位为8、清位为4个单位；新游戏置位，设置菜单隐藏该项。
const IDLE_FRAME_UNITS: int = 8
## FMDRV把PIT分频改为1000h（291.3Hz），F1计时每tick加35h、进位减1：一单位约16.58毫秒（60.3Hz）。
## 8×4096×256×1000/(1193182×53)=132.6，取整132；这是帧长下限，原版绘制慢于此时按绘制耗时。
const IDLE_FRAME_MSEC: int = 132
## 视图实际发空闲帧的间隔（DEC-MODERNIZE-CITY-IDLE，RC-162，主导 2026-11-01 定）：原版 132 毫秒一帧时路人平均
## 0.4 秒走一格，画面按散步速度（Hd2dCityStroll.CELL_S 0.45 秒一格）跟不上；放慢到 250 毫秒，路人平均 0.75 秒
## 走一格，走走停停照旧。每帧的规则与随机取用顺序不变，只是站着时一秒内的帧数变少。
const IDLE_FRAME_MODERN_MSEC: int = 250
## 建筑门前路人禁入半径（切比雪夫，格；DEC-MODERNIZE，用户 2026-12-15 反馈第 2 批选 2-B）。
const DOOR_KEEP_OUT_RADIUS: int = 2
const DOOR_CLEAR_BFS_LIMIT: int = 256


static func door(map: CityMapDef, id: int) -> Vector2i:
	for entry: Dictionary in map.doors:
		if entry["building_id"] == id:
			var x: int = entry["x"]
			var y: int = entry["y"]
			return Vector2i(x, y)
	return Vector2i(255, 255)


static func initial_actors(map: CityMapDef, special: bool = false) -> Array[CityActor]:
	var actors: Array[CityActor] = []
	for slot: int in 8:
		var actor: CityActor = CityActor.new()
		actor.slot = slot
		var pair: Vector2i = door(map, PAIRS[slot & 3])
		if slot < 4:
			actor.position = (
				pair if slot == 2 else Vector2i(IntOps.u8(pair.x - 2), IntOps.u8(pair.y + 1))
			)
			actor.frame = walking_frame(slot, 2, actor.position)
		else:
			actor.type = slot - 4
			actor.position = (
				Vector2i(255, 255)
				if slot == 6
				else Vector2i(IntOps.u8(pair.x + 2), IntOps.u8(pair.y + 1))
			)
			actor.frame = 16 + 2 * actor.type
		actors.append(actor)
	if special:
		var harbor: Vector2i = door(map, 3)
		for slot: int in range(4, 7):
			actors[slot].type = 2
			var offset: Vector2i = [Vector2i(-2, 2), Vector2i(0, 3), Vector2i(2, 2)][slot - 4]
			actors[slot].position = Vector2i(
				IntOps.u8(harbor.x + offset.x), IntOps.u8(harbor.y + offset.y)
			)
			actors[slot].frame = 20
	return actors


## 中文2FD9:8993 港务所入口夜间段：敌港守卫撤回各建筑门边（同 1000:8B3B 常规布置的
## 4..7 号：门右 2 格下 1 格，6 号隐藏），撤掉 hostile_at_harbor 布在港务所门口的三名守卫。
static func withdraw_harbor_guards(map: CityMapDef, actors: Array[CityActor]) -> void:
	var regular: Array[CityActor] = initial_actors(map, false)
	for slot: int in range(4, 8):
		if slot >= actors.size():
			return
		actors[slot].type = regular[slot].type
		actors[slot].position = regular[slot].position
		actors[slot].frame = regular[slot].frame


static func daylight(tick: int) -> bool:
	return tick >= 12 and tick < 60  # 中文B35D..B371。


static func hostile_at_harbor(
	map: CityMapDef,
	position: Vector2i,
	tick: int,
	port_nation: int,
	person_nation: int,
	relations: Array[bool]
) -> bool:
	# 中文DDC2..DE19：当前港国与当前人物国；本批玩家入口传hero.nation_id。
	return (
		daylight(tick)
		and (port_nation >= 0 and port_nation < NationDomain.KINGDOMS)
		and person_nation >= 0
		and person_nation < relations.size()
		and relations[person_nation]
		and position == door(map, 3) + Vector2i.DOWN
	)


static func walking_frame(slot: int, direction: int, position: Vector2i) -> int:
	return 2 * ((slot & 1) * 4 + direction) + (1 if (position.x + position.y) % 2 == 0 else 0)


static func visible(state: CityWalkState, point: Vector2i) -> bool:
	var relative: Vector2i = point - state.camera
	return relative.x >= 0 and relative.y >= 0 and relative.x <= 22 and relative.y <= 22


static func occupied(state: CityWalkState, point: Vector2i, excluded: int = -1) -> int:
	var actor: CityActor = occupant(state, point, excluded)
	return actor.selector() if actor != null else 0


## 有效建筑门判定（不依赖表现层）：在地图内含两脚行、非 (0,0) 占位、且与首匹配一致。
static func _is_valid_door(map: CityMapDef, cell: Vector2i, building: int) -> bool:
	if cell.x < 0 or cell.y < 0 or cell.x + 1 >= map.width or cell.y + 1 >= map.height:
		return false
	if cell == Vector2i.ZERO:
		return false
	return CityMapRules.door_at(map, cell) == building


## cell 到最近有效建筑门的切比雪夫距离（格）；地图没有有效门时返回 999。
static func nearest_door_distance(map: CityMapDef, cell: Vector2i) -> int:
	var best: int = 999
	for entry: Dictionary in map.doors:
		var x: int = entry["x"]
		var y: int = entry["y"]
		var building: int = entry["building_id"]
		var door_cell: Vector2i = Vector2i(x, y)
		if not _is_valid_door(map, door_cell, building):
			continue
		var dist: int = maxi(absi(cell.x - x), absi(cell.y - y))
		if dist < best:
			best = dist
	return best


## 进城开局把落在建筑门前 DOOR_KEEP_OUT_RADIUS 格内的漫步路人（0..3 号）挪到最近的可走空地，
## 不改原版 initial_actors 坐标表，也不动站位人物（4..7 号）和补给港 (0,0) 占位路人；零随机。
static func clear_door_zones(
	map: CityMapDef, actors: Array[CityActor], hero: Vector2i = Vector2i(-1, -1)
) -> void:
	for actor: CityActor in actors:
		if actor.slot >= 4:
			continue
		var pos: Vector2i = actor.position
		if pos.x < 0 or pos.y < 0 or pos.x >= 94 or pos.y >= 94:
			continue
		var anchor: Vector2i = door(map, PAIRS[actor.slot & 3])
		if anchor == Vector2i.ZERO and maxi(pos.x, pos.y) <= 3:
			continue
		if nearest_door_distance(map, pos) > DOOR_KEEP_OUT_RADIUS:
			continue
		var moved: Vector2i = _nearest_clear_cell(map, actors, actor.slot, pos, hero)
		if moved != pos:
			actor.position = moved
			actor.frame = walking_frame(actor.slot, 2, moved)


## 城内读档恢复主角站位或转昼避让：仅把与主角同格的 0..3 号漫步路人确定性挪到最近的可走非门区空地；
## 若其原版初态本就落在门区内，则从原版锚点起搜以与 clear_door_zones 保持落点一致；不动 4..7 号、零随机。
static func clear_hero_overlap(map: CityMapDef, actors: Array[CityActor], hero: Vector2i) -> void:
	for actor: CityActor in actors:
		if actor.slot >= 4 or actor.position != hero:
			continue
		var anchor: Vector2i = door(map, PAIRS[actor.slot & 3])
		if anchor == Vector2i.ZERO and maxi(actor.position.x, actor.position.y) <= 3:
			continue
		var base: Vector2i = (
			anchor
			if actor.slot == 2
			else Vector2i(IntOps.u8(anchor.x - 2), IntOps.u8(anchor.y + 1))
		)
		var origin: Vector2i = (
			base
			if (
				base.x >= 0
				and base.y >= 0
				and base.x < 94
				and base.y < 94
				and nearest_door_distance(map, base) <= DOOR_KEEP_OUT_RADIUS
			)
			else actor.position
		)
		var moved: Vector2i = _nearest_clear_cell(map, actors, actor.slot, origin, hero)
		if moved == origin and origin != actor.position:
			moved = _nearest_clear_cell(map, actors, actor.slot, actor.position, hero)
		if moved != origin and moved != actor.position:
			actor.position = moved
			actor.frame = walking_frame(actor.slot, 2, moved)


static func _nearest_clear_cell(
	map: CityMapDef, actors: Array[CityActor], slot: int, origin: Vector2i, hero: Vector2i
) -> Vector2i:
	var dirs: Array[Vector2i] = [Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP]
	var queue: Array[Vector2i] = [origin]
	var seen: Dictionary[Vector2i, bool] = {origin: true}
	var head: int = 0
	while head < queue.size() and seen.size() <= DOOR_CLEAR_BFS_LIMIT:
		var current: Vector2i = queue[head]
		head += 1
		var current_open: bool = not CityMapRules.is_blocked(map, current)
		if (
			current != origin
			and current != hero
			and current_open
			and nearest_door_distance(map, current) > DOOR_KEEP_OUT_RADIUS
			and not _taken_by_other(actors, slot, current)
		):
			return current
		for delta: Vector2i in dirs:
			var next: Vector2i = current + delta
			if seen.has(next) or next.x < 0 or next.y < 0 or next.x >= 94 or next.y >= 94:
				continue
			if current_open and CityMapRules.is_blocked(map, next):
				continue
			seen[next] = true
			queue.append(next)
	return origin


static func _taken_by_other(actors: Array[CityActor], slot: int, cell: Vector2i) -> bool:
	for other: CityActor in actors:
		if other.slot != slot and other.position == cell:
			return true
	return false


## 占着这一格的首个人物（DEC-MODERNIZE，用户 2026-12-15 选 2-B：由原版 3×3 缩为 1×1 精格碰撞）；
## 中文B372：夜间不查人物，槽顺序决定首个。没有返回 null。
static func occupant(state: CityWalkState, point: Vector2i, excluded: int = -1) -> CityActor:
	if not state.daylight:
		return null
	for actor: CityActor in state.actors:
		if actor.slot == excluded:
			continue
		if point == actor.position:
			return actor
	return null


static func update(state: CityWalkState, map: CityMapDef, rng: GameRng) -> void:
	if not state.daylight:
		if not state.night_actors_settled or state.actors.size() != 8:
			state.actors = initial_actors(map)  # B47B夜间DD3B后直接返回，零随机。
			clear_door_zones(map, state.actors, state.position())
			state.night_actors_settled = true
		return
	state.night_actors_settled = false
	for actor: CityActor in state.actors:
		if actor.slot >= 4 and visible(state, actor.position):
			actor.frame = 16 + 2 * actor.type + rng.roll(2, &"city.actor.fixed_phase")
	for actor: CityActor in state.actors:
		if actor.slot >= 4:
			continue
		var direction: int = actor.direction
		if rng.roll(10, &"city.actor.turn_gate") == 0:
			direction = rng.roll(4, &"city.actor.direction")
		var candidate: Vector2i = actor.position
		if rng.roll(3, &"city.actor.move_gate") == 0:
			candidate += CityWalkRules.DIRECTIONS[direction]
		var rejected: bool = (
			occupied(state, candidate, actor.slot) != 0 or candidate == state.position()
		)
		rejected = (
			rejected or candidate.x < 0 or candidate.y < 0 or candidate.x >= 94 or candidate.y >= 94
		)
		rejected = rejected or CityMapRules.is_blocked(map, candidate)
		if not rejected and candidate != actor.position:
			var cur_door: int = nearest_door_distance(map, actor.position)
			var cand_door: int = nearest_door_distance(map, candidate)
			if (
				cand_door <= DOOR_KEEP_OUT_RADIUS
				and (cur_door > DOOR_KEEP_OUT_RADIUS or cand_door <= cur_door)
			):
				rejected = true
		if not rejected:
			actor.position = candidate
		# B5EF先按候选方向绘制，拒绝后的额外转向不回写本帧。
		if visible(state, actor.position):
			actor.frame = walking_frame(actor.slot, direction, actor.position)
		actor.direction = (
			(direction + rng.roll(3, &"city.actor.reject_turn") - 1) & 3 if rejected else direction
		)
