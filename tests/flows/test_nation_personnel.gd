# 需求：REQ-M08-NATION   验收：ACC-M08-NATION
extends GutTest


func context(with_names: bool = true) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	if with_names:
		var rows: Array[Dictionary] = []
		var entries: Dictionary = {}
		for pair: int in 96:
			var first: String = "dos-zh:NAME.TBL:byte:%08X" % (pair * 26)
			var last: String = "dos-zh:NAME.TBL:byte:%08X" % (pair * 26 + 13)
			rows.append({"nation": pair / 16, "candidate": pair % 16, "first": first, "last": last})
			entries[first] = {"text": "first%d" % pair}
			entries[last] = {"text": "last%d" % pair}
		var accepted: bool = data.call("_load_name_parts", {"entries": entries, "name_parts": rows})
		assert_true(accepted)
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	return FlowContext.new(
		state,
		data,
		ScriptedInteraction.new([], fail_test),
		events,
		Services.for_state(state, data, events)
	)


## ACC-M07-PEOPLE-C36、ACC-M08-NATION-C35
func test_regeneration_independent_draw_order_and_save_roundtrip() -> void:
	assert_true(ResourceLoader.exists("res://core/flows/world/nation_personnel.gd"))
	if not ResourceLoader.exists("res://core/flows/world/nation_personnel.gd"):
		return
	var script: GDScript = load("res://core/flows/world/nation_personnel.gd")
	var oracle: Dictionary = JSON.parse_string(
		PackFiles.read_text("res://tests/oracles/world/nation_vectors.json")
	)
	for row: Dictionary in oracle.regeneration_vectors:
		var ctx: FlowContext = context()
		var person: Person = ctx.state.person(6)
		person.nav_level = row.old_nav
		person.battle_level = row.old_battle
		ctx.rng.main.seed_state = row.seed
		ctx.rng.main.set_trace(true)
		var accepted: bool = script.call("regenerate", ctx, 6, 0, 2, ctx.rng.main)
		assert_true(accepted)
		var first: int = row.first
		var last: int = row.last
		assert_eq(person.first_name_text_id, String(ctx.data.name_part(0, first, false)))
		assert_eq(person.last_name_text_id, String(ctx.data.name_part(0, last, true)))
		var expected: Array[int] = []
		var raw: Array = row.attributes
		expected.assign(raw)
		assert_eq(
			[
				person.leadership,
				person.seamanship,
				person.knowledge,
				person.intuition,
				person.courage,
				person.swordplay,
				person.charm,
				person.luck
			],
			expected
		)
		var age: int = row.age
		var nav: int = row.nav
		var battle: int = row.battle
		var portrait: int = row.portrait
		var after: int = row.after
		assert_eq(
			[person.age, person.nav_level, person.battle_level, person.portrait_selector],
			[age, nav, battle, portrait]
		)
		assert_eq([person.nav_exp, person.battle_exp], [0, 0])
		assert_eq(ctx.rng.main.seed_state, after)
		var bounds: Array[int] = []
		for draw: RngTraceEntry in ctx.rng.main.trace():
			var bound: int = draw.bound
			bounds.append(bound)
		var expected_bounds: Array[int] = []
		var raw_bounds: Array = row.bounds
		expected_bounds.assign(raw_bounds)
		assert_eq(bounds, expected_bounds)
		var flags: int = row.personality
		assert_eq(person.affinity_group, flags & 3)
		assert_eq(person.pub_visible, bool(flags & 16))
		assert_eq(person.guard_roll_variant, bool(flags & 128))
		var skill_bits: int = row.skills
		for index: int in NationPersonnel.SKILLS.size():
			assert_eq(
				person.skills.has(NationPersonnel.SKILLS[index]), bool(skill_bits & (1 << index))
			)
		assert_not_null(GameState.from_dict(ctx.state.to_dict()))


## ACC-M08-NATION-C37
func test_missing_name_catalog_has_no_random_or_write() -> void:
	var ctx: FlowContext = context(false)
	var before: Dictionary = ctx.state.person(6).to_dict()
	var seed: int = ctx.rng.main.seed_state
	assert_false(NationPersonnel.regenerate(ctx, 6, 0, 2, ctx.rng.main))
	assert_eq(ctx.rng.main.seed_state, seed)
	assert_eq(ctx.state.person(6).to_dict(), before)


## ACC-M08-NATION-C36
func test_duplicate_unused_name_retries_both_halves_and_keeps_post() -> void:
	var ctx: FlowContext = context()
	var unused: Person = ctx.state.person(7)
	unused.fleet_interaction_eligible = false
	unused.first_name_text_id = ctx.data.name_part(0, 0, false)
	unused.last_name_text_id = ctx.data.name_part(0, 0, true)
	var target: Person = ctx.state.person(6)
	target.post = Person.Post.CAPTAIN
	var rng: TestSequenceRng = TestSequenceRng.new([0, 0, 1, 2])
	assert_true(NationPersonnel.regenerate(ctx, 6, 0, 2, rng))
	assert_eq(rng.bounds.slice(0, 5), [16, 16, 16, 16, 16])
	assert_eq(target.first_name_text_id, String(ctx.data.name_part(0, 1, false)))
	assert_eq(target.last_name_text_id, String(ctx.data.name_part(0, 2, true)))
	assert_eq(target.post, Person.Post.CAPTAIN, "1D7CE不清post")


## ACC-M08-NATION-C38
func test_monthly_uses_fleet_flag_not_post_and_personality_before_nation() -> void:
	var ctx: FlowContext = context()
	for row: Person in ctx.state.persons:
		row.fleet_interaction_eligible = true
		row.stationary_unemployed = true
	var target: Person = ctx.state.person(6)
	target.fleet_interaction_eligible = false
	target.post = Person.Post.CAPTAIN
	var rng: TestSequenceRng = TestSequenceRng.new([0, 1, 2])
	NationPersonnel.monthly(ctx, rng)
	assert_eq(rng.bounds.slice(0, 3), [3, 3, 6])
	assert_eq(rng.bounds[-1], 42)
	assert_eq(target.nation_id, 2)
	assert_eq(target.affinity_group, 1)
	assert_eq(target.post, Person.Post.CAPTAIN)
	assert_eq(target.fleet_link, Person.FleetLink.NONE)
	target.port_id = 0
	rng = TestSequenceRng.new([0, 4])
	NationPersonnel.monthly(ctx, rng)
	assert_eq(rng.bounds, [3, 5])
	assert_eq(target.port_id, 2, "post仍captain也按fleetFF移动")
	assert_not_null(GameState.from_dict(ctx.state.to_dict()))


## ACC-M08-NATION-C37
func test_missing_names_skips_only_regeneration_and_keeps_later_movement() -> void:
	var ctx: FlowContext = context(false)
	for row: Person in ctx.state.persons:
		row.fleet_interaction_eligible = true
		row.stationary_unemployed = true
	ctx.state.person(6).fleet_interaction_eligible = false
	var moving: Person = ctx.state.person(7)
	moving.stationary_unemployed = false
	moving.fleet_link = Person.FleetLink.NONE
	moving.port_id = 10
	var rng: TestSequenceRng = TestSequenceRng.new([0, 4])
	NationPersonnel.monthly(ctx, rng)
	assert_eq(rng.bounds, [3, 5])
	assert_eq(moving.port_id, 12)
	assert_false(ctx.state.person(6).fleet_interaction_eligible)


## ACC-M08-NATION-C37
func test_missing_names_diagnoses_once_per_world_session() -> void:
	var ctx: FlowContext = context(false)
	for row: Person in ctx.state.persons:
		row.fleet_interaction_eligible = false
	Diagnostics.clear()
	NationPersonnel.monthly(ctx, ctx.rng.main)
	NationPersonnel.monthly(ctx, ctx.rng.main)
	var count: int = 0
	for row: Dictionary in Diagnostics.history():
		if row.code == &"world.regeneration_inputs_missing":
			count += 1
	assert_eq(count, 1)
