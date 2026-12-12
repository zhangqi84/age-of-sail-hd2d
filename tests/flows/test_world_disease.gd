# 需求：REQ-M08-WEATHER   验收：ACC-M08-WEATHER
extends GutTest


func context(answers: Array[Dictionary]) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	var services: Services = Services.for_state(state, data, events)
	services.world = WorldService.new(state, data, events)
	state.world.current_port_id = -1
	state.party.days_at_sea = 61
	state.person(0).nav_level = 0
	state.person(0).luck = 0
	state.person(0).knowledge = 0
	state.person(0).leadership = 100
	state.inventories[0].food = 1000
	state.inventories[0].water = 1000
	state.inventories[0].crew_health = 100
	state.player_fleet().ships[0].crew = 100
	state.party.food_percent = 100
	state.party.water_percent = 100
	state.party.item_ids.fill(-1)
	var world: WorldService = services.world
	world.cache_departure_items()
	return FlowContext.new(
		state, data, ScriptedInteraction.new(answers, fail_test), events, services
	)


## ACC-M08-WEATHER-C23
func test_new_rats_and_scurvy_apply_same_night_after_food_water() -> void:
	var ctx: FlowContext = context(
		[{"expect": "show_text:ui:world.rats"}, {"expect": "show_text:ui:world.scurvy"}]
	)
	var rng: TestSequenceRng = TestSequenceRng.new([0, 1, 1, 1])
	ctx.rng.main = rng
	var result: FlowResult = await ctx.services.fleet.run_daily_consumption(ctx)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_true(ctx.state.voyage.rats)
	assert_true(ctx.state.voyage.scurvy)
	assert_eq(ctx.state.inventories[0].food, 889)
	assert_eq(ctx.state.inventories[0].water, 899)
	assert_eq(rng.bounds, [2, 105, 105, 2])
	assert_eq(ctx.state.player_fleet().ships[0].crew, 79)


## ACC-M08-WEATHER-C22、ACC-M08-WEATHER-C24
func test_cat_uses_departure_cache_and_old_disease_survives_day_wrap() -> void:
	var ctx: FlowContext = context([])
	var world: WorldService = ctx.services.world
	ctx.state.party.item_ids[0] = ctx.data.id_of(&"original:item:25")
	world.cache_departure_items()
	ctx.state.party.item_ids[0] = -1
	ctx.state.party.days_at_sea = 31
	ctx.rng.main.set_trace(true)
	await world.run_daily_disease(ctx)
	assert_false(ctx.state.voyage.rats)
	assert_eq(ctx.rng.main.trace().size(), 0)
	ctx.state.party.days_at_sea = 0
	ctx.state.voyage.rats = true
	ctx.state.voyage.scurvy = true
	await world.run_daily_disease(ctx)
	assert_eq(ctx.state.inventories[0].food, 990)
	assert_eq(ctx.rng.main.trace().size(), 1)
	assert_eq(ctx.rng.main.trace()[0].bound, 2)


class LoadingInteraction:
	extends ScriptedInteraction
	var context: FlowContext

	func show_text(_ref: TextRef) -> Choice:
		context.state = GameState.from_dict(SyntheticData.state_dict())
		return Choice.new()


## ACC-M08-WEATHER-C33
func test_disease_message_adopting_new_state_stops_old_loss_and_rng() -> void:
	var ctx: FlowContext = context([])
	var interaction: LoadingInteraction = LoadingInteraction.new([], fail_test)
	interaction.context = ctx
	ctx.ui = UiPort.new(interaction, ctx.rng)
	ctx.rng.main.seed_state = 0
	ctx.rng.main.set_trace(true)
	var old: GameState = ctx.state
	var world: WorldService = ctx.services.world
	var result: FlowResult = await world.run_daily_disease(ctx)
	interaction.context = null
	assert_eq(result.kind, FlowResult.Kind.LOAD_REQUESTED)
	assert_eq(old.inventories[0].food, 1000)
	assert_eq(old.rng.main.trace().size(), 2)
