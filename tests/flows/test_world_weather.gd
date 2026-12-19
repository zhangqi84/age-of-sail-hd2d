# 需求：REQ-M08-WEATHER   验收：ACC-M08-WEATHER
extends GutTest


func context(answers: Array[Dictionary]) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var rows: Array[Dictionary] = []
	for index: int in 450:
		rows.append({"id": index, "summer": 130, "winter": 130, "current": 64})
	assert_true(data._load_world({"schema": "world", "schema_version": 1, "regions": rows}))
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	var services: Services = Services.for_state(state, data, events)
	services.world = WorldService.new(state, data, events)
	state.world.current_port_id = -1
	state.player_fleet().world_x = 0
	state.player_fleet().world_y = 0
	state.calendar.month = 0
	state.person(0).seamanship = 100
	state.person(0).luck = 100
	state.voyage.landing_kind = 0
	state.voyage.anchored = false
	state.player_fleet().ships[0].durability = 80
	state.player_fleet().ships[0].max_durability = 80
	state.rng.main.seed_state = 0
	state.rng.main.set_trace(true)
	return FlowContext.new(
		state, data, ScriptedInteraction.new(answers, fail_test), events, services
	)


## ACC-M08-WEATHER-C13
func test_pending_announcement_precedes_damage_and_blocks_expiry_draw() -> void:
	var ctx: FlowContext = context([{"expect": "show_text:ui:world.weather_begin"}])
	ctx.state.voyage.anomaly = 1
	ctx.state.voyage.announcement_pending = true
	var world: WorldService = ctx.services.world
	var result: FlowResult = await world.run_weather(ctx)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_false(ctx.state.voyage.announcement_pending)
	assert_true(ctx.state.voyage.announced)
	assert_eq(ctx.state.voyage.wind_speed, 7)
	assert_eq(ctx.state.player_fleet().ships[0].durability, 75)
	assert_eq(ctx.state.player_fleet().ships[0].max_durability, 79)
	assert_eq(ctx.rng.main.trace().size(), 1)
	assert_eq(ctx.rng.main.trace()[0].bound, 2)


## ACC-M08-WEATHER-C19
func test_hero_storm_loss_returns_game_over_before_expiry_and_later_ships() -> void:
	var ctx: FlowContext = context([{"expect": "show_text:ui:world.storm_fatal"}])
	ctx.state.voyage.anomaly = 1
	ctx.state.player_fleet().ships[0].durability = 1
	var world: WorldService = ctx.services.world
	var result: FlowResult = await world.run_weather(ctx)
	assert_eq(result.kind, FlowResult.Kind.GAME_OVER)
	assert_eq(result.value, 0x18)
	assert_eq(str(result.data["defeat_reason"]), "storm_sunk")
	assert_eq(ctx.rng.main.trace().size(), 1)
	assert_eq(ctx.state.voyage.wind_speed, 0, "致死早于OR风速7")


## ACC-M08-WEATHER-C16
func test_ashore_skips_damage_but_keeps_storm_expiry() -> void:
	var ctx: FlowContext = context([{"expect": "show_text:ui:world.weather_end"}])
	ctx.state.voyage.anomaly = 1
	ctx.state.voyage.landing_kind = 1
	var world: WorldService = ctx.services.world
	await world.run_weather(ctx)
	assert_eq(ctx.state.player_fleet().ships[0].durability, 80)
	assert_eq(ctx.rng.main.trace()[0].bound, 8)
	assert_eq(ctx.rng.main.trace()[1].bound, 155, "结束后同轮重新进入准入")


## ACC-M08-WEATHER-C05
func test_port_clears_only_anomaly_and_wind_calls_preserve_disease_flags() -> void:
	var ctx: FlowContext = context([])
	ctx.state.world.current_port_id = 0
	ctx.state.voyage.anomaly = 3
	ctx.state.voyage.rats = true
	ctx.state.voyage.scurvy = true
	var world: WorldService = ctx.services.world
	await world.run_weather(ctx)
	assert_eq(ctx.state.voyage.anomaly, 0)
	assert_true(ctx.state.voyage.rats)
	assert_true(ctx.state.voyage.scurvy)
	assert_eq(ctx.rng.main.trace().size(), 0)


## ACC-M08-WEATHER-C19
func test_environment_fatal_stops_voyage_before_requesting_input() -> void:
	var ctx: FlowContext = context([{"expect": "show_text:ui:world.storm_fatal"}])
	ctx.state.voyage.anomaly = 1
	ctx.state.player_fleet().ships[0].durability = 1
	var result: VoyageEnd = await VoyageFlow.run(ctx, ctx.services.voyage)
	assert_eq(result.flow_result.kind, FlowResult.Kind.GAME_OVER)
	assert_eq(result.flow_result.value, 0x18)
	assert_eq(ctx.state.calendar.tick, 0)
	assert_false(ctx.services.calendar.can_continue())


## ACC-M08-WEATHER-C11
func test_fixed_seed_admission_only_sets_pending_and_effect_waits_next_check() -> void:
	var ctx: FlowContext = context([{"expect": "show_text:ui:world.weather_begin"}])
	var world: WorldService = ctx.services.world
	world.weather_sample = Vector2i(128, 64)
	ctx.rng.main.seed_state = 25
	var result: FlowResult = await WorldWeatherFlow.admit(ctx, world)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(ctx.state.voyage.anomaly, 1)
	assert_true(ctx.state.voyage.announcement_pending)
	assert_false(ctx.state.voyage.announced)
	assert_eq(ctx.state.player_fleet().ships[0].durability, 80)
	var bounds: Array[int] = []
	var values: Array[int] = []
	for entry: RngTraceEntry in ctx.rng.main.trace():
		bounds.append(entry.bound)
		values.append(entry.value)
	# 独立LCG逐步算例：seed25 → R155=151、R11=4、R7=6。
	assert_eq(bounds, [155, 11, 7])
	assert_eq(values, [151, 4, 6])
	assert_eq(ctx.rng.main.seed_state, 860591500)
	await world.run_weather(ctx)
	assert_true(ctx.state.voyage.announced)
	assert_false(ctx.state.voyage.announcement_pending)
	assert_lt(ctx.state.player_fleet().ships[0].durability, 80)
	assert_eq(ctx.rng.main.trace().size(), 4)


## ACC-M08-WEATHER-C25
func test_cures_keep_other_flags_and_balm_always_consumes_one_draw() -> void:
	var ctx: FlowContext = context([])
	var world: WorldService = ctx.services.world
	ctx.state.voyage.anomaly = 3
	ctx.state.voyage.rats = true
	ctx.state.voyage.scurvy = true
	ctx.state.voyage.announcement_pending = true
	assert_true(world.apply_cure(&"balm", ctx.rng.main))
	assert_eq(ctx.state.voyage.anomaly, 3)
	assert_eq(ctx.state.voyage.balm_days, 10)
	assert_eq(ctx.rng.main.trace()[0].bound, 6)
	assert_true(world.apply_cure(&"rat_poison", ctx.rng.main))
	assert_false(ctx.state.voyage.rats)
	assert_true(ctx.state.voyage.scurvy)
	assert_true(world.apply_cure(&"lime_juice", ctx.rng.main))
	assert_false(ctx.state.voyage.scurvy)
	assert_eq(ctx.rng.main.trace().size(), 1)
	ctx.state.voyage.anomaly = 1
	assert_true(world.apply_cure(&"balm", ctx.rng.main))
	assert_eq(ctx.state.voyage.anomaly, 0)
	assert_true(ctx.state.voyage.announcement_pending)
	assert_eq(ctx.rng.main.trace().size(), 2)


## ACC-M08-WEATHER-C26
func test_midnight_clears_daily_byte_and_announcement_not_pending_or_disease() -> void:
	var ctx: FlowContext = context([])
	var world: WorldService = ctx.services.world
	ctx.state.daily.action_condition_1 = true
	ctx.state.daily.action_condition_2 = true
	ctx.state.daily.action_condition_64 = true
	ctx.state.daily.action_condition_128 = true
	ctx.state.voyage.announced = true
	ctx.state.voyage.announcement_pending = true
	ctx.state.voyage.rats = true
	ctx.state.voyage.balm_days = 1
	world.clear_daily_flags(ctx)
	assert_eq(ctx.state.daily.to_dict(), DailyState.new().to_dict())
	assert_false(ctx.state.voyage.announced)
	assert_true(ctx.state.voyage.announcement_pending)
	assert_true(ctx.state.voyage.rats)
	world.balm_daily(ctx)
	world.balm_daily(ctx)
	assert_eq(ctx.state.voyage.balm_days, 0)
	assert_eq(ctx.rng.main.trace().size(), 0)
	assert_false(world.apply_cure(&"unknown", ctx.rng.main))
	assert_eq(ctx.rng.main.trace().size(), 0)


## ACC-M08-NATION-C46
func test_nation_queries_are_live_and_missing_writers_skip_month_without_rng() -> void:
	var ctx: FlowContext = context([])
	var world: WorldService = ctx.services.world
	world.bind_domain_writers(null, null)
	var before: Dictionary = ctx.state.to_dict()
	Diagnostics.clear()
	world.nation_month(ctx.rng.main)
	world.nation_month(ctx.rng.main)
	assert_eq(Diagnostics.history().size(), 1)
	assert_eq(ctx.state.to_dict(), before)
	assert_eq(ctx.rng.main.trace().size(), 0)
	assert_eq(world.get_port_owner(0), 0)
	world.set_port_owner(0, 1, &"test")
	assert_eq(world.get_port_owner(0), 1)
	assert_eq(world.get_relation(0, 1), 0)
	assert_not_null(world.get_national_info(0))
	assert_not_null(GameState.from_dict(ctx.state.to_dict()))


func add_captained_ship(ctx: FlowContext, slot: int, captain_id: int, generic: bool) -> int:
	var ship: Ship = Ship.from_dict(ctx.state.ships[0].to_dict())
	ship.uid = 9000 + slot
	ctx.state.ships.append(ship)
	var inventory: ShipInventory = ShipInventory.from_dict(ctx.state.inventories[0].to_dict())
	inventory.ship_uid = ship.uid
	inventory.captain_id = captain_id
	ctx.state.inventories.append(inventory)
	var desc: FleetShip = FleetShip.from_dict(ctx.state.player_fleet().ships[0].to_dict())
	desc.slot = slot
	desc.ship_uid = ship.uid
	ctx.state.player_fleet().ships.append(desc)
	var captain: Person = ctx.state.person(captain_id)
	captain.portrait_selector = 0xc000 if generic else 0
	captain.luck = 0
	captain.seamanship = 100
	captain.post = Person.Post.CAPTAIN
	ctx.state.party.person_ids[slot] = captain_id
	return ship.uid


## ACC-M08-WEATHER-C08
func test_missing_ship_scans_slots_and_draws_for_named_before_generic_loss() -> void:
	var ctx: FlowContext = context([{"expect": "show_text:ui:world.ship_missing"}])
	ctx.state.party.person_ids.fill(-1)
	# 故意逆序插入，必须仍先槽1具名（抽但不失踪）、再槽2generic。
	var generic_uid: int = add_captained_ship(ctx, 2, 2, true)
	var named_uid: int = add_captained_ship(ctx, 1, 1, false)
	var rng: TestSequenceRng = TestSequenceRng.new([99, 99])
	ctx.rng.main = rng
	await WorldWeatherFlow.missing_ship(
		ctx, ctx.services.world as WorldService, SupplyRules.active(ctx.state)
	)
	assert_eq(rng.bounds, [100, 100])
	assert_not_null(ctx.state.ship(named_uid))
	assert_null(ctx.state.ship(generic_uid))
	assert_eq(ctx.state.party.person_ids[1], 1)
	assert_eq(ctx.state.party.person_ids[2], -1)


class WarningRecorder:
	extends ScriptedInteraction
	var shown: Array[Array] = []

	func show_text(ref: TextRef) -> Choice:
		shown.append(ref.args.duplicate())
		return Choice.new()


## ACC-M08-WEATHER-C12
func test_admission_warning_tie_chooses_navigator_and_no_officer_skips_r100() -> void:
	for officers: bool in [true, false]:
		var ctx: FlowContext = context([])
		ctx.state.party.person_ids.fill(-1)
		ctx.state.person(0).luck = 0
		ctx.state.inventories[0].figurehead = 0
		if officers:
			ctx.state.party.person_ids[0] = 1
			ctx.state.party.person_ids[1] = 2
			ctx.state.person(1).post = Person.Post.FIRST_MATE
			ctx.state.person(2).post = Person.Post.CHIEF_NAVIGATOR
			for id: int in [1, 2]:
				ctx.state.person(id).luck = 0
				ctx.state.person(id).intuition = 70
				ctx.state.person(id).knowledge = 80
		var draws: Array[int] = [154, 10, 6]
		if officers:
			draws.append(70)
		var rng: TestSequenceRng = TestSequenceRng.new(draws)
		ctx.rng.main = rng
		var recorder: WarningRecorder = WarningRecorder.new([], fail_test)
		ctx.ui = UiPort.new(recorder, ctx.rng)
		var world: WorldService = ctx.services.world
		world.weather_sample = Vector2i(128, 64)
		await WorldWeatherFlow.admit(ctx, world)
		assert_eq(rng.bounds, [155, 11, 7, 100] if officers else [155, 11, 7])
		assert_eq(recorder.shown.size(), 1 if officers else 0)
		if officers:
			var speaker: int = recorder.shown[0][1]
			assert_eq(speaker, 2)


## ACC-M08-WEATHER-C07
func test_admission_luck_uses_all_roster_mates_and_navigators_not_only_last() -> void:
	for post: Person.Post in [Person.Post.FIRST_MATE, Person.Post.CHIEF_NAVIGATOR]:
		var ctx: FlowContext = context([])
		ctx.state.party.person_ids.fill(-1)
		ctx.state.person(0).luck = 0
		for id: int in [1, 2]:
			ctx.state.party.person_ids[id - 1] = id
			ctx.state.person(id).post = post
		ctx.state.person(1).luck = 100
		ctx.state.person(2).luck = 0
		var rng: TestSequenceRng = TestSequenceRng.new([150])
		ctx.rng.main = rng
		var world: WorldService = ctx.services.world
		world.weather_sample = Vector2i(128, 64)
		await WorldWeatherFlow.admit(ctx, world)
		assert_eq(rng.bounds, [155])
		assert_eq(ctx.state.voyage.anomaly, 0)


## ACC-M08-WEATHER-C20
func test_nonhero_storm_named_rescue_generic_loss_and_zero_strength_clear_active() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "show_text:ui:world.storm_lost"},
			{"expect": "show_text:ui:world.storm_rescued"},
			{"expect": "show_text:ui:world.storm_lost"}
		]
	)
	ctx.state.party.person_ids.fill(-1)
	var named_uid: int = add_captained_ship(ctx, 1, 1, false)
	var generic_uid: int = add_captained_ship(ctx, 2, 2, true)
	ctx.state.player_fleet().ships[0].activity = 0
	ctx.services.fleet.descriptor(named_uid).durability = 1
	ctx.services.fleet.descriptor(generic_uid).durability = 1
	ctx.state.player_fleet().status_condition_0 = true
	var rng: TestSequenceRng = TestSequenceRng.new([0, 1])
	ctx.rng.main = rng
	var result: FlowResult = await WorldWeatherFlow.storm(ctx, ctx.services.world as WorldService)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(rng.bounds, [2, 2])
	assert_null(ctx.state.ship(named_uid))
	assert_null(ctx.state.ship(generic_uid))
	assert_eq(ctx.state.person(1).post, Person.Post.UNASSIGNED)
	assert_eq(ctx.state.party.person_ids[1], 1)
	assert_eq(ctx.state.party.person_ids[2], -1)
	assert_eq(ctx.state.player_fleet().strength, 0)
	assert_false(ctx.state.player_fleet().status_condition_0)


## ACC-M08-WEATHER-C21
func test_missing_weather_service_and_ship_type_warn_and_skip_this_weather() -> void:
	var ctx: FlowContext = context([])
	ctx.services.fleet = null
	Diagnostics.clear()
	var result: FlowResult = await WorldWeatherFlow.run(ctx, ctx.services.world as WorldService)
	assert_eq(result.kind, FlowResult.Kind.OK)
	var code: StringName = Diagnostics.history()[0].code
	assert_eq(code, &"world.weather_fleet_unwired")
	ctx = context([])
	ctx.state.ships[0].type_id = 99999
	Diagnostics.clear()
	result = await WorldWeatherFlow.storm(ctx, ctx.services.world as WorldService)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_true(
		Diagnostics.history().any(
			func(entry: Dictionary) -> bool: return entry.code == &"world.storm_ship_type_missing"
		)
	)
	assert_eq(ctx.rng.main.trace().size(), 0)


## ACC-M08-WEATHER-C21
func test_invalid_strength_writer_diagnoses_without_mutating_fleet() -> void:
	var ctx: FlowContext = context([])
	var before: Dictionary = ctx.state.player_fleet().to_dict()
	Diagnostics.clear()
	ctx.services.fleet.set_weather_strength(256, true)
	assert_eq(ctx.state.player_fleet().to_dict(), before)
	assert_eq(Diagnostics.history().size(), 1)


## ACC-M04-CLOCK-C14、TIME-1：港内建筑行动前同样过环境门（中文204FC..2050E），只刷风流不走海上日入口。
func test_port_action_gate_redraws_wind_on_twelve_tick_boundary() -> void:
	var ctx: FlowContext = context([])
	ctx.state.world.current_port_id = 0
	ctx.state.voyage.anomaly = 0
	ctx.state.calendar.tick = 0
	ctx.services.calendar.on_new_game_resume()
	ctx.state.calendar.tick = 13
	var skipped: FlowResult = await ctx.services.calendar.prepare_action(ctx, false)
	assert_eq(skipped.kind, FlowResult.Kind.OK)
	assert_eq(ctx.rng.main.trace().size(), 0, "起点0且非12倍数时刻不抽")
	ctx.state.calendar.tick = 12
	var drawn: FlowResult = await ctx.services.calendar.prepare_action(ctx, false)
	assert_eq(drawn.kind, FlowResult.Kind.OK)
	assert_gt(ctx.rng.main.trace().size(), 0, "港内同样重抽风")
	assert_eq(ctx.state.voyage.anomaly, 0)
	var environments: int = 0
	for event: GameEvent in ctx.events.history():
		if event.type == &"time.environment":
			environments += 1
		assert_ne(event.type, &"time.periodic_step", "港内不走海上日入口")
	assert_eq(environments, 1)


## ACC-M08-WEATHER-C14
## 中文1F17A：暴风雨来临由副官优先的说话者说，该人 +2F bit08 置位改说 353，清位说 352。
func test_announcement_uses_speaker_alternate_variant() -> void:
	for alternate: bool in [false, true]:
		var ctx: FlowContext = context([{"expect": "show_text:ui:world.weather_begin"}])
		ctx.state.party.person_ids[0] = ctx.state.player.hero_id
		var speaker: Person = ctx.state.person(ctx.state.player.hero_id)
		speaker.alternate_speech = alternate
		ctx.state.voyage.anomaly = 1
		ctx.state.voyage.announcement_pending = true
		var world: WorldService = ctx.services.world
		await world.run_weather(ctx)
		var ui: ScriptedInteraction = ctx.ui._interaction
		var shown: TextRef = ui.texts[0]
		var code: int = shown.args[0]
		assert_eq(code, 353 if alternate else 352)


## ACC-M08-WEATHER-C14
## 1EA0B/1EF33/1F042/1F0BC 成对句 +1；1F120 雾散 364 与获救 809 没有另一句；无说话者不改。
func test_advisor_message_pairs_and_fixed_lines() -> void:
	var ctx: FlowContext = context([])
	var speaker: Person = ctx.state.person(ctx.state.player.hero_id)
	speaker.alternate_speech = true
	for base: int in [336, 352, 354, 356, 358, 360, 362]:
		assert_eq(WorldWeatherFlow.advisor_message(ctx.state, speaker.id, base), base + 1)
	for fixed: int in [364, 809]:
		assert_eq(WorldWeatherFlow.advisor_message(ctx.state, speaker.id, fixed), fixed)
	assert_eq(WorldWeatherFlow.advisor_message(ctx.state, -1, 352), 352)
	speaker.alternate_speech = false
	assert_eq(WorldWeatherFlow.advisor_message(ctx.state, speaker.id, 358), 358)
