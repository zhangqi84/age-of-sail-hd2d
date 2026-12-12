# 需求：REQ-M05-CITY   验收：ACC-M05-CITY
extends GutTest


## ACC-M05-CITY-C01、ACC-M05-CITY-C02、ACC-M05-CITY-C05
func test_all_research_maps_and_doors_use_explicit_definitions() -> void:
	var path: String = "res://core/rules/city/city_map_rules.gd"
	assert_true(ResourceLoader.exists(path), "城市规则尚未实现")
	if not ResourceLoader.exists(path):
		return
	var rules: GDScript = load(path)
	var oracle: Dictionary = JSON.parse_string(
		PackFiles.read_text("res://tests/oracles/city/selection_doors.json")
	)
	for row: Dictionary in oracle.cities:
		var port: PortDef = PortDef.new(row)
		var selected: Vector2i = rules.call("map_for_port", port)
		var map_id: int = row.map_id
		var tileset: int = row.tileset_id
		assert_eq(selected, Vector2i(map_id, tileset))
	var seen: int = 0
	for row: Dictionary in oracle.doors:
		var map: CityMapDef = CityMapDef.new()
		map.doors.append({"building_id": row.building, "x": row.x, "y": row.y})
		var x: int = row.x
		var y: int = row.y
		var found: int = rules.call("door_at", map, Vector2i(x, y))
		var expected: int = row.building
		assert_eq(found, expected)
		seen += 1
	assert_eq(seen, 1560)
	var extension: PortDef = PortDef.new({"id": 4099, "map_id": 83, "tileset_id": 5})
	var selected: Vector2i = rules.call("map_for_port", extension)
	assert_eq(selected, Vector2i(83, 5))
