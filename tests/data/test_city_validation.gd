# 需求：REQ-M05-CITY   验收：ACC-M05-CITY
# #75：优化前通用Schema为独立参照；坏图块/头字段/门不能因批量校验被放过。
extends GutTest


func _document() -> Dictionary:
	var directory: String = CityFixture.package()
	return JSON.parse_string(PackFiles.read_text(directory.path_join("maps/city/000.json")))


## ACC-M05-CITY-C04
func test_tile_validation_matches_schema_for_boundaries_and_malformed_values() -> void:
	var original: Dictionary = _document()
	for position: int in [0, 4608, 9215]:
		for value: Variant in [0, 255, 42.0, -1, 256, 1.5, NAN, INF, true, "0", null, {}, []]:
			var sample: Dictionary = original.duplicate(true)
			var tiles: Array = sample.tiles
			tiles[position] = value
			var expected: bool = RecordValidation.check(sample, ContentSpecs.CITY_MAP, {})
			assert_eq(CityMapDef.from_dict(sample) != null, expected)


## ACC-M05-CITY-C04
func test_non_tile_constraints_and_input_ownership_are_preserved() -> void:
	var original: Dictionary = _document()
	for key: String in ["tiles", "id", "doors", "collision_meta", "schema"]:
		var missing: Dictionary = original.duplicate(true)
		missing.erase(key)
		assert_null(CityMapDef.from_dict(missing))
	var extra: Dictionary = original.duplicate(true)
	extra["unexpected"] = 1
	assert_null(CityMapDef.from_dict(extra))
	var wrong_door: Dictionary = original.duplicate(true)
	wrong_door.doors[0].x = 256
	assert_null(CityMapDef.from_dict(wrong_door))
	var short_tiles: Dictionary = original.duplicate(true)
	var tile_array: Array = short_tiles.tiles
	tile_array.pop_back()
	assert_null(CityMapDef.from_dict(short_tiles))
	var valid: CityMapDef = CityMapDef.from_dict(original)
	assert_not_null(valid)
	assert_true(original.has("tiles"))
	valid.tiles[0] = 20
	var original_first: int = original.tiles[0]
	assert_eq(original_first, 0)
