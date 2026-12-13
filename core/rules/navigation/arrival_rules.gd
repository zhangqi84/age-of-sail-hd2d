# MOD05:DOS-EN:PORT-NEIGHBOR:00..11，port-neighbors.json SHA bc9196de…ff27。
class_name ArrivalRules
extends RefCounted

const PORT_NEIGHBORS: Array[Vector2i] = [
	Vector2i(-1, -2),
	Vector2i(0, -2),
	Vector2i(1, -2),
	Vector2i(-2, -1),
	Vector2i(-2, 0),
	Vector2i(-2, 1),
	Vector2i(2, -1),
	Vector2i(2, 0),
	Vector2i(2, 1),
	Vector2i(-1, 2),
	Vector2i(0, 2),
	Vector2i(1, 2)
]


static func port_at(
	position: Vector2i, map: WorldMapDef, ports: Array[PortDef], known_ids: Array[int]
) -> int:
	if map == null or map.tile(position) not in [0x74, 0x78]:
		return -1
	for port: PortDef in ports:
		if port.id in known_ids and Vector2i(port.world_x, port.world_y) == position:
			return port.id
	return -1


static func land_tile(tile: int) -> bool:
	return tile in [0x41, 0x49, 0x51, 0x59, 0x7c, 0x7d, 0x7e, 0x7f]


## 调用方提供K10当前运行位置；不拿导入前初始分布冒充每局随机位置。
static func landing_site_at(position: Vector2i, current_sites: Dictionary[int, Vector2i]) -> int:
	for identifier: int in current_sites:
		var delta: Vector2i = position - current_sites[identifier]
		if delta.x in [0, 1] and delta.y in [0, 1]:
			return identifier
	return -1


## 村落 2×2 图块（0x7c..0x7f）折算到左上原点格；不是村落格返回 (-1, -1)。
static func village_origin(target: Vector2i, map: WorldMapDef) -> Vector2i:
	if map == null:
		return Vector2i(-1, -1)
	var wrapped: Vector2i = (
		Vector2i(posmod(target.x, map.width), target.y) if map.width > 0 else target
	)
	var tile: int = map.tile(wrapped)
	if tile < 0x7c or tile > 0x7f:
		return Vector2i(-1, -1)
	var offset: Vector2i = Vector2i((tile - 0x7c) & 1, (tile - 0x7c) >> 1)
	var origin: Vector2i = wrapped - offset
	if map.width > 0:
		origin.x = posmod(origin.x, map.width)
	return origin


## DEC-SEA-VILLAGE-DISCOVERY（原版海图 2FD9:2FD2）：仅本局激活且已通过瞭望/传闻或调查发现的村落可见；
## excluded 为真的空位/宝图挖掘点隐藏为普通海岸。
static func village_visible(site: DiscoveryState) -> bool:
	return site != null and not site.excluded and (site.rumor or site.discovered)


## 查村落 2×2 左上原点处是否有当前可见的有效村落；有则返回发现物编号，否则 -1。
static func visible_village_at(origin: Vector2i, state: GameState, data: GameData) -> int:
	if origin.x < 0 or origin.y < 0 or state == null or data == null:
		return -1
	for site: DiscoveryState in state.discoveries:
		if not village_visible(site):
			continue
		var definition: DiscoveryDef = data.discovery(site.id)
		if (
			definition != null
			and definition.difficulty > 0
			and Vector2i(definition.world_x, definition.world_y) == origin
		):
			return site.id
	return -1


## 旗舰当前位置邻格（PORT_NEIGHBORS，与 SeaLandingFlow.OFFSETS 等价）是否有可见的有效村落；有则返回发现物编号，否则 -1。
static func adjacent_visible_village(ship: Vector2i, state: GameState, data: GameData) -> int:
	if state == null or data == null:
		return -1
	var map: WorldMapDef = data.world_map()
	if map == null:
		return -1
	var width: int = map.width
	for site: DiscoveryState in state.discoveries:
		if not village_visible(site):
			continue
		var definition: DiscoveryDef = data.discovery(site.id)
		if definition == null or definition.difficulty <= 0:
			continue
		var origin: Vector2i = Vector2i(definition.world_x, definition.world_y)
		var dx: int = ship.x - origin.x
		if width > 0:
			var wrapped: int = posmod(dx, width)
			dx = wrapped - width if wrapped * 2 > width else wrapped
		if PORT_NEIGHBORS.has(Vector2i(dx, ship.y - origin.y)):
			return site.id
	return -1


## 为村落 2×2 左上原点挑离船最近、可通行（且若提供 reachable_check 则可达）的停靠水域格（PORT_NEIGHBORS）；
## 船已在有效泊位上时直接返回船位；无可用泊位返回 (-1, -1)。
static func village_berth(
	origin: Vector2i, ship: Vector2i, map: WorldMapDef, reachable_check: Callable = Callable()
) -> Vector2i:
	if map == null or origin.x < 0 or origin.y < 0:
		return Vector2i(-1, -1)
	var width: int = map.width
	var candidates: Array = []
	for index: int in PORT_NEIGHBORS.size():
		var cell: Vector2i = origin + PORT_NEIGHBORS[index]
		if width > 0:
			cell.x = posmod(cell.x, width)
		if not MoveRules.passable(map, cell):
			continue
		var dx: int = cell.x - ship.x
		if width > 0:
			var wrapped: int = posmod(dx, width)
			dx = wrapped - width if wrapped * 2 > width else wrapped
		var dy: int = cell.y - ship.y
		candidates.append([dx * dx + dy * dy, index, cell])
	candidates.sort()
	for entry: Array in candidates:
		var berth: Vector2i = entry[2]
		if not reachable_check.is_valid():
			return berth
		var ok: bool = reachable_check.call(berth)
		if ok:
			return berth
	return Vector2i(-1, -1)
