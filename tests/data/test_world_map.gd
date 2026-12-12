# 需求：REQ-M01-IMAGE   验收：ACC-M01-IMAGE、ACC-M05-NAV
extends GutTest


func part(tiles: PackedByteArray, index: int) -> Dictionary:
	var hashing: HashingContext = HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	hashing.update(tiles)
	return {
		"member": index,
		"width": 2,
		"height": 2,
		"encoding": "base64-u8",
		"terrain": Marshalls.raw_to_base64(tiles),
		"terrain_sha256": hashing.finish().hex_encode()
	}


# 验收：ACC-M01-IMAGE
## ACC-M05-NAV-C08
func test_world_parts_stitch_rows_and_reject_tamper_and_bad_dimensions() -> void:
	var document: Dictionary = {
		"schema": "world_map",
		"schema_version": 1,
		"width": 4,
		"height": 2,
		"parts": [part(PackedByteArray([1, 2, 3, 4]), 0), part(PackedByteArray([5, 6, 7, 8]), 1)]
	}
	var map: WorldMapDef = WorldMapDef.from_dict(document)
	assert_not_null(map)
	assert_eq(map.tile(Vector2i(0, 1)), 3)
	assert_eq(map.tile(Vector2i(2, 0)), 5)
	assert_eq(map.tile(Vector2i(3, 1)), 8)
	assert_eq(map.tile(Vector2i(4, 1)), 255)
	document["parts"][0]["terrain"] = "AAAAAA=="
	assert_null(WorldMapDef.from_dict(document))
	document["parts"][0] = part(PackedByteArray([1, 2, 3, 4]), 0)
	document["width"] = 3
	assert_null(WorldMapDef.from_dict(document))
	document["width"] = 4
	document["parts"][1]["member"] = 0
	assert_null(WorldMapDef.from_dict(document))


# 验收：ACC-M05-NAV
## ACC-M05-NAV-C08
func test_constructor_copies_source_and_out_of_range_is_blocked() -> void:
	var bytes: PackedByteArray = [0, 0, 0, 0]
	var map: WorldMapDef = WorldMapDef.new(2, 2, bytes)
	bytes[0] = 100
	assert_eq(map.tile(Vector2i.ZERO), 0)
	assert_eq(map.tile(Vector2i(-1, 0)), 255)
