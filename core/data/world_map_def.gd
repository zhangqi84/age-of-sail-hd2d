# #60 comment6201057722：读取M2-A世界三分区地形，不改变生成算法。
class_name WorldMapDef
extends RefCounted

var width: int:
	get:
		return _width
var height: int:
	get:
		return _height
var _width: int
var _height: int
var _tiles: PackedByteArray


func _init(columns: int = 0, rows: int = 0, tiles: PackedByteArray = []) -> void:
	_width = columns
	_height = rows
	_tiles = tiles.duplicate()


func tile(position: Vector2i) -> int:
	if (
		position.x < 0
		or position.y < 0
		or position.x >= width
		or position.y >= height
		or _tiles.size() != width * height
	):
		return 255  # 越界为不可通行哨兵；跨区由移动规则决定。
	return _tiles[position.y * width + position.x]


## 整张地形码（行优先，width × height 字节）；表现层上传成贴图用，只读。
func bytes() -> PackedByteArray:
	return _tiles


static func from_dict(value: Dictionary) -> WorldMapDef:
	if (
		value.get("schema") != "world_map"
		or value.get("schema_version") != 1
		or not GameData._facility_integer(value.get("width"), 1, 2160)
		or not GameData._facility_integer(value.get("height"), 1, 1080)
		or not value.get("parts") is Array
	):
		Diagnostics.error(&"data.world_header")
		return null
	var columns: int = value["width"]
	var rows: int = value["height"]
	var tiles: PackedByteArray = []
	var grids: Array[PackedByteArray] = []
	var widths: Array[int] = []
	var x: int = 0
	var parts: Array = value["parts"]
	for index: int in parts.size():
		if not parts[index] is Dictionary:
			return null
		var part: Dictionary = parts[index]
		var grid: PackedByteArray = _decode_part(part, index, rows, columns - x)
		if grid.is_empty():
			Diagnostics.error(&"data.world_part", {"index": index})
			return null
		var size: int = part["width"]
		grids.append(grid)
		widths.append(size)
		x += size
	if x != columns:
		Diagnostics.error(&"data.world_width")
		return null
	# #66：整行分片append，避免约233万次GDScript逐格写入；仍按每分区SHA校验。
	for y: int in rows:
		for index: int in grids.size():
			var size: int = widths[index]
			tiles.append_array(grids[index].slice(y * size, (y + 1) * size))
	return WorldMapDef.new(columns, rows, tiles)


static func _decode_part(
	part: Dictionary, index: int, rows: int, max_width: int
) -> PackedByteArray:
	if (
		not GameData._facility_integer(part.get("member"), index, index)
		or not GameData._facility_integer(part.get("height"), rows, rows)
		or not GameData._facility_integer(part.get("width"), 1, max_width)
		or part.get("encoding") != "base64-u8"
		or not part.get("terrain") is String
		or not part.get("terrain_sha256") is String
	):
		return []
	var encoded: String = part["terrain"]
	var bytes: PackedByteArray = Marshalls.base64_to_raw(encoded)
	if bytes.size() != rows * part["width"]:
		return []
	var hashing: HashingContext = HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	hashing.update(bytes)
	if hashing.finish().hex_encode() != part["terrain_sha256"]:
		return []
	return bytes
