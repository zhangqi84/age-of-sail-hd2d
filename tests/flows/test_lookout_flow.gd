# 需求：REQ-M08-EXPLORE   验收：ACC-M08-EXPLORE
extends GutTest


func context(answers: Array[Dictionary]) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	state.world.current_port_id = -1
	state.player_fleet().world_x = 10
	state.player_fleet().world_y = 10
	state.person(0).intuition = 0
	state.party.person_ids.fill(-1)
	for location: PortLocation in state.port_locations:
		location.known = false
		location.lookout_excluded = true
	for site: DiscoveryState in state.discoveries:
		site.excluded = true
		site.rumor = false
		site.discovered = false
	state.rng.main.set_trace(true)
	var events: EventBus = EventBus.new()
	return FlowContext.new(
		state,
		data,
		ScriptedInteraction.new(answers, fail_test),
		events,
		Services.for_state(state, data, events)
	)


## ACC-M08-EXPLORE-C16
func test_far_failed_first_port_stops_before_near_site() -> void:
	var ctx: FlowContext = context([])
	ctx.state.port_locations[0].lookout_excluded = false
	ctx.data.rows_for_test(&"ports")[0]["world_x"] = 13
	ctx.data.rows_for_test(&"ports")[0]["world_y"] = 10
	ctx.state.discoveries[0].excluded = false
	ctx.data.rows_for_test(&"discoveries")[0]["world_x"] = 10
	ctx.data.rows_for_test(&"discoveries")[0]["world_y"] = 10
	var world: WorldService = ctx.services.world
	var result: FlowResult = await LookoutFlow.run(ctx, world, Rect2i(0, 0, 24, 24), 5)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_false(ctx.state.port_locations[0].known)
	assert_false(ctx.state.discoveries[0].rumor)
	assert_eq(ctx.rng.main.trace().size(), 1)


## ACC-M08-EXPLORE-C17
func test_near_site_marks_rumor_only_and_grants_fifty_without_rng() -> void:
	var ctx: FlowContext = context([{"expect": "show_text:ui:world.message"}])
	ctx.state.discoveries[0].excluded = false
	ctx.data.rows_for_test(&"discoveries")[0]["world_x"] = 10
	ctx.data.rows_for_test(&"discoveries")[0]["world_y"] = 10
	ctx.state.voyage.anomaly = 3
	var world: WorldService = ctx.services.world
	var result: FlowResult = await LookoutFlow.run(ctx, world, Rect2i(), 0)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_true(ctx.state.discoveries[0].rumor)
	assert_false(ctx.state.discoveries[0].discovered)
	assert_eq(ctx.state.hero_fame[0].adventure, 50)
	assert_eq(ctx.rng.main.trace().size(), 0)


## ACC-M08-EXPLORE-C18
## ACC-M08-WEATHER-C32
func test_consumed_event_skips_lookout_and_refreshes_cached_range() -> void:
	var ctx: FlowContext = context(
		[{"expect": "show_text:ui:world.sea_event"}, {"expect": "show_text:ui:world.sea_event"}]
	)
	ctx.data._sea_event_queue = [Vector3i(50, 50, 3)]
	ctx.state.world.event_x[0] = 10
	ctx.state.world.event_y[0] = 10
	ctx.state.world.event_types[0] = 0
	ctx.state.player_fleet().ships[0].crew = 100
	ctx.state.inventories[0].secondary_crew_percent = 10
	ctx.state.discoveries[0].excluded = false
	ctx.data.rows_for_test(&"discoveries")[0]["world_x"] = 10
	ctx.data.rows_for_test(&"discoveries")[0]["world_y"] = 10
	var world: WorldService = ctx.services.world
	world.initialize_sea_view()
	var result: FlowResult = await world.run_after_step(ctx)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_false(ctx.state.discoveries[0].rumor)
	assert_eq(world.lookout_radius, 7)
	assert_eq(ctx.rng.main.trace().size(), 0)


## ACC-M08-EXPLORE-C16
func test_telescope_cache_is_departure_id24_only() -> void:
	var ctx: FlowContext = context([])
	ctx.state.party.item_ids.fill(-1)
	ctx.state.party.item_ids[0] = 27
	var world: WorldService = ctx.services.world
	world.cache_departure_items()
	assert_false(world.telescope_cached)
	ctx.state.party.item_ids[0] = 24
	world.refresh_lookout()
	assert_false(world.telescope_cached)
	world.cache_departure_items()
	assert_true(world.telescope_cached)
