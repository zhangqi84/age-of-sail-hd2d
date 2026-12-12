# 需求：REQ-M07-PEOPLE   验收：ACC-M07-PEOPLE
extends GutTest


## ACC-M07-PEOPLE-C08
func test_frozen_growth_boundaries_and_draw_counts() -> void:
	var oracle: Dictionary = JSON.parse_string(
		PackFiles.read_text("res://tests/oracles/fleet/growth.json")
	)
	var cases: Array = oracle["cases"]
	for raw: Array in cases:
		var row: Array[int] = []
		row.assign(raw)
		for kind: StringName in [&"navigation", &"battle"]:
			var person: Person = Person.new()
			person.nav_level = row[0]
			person.battle_level = row[0]
			person.nav_exp = row[1]
			person.battle_exp = row[1]
			var rng: GameRng = GameRng.create_main(1)
			rng.set_trace(true)
			assert_eq(GrowthRules.add(person, kind, int(row[2]), rng), int(row[5]))
			assert_eq(
				person.nav_level if kind == &"navigation" else person.battle_level, int(row[3])
			)
			assert_eq(person.nav_exp if kind == &"navigation" else person.battle_exp, int(row[4]))
			var count: int = row[6] + (row[7] if kind == &"navigation" else row[8] + row[9])
			assert_eq(rng.trace().size(), count)


## ACC-M07-PEOPLE-C08
func test_capped_attributes_still_consume_ordered_rng() -> void:
	var person: Person = Person.new()
	person.nav_level = 1
	for field: StringName in GrowthRules.ATTRIBUTES:
		person.set(field, 100)
	var rng: GameRng = GameRng.create_main(9)
	rng.set_trace(true)
	GrowthRules.add(person, &"navigation", 150, rng)
	assert_eq(rng.trace().size(), 7)
	for field: StringName in GrowthRules.ATTRIBUTES:
		var value: int = person.get(field)
		assert_eq(value, 100)
	assert_eq(rng.trace()[0].tag, &"growth.common.leadership")
	assert_eq(rng.trace()[3].tag, &"growth.common.intuition")
	assert_eq(rng.trace()[6].tag, &"growth.navigation.knowledge")


## ACC-M07-PEOPLE-C07
func test_quote_uses_unsigned_min_after_signed_division() -> void:
	var rng: GameRng = GameRng.create_main(0)
	var expected_rng: GameRng = GameRng.create_main(0)
	# 0x8000 / 400=-81，再+R3+1转u16，所以无符号min返回20，不产生负工资。
	assert_eq(WageRules.quote(0x8000, rng), 200)
	expected_rng.roll(3, &"test")
	assert_eq(rng.seed_state, expected_rng.seed_state)


## ACC-M07-PEOPLE-C06、ACC-M07-PEOPLE-C23
func test_hire_precheck_rejects_without_rng_and_ties_choose_first() -> void:
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	var person: Person = state.person(1)
	person.post = Person.Post.UNEMPLOYED
	person.loyalty = 30
	var rng: GameRng = GameRng.create_main(8)
	assert_eq(WageRules.precheck(state, person.id, true), 141)
	assert_eq(rng.seed_state, 8)
	person.loyalty = 31
	state.party.person_ids.fill(1)
	assert_eq(WageRules.precheck(state, person.id, false), 140)
	person.leadership = 80
	person.seamanship = 80
	person.luck = 100
	assert_eq(WageRules.best_attribute(person, false), &"leadership")
	assert_eq(WageRules.best_attribute(person, true), &"luck")


## ACC-M07-PEOPLE-C07、ACC-M07-PEOPLE-C16、ACC-M07-PEOPLE-C29
func test_payroll_counts_duplicate_slots_and_keeps_arrears() -> void:
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	state.party.person_ids.fill(-1)
	state.party.wages_tens.fill(0)
	state.party.person_ids[0] = 1
	state.party.person_ids[2] = 1
	state.party.wages_tens[0] = 3
	state.party.wages_tens[2] = 4
	state.party.wages_tens[1] = 99
	state.person(0).leadership = 10
	var person: Person = state.person(1)
	for field: StringName in GrowthRules.ATTRIBUTES:
		person.set(field, 0)
	person.luck = 30
	person.loyalty = 90
	assert_eq(WageRules.total(state.party), 70)
	WageRules.apply_personnel(state, false)
	assert_true(person.wage_arrears)
	assert_eq(person.loyalty, 64)
	person.loyalty = 100
	WageRules.apply_personnel(state, true)
	assert_eq(person.loyalty, 100)
	assert_true(person.wage_arrears)
