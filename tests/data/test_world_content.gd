# 需求：REQ-M08-WEATHER   验收：ACC-M08-WEATHER
extends GutTest


func document() -> Dictionary:
	var regions: Array[Dictionary] = []
	for index: int in 450:
		regions.append({"id": index, "summer": index % 256, "winter": 32, "current": 192})
	return {"schema": "world", "schema_version": 1, "regions": regions}


## ACC-M08-WEATHER-C01
func test_weather_region_grid_season_boundaries_and_readonly_query() -> void:
	var data: GameData = GameData.new()
	var source: Dictionary = document()
	assert_true(data._load_world(source))
	source.regions[449].summer = 0
	assert_eq(data.weather_region(Vector2i(2159, 1079), 3), Vector2i(193, 192))
	assert_eq(data.weather_region(Vector2i(2159, 1079), 8), Vector2i(193, 192))
	assert_eq(data.weather_region(Vector2i(2159, 1079), 2), Vector2i(32, 192))
	assert_eq(data.weather_region(Vector2i(2159, 1079), 9), Vector2i(32, 192))
	assert_eq(data.weather_region(Vector2i(72, 72), 3), Vector2i(31, 192))
	assert_eq(data.weather_region(Vector2i(-1, 0), 3), Vector2i(-1, -1))
	assert_eq(data.weather_region(Vector2i(2160, 0), 3), Vector2i(-1, -1))
	assert_eq(data.weather_region(Vector2i(0, 1080), 3), Vector2i(-1, -1))
	assert_eq(data.weather_region(Vector2i.ZERO, 12), Vector2i(-1, -1))


## ACC-M08-WEATHER-C02
func test_weather_loader_rejects_duplicate_ids_partial_tables_and_invalid_bytes() -> void:
	var data: GameData = GameData.new()
	var source: Dictionary = document()
	var rows: Array = source.regions
	rows.pop_back()
	assert_false(data._load_world(source))
	source = document()
	source.regions[449].id = 0
	assert_false(data._load_world(source))
	source = document()
	source.regions[449].current = 256
	assert_false(data._load_world(source))
	source = document()
	source.regions[449].current = 1.5
	assert_false(data._load_world(source))


## ACC-M08-WEATHER-C02
func test_generated_weather_matches_full_original_region_domain_when_available() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty() or not PackFiles.exists(directory.path_join("tables/world.json")):
		pending("未提供本批次生成的世界表")
		return
	var data: GameData = GameData.load_from(directory)
	assert_not_null(data)
	if data == null:
		return
	var source: Dictionary = JSON.parse_string(
		PackFiles.read_text(directory.path_join("tables/world.json"))
	)
	for row: Dictionary in source.regions:
		var identifier: int = row.id
		var pos: Vector2i = Vector2i(identifier % 30 * 72, IntOps.div_trunc(identifier, 30) * 72)
		var summer: int = row.summer
		var winter: int = row.winter
		var current: int = row.current
		assert_eq(data.weather_region(pos, 3), Vector2i(summer, current))
		assert_eq(data.weather_region(pos, 9), Vector2i(winter, current))
	if source.has("event_queue"):
		var queue: Array[Vector3i] = data.sea_event_queue()
		assert_eq(queue.size(), 40)
		for row: Dictionary in source.event_queue:
			var identifier: int = row.id
			var x: int = row.x
			var y: int = row.y
			var kind: int = row.kind
			assert_eq(queue[identifier], Vector3i(x, y, kind))


## ACC-M08-WEATHER-C02
func test_event_queue_rejects_corruption_without_replacing_loaded_values() -> void:
	var data: GameData = GameData.new()
	var source: Dictionary = document()
	var rows: Array[Dictionary] = []
	for index: int in 40:
		rows.append({"id": index, "x": index, "y": index, "kind": index % 10})
	source.event_queue = rows
	assert_true(data._load_world(source))
	rows[2].kind = 10
	assert_false(data._load_world(source))
	assert_eq(data.sea_event_queue()[2], Vector3i(2, 2, 2))
	rows[2].kind = 2
	rows[1].id = 0
	assert_false(data._load_world(source))
	rows[1].id = 1
	rows.pop_back()
	assert_false(data._load_world(source))
