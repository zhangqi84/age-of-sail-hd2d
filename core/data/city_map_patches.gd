# 城市地图覆盖补丁（产品差异 DEC-SUPPLY-HARBOR-SWAP，2026-11-13 用户定）：原版导入的城市地图（data/maps/city）不改，
# 按 content/maps/city_patches.json 在 GameData.city_map 取出副本时改图块与门位。规则（通行、门、进港落点、路人站位）、
# HD-2D 画面与海港地图都从同一份 CityMapDef 取，所以一处改动处处一致。
# 补丁表每项按 map_id、tileset_id 匹配，原版数据须与 expect 记的门位相符（数据变了就不套，报诊断），然后依次：
#   fill：[x, y, 宽, 高, 图块]，从原版快照外填同一种图块（先把要挪走的块清成地面）；
#   blocks：{from: [x, y, 宽, 高], to: [x, y]}，从原版快照整块拷到新位置（后写的盖前写的）；
#   doors：{building_id, from: [x, y], to: [x, y]}，门位从 from 改到 to。
class_name CityMapPatches
extends RefCounted

const PATH: String = "res://content/maps/city_patches.json"

static var _table: Array = []
static var _loaded: bool = false


## 测试替换补丁表；传 null 恢复为从 PATH 读。
static func override(table: Variant) -> void:
	_loaded = table != null
	_table = table if table is Array else []


static func _patches() -> Array:
	if _loaded:
		return _table
	_loaded = true
	_table = []
	if not PackFiles.exists(PATH):
		return _table
	var parsed: Variant = JSON.parse_string(PackFiles.read_text(PATH))
	if not parsed is Dictionary:
		Diagnostics.warn(&"data.city_patch_invalid", {"path": PATH})
		return _table
	var document: Dictionary = parsed
	if document.get("schema") != "city_map_patches" or document.get("schema_version") != 1:
		Diagnostics.warn(&"data.city_patch_version", {"path": PATH})
		return _table
	var listed: Variant = document.get("patches", [])
	if listed is Array:
		_table = listed
	return _table


## 套用与这张图相符的补丁（就地改 map）；返回套了几条。
static func apply(map: CityMapDef) -> int:
	if map == null:
		return 0
	var applied: int = 0
	for item: Variant in _patches():
		if not item is Dictionary:
			continue
		var patch: Dictionary = item
		if _num(patch.get("map_id", -1)) != map.map_id:
			continue
		if _num(patch.get("tileset_id", -1)) != map.tileset_id:
			continue
		if not _expected(map, patch):
			Diagnostics.warn(&"data.city_patch_mismatch", {"map_id": map.map_id})
			continue
		_apply_one(map, patch)
		applied += 1
	return applied


static func _expected(map: CityMapDef, patch: Dictionary) -> bool:
	for item: Variant in patch.get("doors", []):
		if not item is Dictionary:
			return false
		var door: Dictionary = item
		var from: Vector2i = _point(door.get("from", []))
		if _door(map, from) != _num(door.get("building_id", -1)):
			return false
	return true


static func _door(map: CityMapDef, cell: Vector2i) -> int:
	for entry: Dictionary in map.doors:
		if Vector2i(_num(entry["x"]), _num(entry["y"])) == cell:
			return _num(entry["building_id"])
	return -1


static func _apply_one(map: CityMapDef, patch: Dictionary) -> void:
	var original: Array[int] = map.tiles.duplicate()
	for item: Variant in patch.get("fill", []):
		var row: Array = item if item is Array else []
		if row.size() != 5:
			continue
		for y: int in range(_num(row[1]), _num(row[1]) + _num(row[3])):
			for x: int in range(_num(row[0]), _num(row[0]) + _num(row[2])):
				_put(map, x, y, _num(row[4]))
	for item: Variant in patch.get("blocks", []):
		if not item is Dictionary:
			continue
		var block: Dictionary = item
		var from: Array = block.get("from", [])
		var to: Vector2i = _point(block.get("to", []))
		if from.size() != 4:
			continue
		var origin: Vector2i = Vector2i(_num(from[0]), _num(from[1]))
		for dy: int in _num(from[3]):
			for dx: int in _num(from[2]):
				var source: Vector2i = origin + Vector2i(dx, dy)
				if _inside(map, source):
					_put(map, to.x + dx, to.y + dy, original[source.y * map.width + source.x])
	for item: Variant in patch.get("doors", []):
		var door: Dictionary = item
		var from: Vector2i = _point(door.get("from", []))
		var to: Vector2i = _point(door.get("to", []))
		var building: int = _num(door.get("building_id", -1))
		for index: int in map.doors.size():
			var entry: Dictionary = map.doors[index]
			if (
				_num(entry["building_id"]) == building
				and Vector2i(_num(entry["x"]), _num(entry["y"])) == from
			):
				entry["x"] = to.x
				entry["y"] = to.y


static func _num(value: Variant) -> int:
	if not (value is int or value is float):
		return -1
	var number: float = value
	return roundi(number)


static func _point(value: Variant) -> Vector2i:
	var row: Array = value if value is Array else []
	if row.size() != 2:
		return Vector2i(-1, -1)
	return Vector2i(_num(row[0]), _num(row[1]))


static func _inside(map: CityMapDef, cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < map.width and cell.y < map.height


static func _put(map: CityMapDef, x: int, y: int, tile: int) -> void:
	if _inside(map, Vector2i(x, y)):
		map.tiles[y * map.width + x] = tile
