# 需求：REQ-M08-WEATHER   验收：ACC-M08-WEATHER
extends GutTest


func context(answers: Array[Dictionary] = []) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	data._sea_event_queue = [Vector3i(100, 200, 4)]
	var state: GameState = GameState.from_dict(data.initial_state())
	state.world.current_port_id = -1
	state.world.event_x.fill(10)
	state.world.event_y.fill(10)
	state.world.event_x[0] = 0
	state.world.event_y[0] = 0
	state.world.event_types[0] = 0
	state.player_fleet().world_x = 0
	state.player_fleet().world_y = 0
	state.player_fleet().ships[0].crew = 100
	state.player_fleet().ships[0].sails = 15
	state.player_fleet().ships[0].durability = 99
	state.inventories[0].captain_id = 1
	state.inventories[0].crew_health = 95
	state.inventories[0].food = 500
	state.inventories[0].cargo_goods_ids[0] = 2
	state.inventories[0].cargo_amounts[0] = 3
	state.party.person_ids.fill(-1)
	state.party.person_ids[0] = 1
	state.person(0).courage = 5
	state.person(0).luck = 35
	state.person(1).courage = 17
	state.person(1).post = Person.Post.CAPTAIN
	state.rng.main.set_trace(true)
	var events: EventBus = EventBus.new()
	return FlowContext.new(
		state,
		data,
		ScriptedInteraction.new(answers, fail_test),
		events,
		Services.for_state(state, data, events)
	)


## ACC-M08-WEATHER-C29
func test_all_ten_handlers_preserve_their_distinct_write_sets_without_rng() -> void:
	for kind: int in 10:
		var ctx: FlowContext = context()
		var before: Dictionary = ctx.state.to_dict()
		assert_eq(SeaEventFlow.apply(ctx, kind), 1)
		var ship: FleetShip = ctx.state.player_fleet().ships[0]
		var inventory: ShipInventory = ctx.state.inventories[0]
		match kind:
			0:
				assert_eq(ship.crew, 75)
				assert_eq(inventory.crew_health, 95)
			1:
				assert_eq(ctx.state.person(0).courage, 0)
				assert_eq(ctx.state.person(1).courage, 7)
			2:
				assert_eq(ship.activity, 0)
				assert_eq(inventory.captain_id, -1)
				assert_not_null(ctx.state.ship(2000))
				assert_eq(inventory.cargo_amounts[0], 3)
			3:
				assert_eq(ctx.state.to_dict(), before)
			4:
				assert_eq(inventory.crew_health, 100)
			5:
				assert_eq(ship.sails, 7)
			6:
				assert_eq(inventory.cargo_goods_ids, [-1, -1, -1, -1, -1])
				assert_eq(inventory.cargo_amounts, [0, 0, 0, 0, 0])
				assert_eq(inventory.food, 500)
			7:
				assert_eq(inventory.crew_health, 85)
			8:
				assert_eq(ship.durability, 49)
				assert_eq(ctx.state.player_fleet().strength, 10)
				assert_eq(ship.activity, 1)
			9:
				assert_eq(ctx.state.person(0).luck, 5)
		assert_eq(ctx.rng.main.trace().size(), 0)


## ACC-M08-WEATHER-C31
func test_no_eligible_nonhero_suppresses_presentation_but_refills_and_consumes_event() -> void:
	for kind: int in [2, 5, 8]:
		var ctx: FlowContext = context()
		ctx.state.inventories[0].captain_id = 0
		ctx.state.world.event_types[0] = kind
		var world: WorldService = ctx.services.world
		var result: FlowResult = await SeaEventFlow.run(ctx, world)
		assert_eq(result.kind, FlowResult.Kind.OK)
		var consumed: bool = result.data.event_consumed
		assert_true(consumed)
		assert_eq(ctx.state.world.event_cursor, 1)
		assert_eq(ctx.state.world.event_x[0], 100)
		assert_eq(ctx.state.world.event_types[0], 4)
		assert_eq(ctx.rng.main.trace().size(), 0)


## ACC-M08-WEATHER-C31
func test_effect_precedes_both_texts_and_queue_refill_follows_them() -> void:
	var ctx: FlowContext = context(
		[{"expect": "show_text:ui:world.sea_event"}, {"expect": "show_text:ui:world.sea_event"}]
	)
	var world: WorldService = ctx.services.world
	var result: FlowResult = await SeaEventFlow.run(ctx, world)
	var consumed: bool = result.data.event_consumed
	assert_true(consumed)
	assert_eq(ctx.state.player_fleet().ships[0].crew, 75)
	assert_eq(ctx.state.world.event_cursor, 1)
	assert_eq(ctx.state.world.event_y[0], 200)
	# HD2D-33：海上事件带插图 ID（现代新增）。
	var pictures: Array[StringName] = []
	for event: GameEvent in ctx.events.history():
		if event.type == &"world.sea_event":
			pictures.append(StringName(str(event.data.get("picture_id", ""))))
	assert_eq(pictures, [&"sea_event:sirens"] as Array[StringName])
	assert_eq(ctx.rng.main.trace().size(), 0)


class LoadingInteraction:
	extends ScriptedInteraction
	var ctx: FlowContext
	var observed: Array[int] = []

	func show_text(_ref: TextRef) -> Choice:
		observed = [
			ctx.state.player_fleet().ships[0].crew,
			ctx.state.world.event_x[0],
			ctx.state.world.event_cursor
		]
		ctx.state = GameState.from_dict(SyntheticData.state_dict())
		return Choice.new()


## ACC-M08-WEATHER-C33
func test_load_during_event_keeps_committed_effect_without_refilling_old_queue() -> void:
	var ctx: FlowContext = context()
	var interaction: LoadingInteraction = LoadingInteraction.new([], fail_test)
	interaction.ctx = ctx
	ctx.ui = UiPort.new(interaction, ctx.rng)
	var old: GameState = ctx.state
	var world: WorldService = ctx.services.world
	var result: FlowResult = await SeaEventFlow.run(ctx, world)
	interaction.ctx = null
	assert_eq(result.kind, FlowResult.Kind.LOAD_REQUESTED)
	assert_eq(interaction.observed, [75, 0, 0])
	assert_eq(old.world.event_cursor, 0)
	assert_eq(old.player_fleet().ships[0].crew, 75)


## ACC-M08-WEATHER-C31
func test_invalid_handler_still_refills_and_consumes_without_rng() -> void:
	var ctx: FlowContext = context()
	ctx.state.world.event_types[0] = 255
	Diagnostics.clear()
	var result: FlowResult = await SeaEventFlow.run(ctx, ctx.services.world as WorldService)
	assert_eq(result.kind, FlowResult.Kind.OK)
	var consumed: bool = result.data.get("event_consumed", false)
	assert_true(consumed)
	assert_eq(ctx.state.world.event_cursor, 1)
	assert_eq(ctx.state.world.event_x[0], 100)
	assert_eq(ctx.state.world.event_types[0], 4)
	assert_eq(ctx.rng.main.trace().size(), 0)
	var code: StringName = Diagnostics.history()[0].code
	assert_eq(code, &"world.sea_event_invalid")


## ACC-M08-WEATHER-C29
func test_captainless_ship_is_not_a_nonplayer_captain_target() -> void:
	var ctx: FlowContext = context()
	ctx.state.inventories[0].captain_id = -1
	for kind: int in [2, 5, 8]:
		assert_eq(SeaEventFlow.apply(ctx, kind), 0)
	assert_eq(ctx.state.player_fleet().ships[0].activity, 1)


## ACC-M08-WEATHER-C29
func test_kraken_repeated_roster_entry_applies_each_occurrence() -> void:
	var ctx: FlowContext = context()
	ctx.state.party.person_ids[1] = 1
	ctx.state.person(1).courage = 25
	assert_eq(SeaEventFlow.apply(ctx, 1), 1)
	assert_eq(ctx.state.person(1).courage, 5)
