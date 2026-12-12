# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
extends GutTest


func test_city_palette_clock_boundaries_and_override() -> void:
	var city: CityService = CityService.new()
	for pair: Vector2i in [
		Vector2i(0, 0),
		Vector2i(11, 0),
		Vector2i(12, 1),
		Vector2i(23, 1),
		Vector2i(24, 2),
		Vector2i(35, 2),
		Vector2i(36, 2),
		Vector2i(47, 2),
		Vector2i(48, 3),
		Vector2i(59, 3),
		Vector2i(60, 0),
		Vector2i(71, 0)
	]:
		assert_eq(city.get_palette_selection(pair.x), Vector2i(pair.y, 0))
		assert_eq(city.get_palette_selection(pair.x, true), Vector2i(2, 1))


func test_sea_palette_weather_port_and_override_are_read_only() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	var world: WorldService = WorldService.new(state, data, events)
	state.calendar.tick = 30
	for row: Vector3i in [
		Vector3i(-1, 1, 0),
		Vector3i(-1, 3, 4),
		Vector3i(-1, 0, 2),
		Vector3i(-1, 2, 2),
		Vector3i(-1, 0x11, 0),
		Vector3i(-1, 0x13, 4),
		Vector3i(0, 1, 2),
		Vector3i(99, 3, 2)
	]:
		state.world.current_port_id = row.x
		state.voyage.anomaly = row.y
		var before: Dictionary = state.to_dict()
		var selected: Vector2i = world.get_palette_selection()
		var overridden: Vector2i = world.get_palette_selection(true)
		assert_eq(selected, Vector2i(row.z, 0))
		assert_eq(overridden, Vector2i(2, 1))
		assert_eq(state.to_dict(), before)
	assert_true(events.history().is_empty())


func test_voyage_passable_checks_all_four_cells_and_boundaries_without_writes() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	var voyage: VoyageService = VoyageService.new(state, data, events)
	var water: PackedByteArray = PackedByteArray()
	water.resize(16)
	water.fill(0x33)
	data._world_map = WorldMapDef.new(4, 4, water)
	var before: Dictionary = state.to_dict()
	assert_true(voyage.is_passable(Vector2i(0, 0)))
	assert_true(voyage.is_passable(Vector2i(2, 2)))
	assert_false(voyage.is_passable(Vector2i(3, 3)))
	assert_false(voyage.is_passable(Vector2i(-1, 0)))
	for offset: Vector2i in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(0, 1), Vector2i.ONE]:
		var raw: PackedByteArray = water.duplicate()
		var cell: Vector2i = Vector2i.ONE + offset
		raw[cell.y * 4 + cell.x] = 0x34
		data._world_map = WorldMapDef.new(4, 4, raw)
		assert_false(voyage.is_passable(Vector2i.ONE))
	data._world_map = null
	assert_false(voyage.is_passable(Vector2i.ZERO))
	assert_eq(state.to_dict(), before)
	assert_true(events.history().is_empty())


func test_clock_reads_current_tick_without_advancing_calendar_or_rng() -> void:
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	var calendar: CalendarService = CalendarService.new(state)
	for clock: int in [0, 11, 12, 35, 60, 71]:
		state.calendar.tick = clock
		var before: Dictionary = state.to_dict()
		assert_eq(calendar.get_clock(), clock)
		assert_eq(calendar.get_clock(), clock)
		assert_eq(state.to_dict(), before)


func test_sea_cell_kind_tile_thresholds_ports_and_missing_map_are_read_only() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	var world: WorldService = WorldService.new(state, data, events)
	data._world_map = WorldMapDef.new(
		7, 1, PackedByteArray([0x33, 0x34, 0x73, 0x74, 0x7b, 0x7c, 255])
	)
	var before: Dictionary = state.to_dict()
	var expected: Array[int] = [0, 1, 1, 2, 2, 1, 1]
	for index: int in expected.size():
		assert_eq(world.get_sea_cell_kind(Vector2i(index, 0)), expected[index])
	assert_eq(world.get_sea_cell_kind(Vector2i(7, 0)), 1)
	data._world_map = null
	assert_eq(world.get_sea_cell_kind(Vector2i.ZERO), -1)
	assert_eq(state.to_dict(), before)
	assert_true(events.history().is_empty())
