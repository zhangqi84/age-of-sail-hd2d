# MOD05:EFFECTIVE:R01/R02；threshold-contract、doors.json。
class_name CityMapRules
extends RefCounted


static func map_for_port(port: PortDef) -> Vector2i:
	return Vector2i(port.map_id, port.tileset_id)


## 两脚位于精灵左上格的下一行；右脚不是左脚谓词的复制。
static func is_blocked(map: CityMapDef, cell: Vector2i) -> bool:
	if cell.x < 0 or cell.y < 0 or cell.x + 1 >= map.width or cell.y + 1 >= map.height:
		return true
	if map.tiles.size() != map.width * map.height or map.collision_meta.size() != 4:
		return true
	var offset: int = (cell.y + 1) * map.width + cell.x
	var left: int = map.tiles[offset]
	var right: int = map.tiles[offset + 1]
	var meta: Array[int] = map.collision_meta
	return not (left < meta[2] and right < meta[3] and (right < meta[1] or right >= meta[2]))


## 精确BYTE坐标首匹配。FF坐标原样保留为资源数据，不猜测成出口。
static func door_at(map: CityMapDef, cell: Vector2i) -> int:
	for door: Dictionary in map.doors:
		var x: int = door["x"]
		var y: int = door["y"]
		if Vector2i(x, y) == cell:
			return door["building_id"]
	return -1
