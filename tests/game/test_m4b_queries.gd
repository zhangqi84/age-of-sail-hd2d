# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
extends GutTest


func test_city_query_uses_two_foot_collision_without_mutation() -> void:
	var service: CityService = CityService.new()
	var walk: CityWalkState = CityWalkState.new()
	walk.map = CityMapDef.new()
	walk.map.width = 6
	walk.map.height = 6
	walk.map.tiles.resize(36)
	walk.map.tiles.fill(0)
	walk.map.collision_meta = [0, 4, 8, 12]
	service._walk = walk
	var opened: bool = service.is_walkable(Vector2i(2, 2))
	assert_true(opened)
	walk.map.tiles[3 * 6 + 3] = 6
	var blocked: bool = service.is_walkable(Vector2i(2, 2))
	assert_false(blocked)
	var outside: bool = service.is_walkable(Vector2i(5, 5))
	assert_false(outside)
	assert_eq(walk.position(), Vector2i.ZERO)


func test_legacy_ext_adoption_keeps_seed_on_next_save() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	var legacy: Dictionary = GameState.template_state(data).to_dict()
	var seeds: Dictionary = legacy["rng"]
	seeds.erase("ext")
	var state: GameState = GameState.from_dict(legacy)
	assert_false(state.rng.persist_ext)
	var expected_ext: int = state.rng.ext.seed_state
	assert_true(session.adopt(state))
	assert_true(state.rng.persist_ext)
	assert_eq(state.rng.ext.seed_state, expected_ext)
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	var store: SaveStore = SaveStore.new(backend, data)
	state.rng.main.roll(2, &"test.ext")
	assert_eq(store.save("slot_01", SaveData.capture(state, 1)), OK)
	var loaded: SaveLoadResult = store.load("slot_01")
	assert_eq(loaded.error, OK)
	assert_eq(loaded.state.rng.ext.seed_state, expected_ext)
	assert_eq(loaded.state.rng.main.seed_state, state.rng.main.seed_state)
	assert_eq(loaded.state.rng.story.seed_state, state.rng.story.seed_state)
	assert_true(loaded.state.rng.persist_ext)


func test_visibility_is_read_only_and_obeys_view_radius_and_weather() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var world: WorldService = WorldService.new(state, data, EventBus.new())
	var player: Fleet = state.player_fleet()
	player.world_x = 10
	player.world_y = 10
	for fleet: Fleet in state.fleets:
		fleet.status_condition_0 = false
	var npc: Fleet = Fleet.new()
	npc.uid = 999
	npc.slot = 1
	npc.status_condition_0 = true
	npc.world_x = 11
	npc.world_y = 10
	state.fleets.append(npc)
	world.sea_origin = Vector2i.ZERO
	world.lookout_radius = 2
	state.voyage.anomaly = 0
	var before: String = JSON.stringify(state.to_dict())
	assert_eq(world.list_visible_fleets(), [npc])
	assert_eq(JSON.stringify(state.to_dict()), before)
	npc.world_x = 13
	assert_true(world.list_visible_fleets().is_empty())
	npc.world_x = 11
	world.sea_origin = Vector2i(12, 0)
	assert_true(world.list_visible_fleets().is_empty())
	world.sea_origin = Vector2i.ZERO
	for weather: int in [1, 3]:
		state.voyage.anomaly = weather
		assert_true(world.list_visible_fleets().is_empty())


func test_supply_name_uses_eight_cells_and_rejects_controls() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var world: WorldService = WorldService.new(state, data, EventBus.new())
	var id: int = state.port_locations[0].id
	assert_true(world.rename_supply_port(id, "一二三四五六七八"))
	assert_false(world.rename_supply_port(id, "一二三四五六七八九"))
	assert_false(world.rename_supply_port(id, "坏\n名"))
	assert_eq(state.port_locations[0].custom_name, "一二三四五六七八")
