# MOD-05:EFFECTIVE:R01/R02，requirements-city-movement：候选、旁路及滚屏。
class_name CityWalkRules
extends RefCounted
const DIRECTIONS: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
const SEARCH_LIMIT: int = 20
const PHASE_BIT: int = 0x280
const SIDE_SEARCH_COORD_LIMIT: int = 95  # CH BA0E..BA1C：前格坐标严格小于0x5F。


static func enter(map: CityMapDef, port_id: int) -> CityWalkState:
	for door: Dictionary in map.doors:
		if door["building_id"] != 3:
			continue
		var x: int = door["x"]
		var y: int = door["y"]
		if x > 94 or y > 93:
			break
		var result: CityWalkState = CityWalkState.new()
		result.map = map
		result.port_id = port_id
		result.camera = Vector2i(clampi(x - 12, 0, 72), clampi(y - 13, 0, 72))
		result.relative = Vector2i(x, y + 1) - result.camera
		return result
	Diagnostics.error(&"city.entry_missing", {"port_id": port_id})
	return null


## 产品差异 DEC-MOVE-CONTINUOUS 附则 1（RC-105，用户 2026-10-29 选 A）：门格不算路人的占格。原版人物占站位四周 3×3，路人站在门边时
## 门格在里面就进不去，碰壁旁路还把主角推开；路人只在主角走步时才挪，主角站在门前它也不动（拉古萨港务所）。
## 只免这一格：不提示、不旁路，照常走进门格；路人位置、路人更新与随机数取用都不变。
static func door_walkthrough(map: CityMapDef, cell: Vector2i) -> bool:
	return CityMapRules.door_at(map, cell) >= 0


## 渲染取帧前翻转；只接受正常两相位，不把破损值强行归一化。
static func hero_frame(phase: int, direction: int) -> int:
	if phase not in [0, PHASE_BIT] or direction < 0 or direction >= DIRECTIONS.size():
		Diagnostics.error(&"city.invalid_frame")
		return -1
	return direction * 2 + (1 if (phase ^ PHASE_BIT) != 0 else 0)


static func step(state: CityWalkState, direction: int) -> bool:
	state.prompt_selector = 0
	state.prompt_slot = -1
	state.prompt_type = -1
	if direction < 0 or direction >= DIRECTIONS.size():
		return false
	var delta: Vector2i = DIRECTIONS[direction]
	var candidate: Vector2i = state.relative + delta
	if candidate.x < 0 or candidate.y < 0 or candidate.x > 22 or candidate.y > 22:
		_draw_step(state, direction)
		return false
	var start: Vector2i = state.position()
	# 中文B947..B963：提示门先于地形；低于10继续移动而非人物硬碰撞。
	var selector: int = CityActorRules.occupied(state, start + delta)
	if selector != 0 and door_walkthrough(state.map, start + delta):
		selector = 0
	if selector != 0 and state.prompt_counter >= 10:
		state.prompt_selector = selector
		var speaker: CityActor = CityActorRules.occupant(state, start + delta)
		state.prompt_slot = speaker.slot
		state.prompt_type = speaker.type
		state.prompt_counter = 0
		return false
	if state.prompt_counter < 10:
		state.prompt_counter += 1
	# B959提示直接跳BC61，跳过BC45/B2E0；其余碰壁仍进入绘制尾部。
	_draw_step(state, direction)
	if CityMapRules.is_blocked(state.map, start + delta) or selector != 0:
		var side: Vector2i = Vector2i(delta.y, delta.x)
		var first: int = _distance(state, start, delta, side)
		var second: int = _distance(state, start, delta, -side)
		if first == SEARCH_LIMIT and second == SEARCH_LIMIT:
			return false
		delta = side if first < second else -side
	# #103 中文BBD6..BBF3：实际旁路方向；保留本步已翻转相位，不再翻转两次。
	state.direction = DIRECTIONS.find(delta)
	state.frame = hero_frame(state.phase ^ PHASE_BIT, state.direction)
	state.relative += delta
	for axis: int in 2:
		if (
			(delta[axis] < 0 and state.relative[axis] < 4 and state.camera[axis] > 0)
			or (delta[axis] > 0 and state.relative[axis] > 18 and state.camera[axis] < 72)
		):
			state.camera[axis] += delta[axis]
			state.relative[axis] -= delta[axis]
	return true


static func _draw_step(state: CityWalkState, direction: int) -> void:
	state.direction = direction
	state.frame = hero_frame(state.phase, direction)
	state.phase ^= PHASE_BIT


static func _distance(
	state: CityWalkState, start: Vector2i, forward: Vector2i, side: Vector2i
) -> int:
	for distance: int in range(1, SEARCH_LIMIT):
		var point: Vector2i = start + side * distance
		# CH BA01/BAB4：侧格B372命中人物直接放弃该侧。
		if CityMapRules.is_blocked(state.map, point) or CityActorRules.occupied(state, point) != 0:
			return SEARCH_LIMIT
		var ahead: Vector2i = point + forward
		# BA0E..BA1C/BA48/BAFB：前方越界放弃；人物占位同地形阻挡，继续d+1。
		if (
			ahead.x < 0
			or ahead.y < 0
			or ahead.x >= SIDE_SEARCH_COORD_LIMIT
			or ahead.y >= SIDE_SEARCH_COORD_LIMIT
		):
			return SEARCH_LIMIT
		if (
			not CityMapRules.is_blocked(state.map, ahead)
			and CityActorRules.occupied(state, ahead) == 0
		):
			return distance
	return SEARCH_LIMIT
