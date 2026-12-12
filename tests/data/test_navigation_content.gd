# 需求：REQ-M05-NAV   验收：ACC-M05-NAV
extends GutTest


## ACC-M05-NAV-C07
func test_full_generated_world_grid_runtime_readback_and_version_specific_wind() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		pending("本机原版数据未配置")
		return
	var data: GameData = GameData.load_from(directory)
	assert_not_null(data)
	if data == null:
		return
	var map: WorldMapDef = data.world_map()
	assert_not_null(map)
	if map == null:
		return
	assert_eq(map.width, 2160)
	assert_eq(map.height, 1080)
	var document: Dictionary = JSON.parse_string(
		PackFiles.read_text(directory.path_join("maps/world.json"))
	)
	var offset: int = 0
	for part: Dictionary in document["parts"]:
		var width: int = part["width"]
		var bytes: PackedByteArray = []
		bytes.resize(width * map.height)
		for y: int in map.height:
			for x: int in width:
				bytes[y * width + x] = map.tile(Vector2i(offset + x, y))
		var hashing: HashingContext = HashingContext.new()
		hashing.start(HashingContext.HASH_SHA256)
		hashing.update(bytes)
		assert_eq(hashing.finish().hex_encode(), str(part["terrain_sha256"]))
		offset += width
	assert_eq(offset, map.width)
	assert_eq(data.wind_coefficient(8, 24, true), 88)
	assert_eq(data.gun_cargo_weight(1), 20)
	assert_eq(data.gun_cargo_weight(6), 4)
