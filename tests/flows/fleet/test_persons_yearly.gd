# 需求：REQ-M04-CLOCK、REQ-M04-COST、REQ-M07-PEOPLE   验收：ACC-M04-CLOCK、ACC-M07-PEOPLE、ACC-X-RNG-BOUND
extends GutTest


## ACC-M07-PEOPLE-C01
func test_yearly_step_ages_every_person_and_preserves_rng() -> void:
	var ctx: FlowContext = _context()
	var extra: Person = Person.new()
	extra.id = 901
	extra.age = 255
	ctx.state.persons.append(extra)
	for person: Person in ctx.state.persons:
		if person != extra:
			person.age = 10
	ctx.state.persons[0].post = Person.Post.ADMIRAL
	ctx.state.persons[1].post = Person.Post.UNEMPLOYED
	ctx.state.persons[1].fleet_link = Person.FleetLink.NONE
	ctx.state.persons[2].post = Person.Post.ADMIRAL
	ctx.state.persons[2].fleet_uid = 9000
	var before_rng: Dictionary = _rng_state(ctx)
	var result: FlowResult = await PeriodicFlow.new().run(ctx, PeriodicFlow.YEARLY_STEPS)
	assert_eq(result.kind, FlowResult.Kind.OK)
	for person: Person in ctx.state.persons:
		assert_eq(person.age, 0 if person == extra else 11, "人物 %d" % person.id)
	assert_eq(_rng_state(ctx), before_rng)
	var steps: Array[String] = []
	for event: GameEvent in ctx.events.history():
		if event.type == &"time.periodic_step":
			steps.append(event.data["step"])
			var skipped: bool = event.data["skipped"]
			assert_false(skipped)
	assert_eq(steps, ["fleet.persons_yearly", "calendar.pub_yearly"])
	for warning: Dictionary in Diagnostics.history():
		var details: Dictionary = warning["data"]
		var missing_yearly: bool = (
			warning["code"] == &"time.step_unwired"
			and details.get("step") == &"fleet.persons_yearly"
		)
		assert_false(missing_yearly)


## ACC-M04-CLOCK-C07、ACC-M07-PEOPLE-C04、ACC-M04-CLOCK-C02
func test_retirement_ages_people_and_pub_before_game_over() -> void:
	var ctx: FlowContext = _context()
	ctx.state.persons[0].age = 255
	var pub: PubNpc = PubNpc.new()
	pub.age = 255
	ctx.state.pub_npcs = [pub]
	ctx.state.calendar.year_offset = 52
	ctx.state.calendar.month = 11
	ctx.state.calendar.day = 30
	ctx.state.calendar.tick = 71
	var before_rng: Dictionary = _rng_state(ctx)
	var result: FlowResult = await ctx.services.calendar.run_advance(
		ctx, ActionCost.make(ActionCost.Kind.CUSTOM, 1, &"test.retirement")
	)
	assert_eq(result.kind, FlowResult.Kind.GAME_OVER)
	assert_eq(result.value, 0x10)
	assert_eq(ctx.state.calendar.year_offset, 53)
	assert_eq(ctx.state.persons[0].age, 0)
	assert_eq(pub.age, 0)
	assert_eq(_rng_state(ctx), before_rng)


## ACC-M07-PEOPLE-C01、ACC-M07-PEOPLE-C03、ACC-M04-COST-C07
func test_yearly_callback_changes_only_ages_without_events() -> void:
	var ctx: FlowContext = _context()
	ctx.state.persons[0].age = 10
	var expected: Dictionary = ctx.state.to_dict()
	expected["persons"][0]["age"] = 11
	for index: int in range(1, ctx.state.persons.size()):
		expected["persons"][index]["age"] = 1
	var result: FlowResult = await PeriodicFlow.new().run(ctx, [&"fleet.persons_yearly"])
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(ctx.state.to_dict(), expected)
	assert_eq(ctx.events.history().size(), 1, "只有调度器既有的步骤事件")
	assert_eq(ctx.events.history()[0].type, &"time.periodic_step")


func _context() -> FlowContext:
	Diagnostics.clear()
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	state.world.current_port_id = 0
	for person: Person in state.persons:
		person.age = 0
	state.rng.main.seed_state = 123
	state.rng.story.seed_state = 456
	state.rng.ext.seed_state = 789
	var events: EventBus = EventBus.new()
	var services: Services = Services.new()
	services.fleet = FleetService.new(state, null, events)
	services.calendar = CalendarService.new(state)
	return FlowContext.new(state, null, ScriptedInteraction.new([], fail_test), events, services)


func _rng_state(ctx: FlowContext) -> Dictionary:
	return {
		"main": ctx.rng.main.seed_state,
		"story": ctx.rng.story.seed_state,
		"ext": ctx.rng.ext.seed_state
	}
