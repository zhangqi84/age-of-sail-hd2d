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
