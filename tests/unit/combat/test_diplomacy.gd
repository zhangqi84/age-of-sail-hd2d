# 需求：REQ-M10-RESULT   验收：ACC-M10-RESULT
extends GutTest


## ACC-M10-RESULT-C12
func test_classification_order_and_permit_gate() -> void:
	assert_eq(DiplomacyRules.classify(false, 30, true, true, true), 0)
	assert_eq(DiplomacyRules.classify(true, 40, false, false, false), 2)
	assert_eq(DiplomacyRules.classify(true, 40, true, false, false), 3)
	assert_eq(DiplomacyRules.classify(true, 40, true, true, false), 4)
	assert_eq(DiplomacyRules.classify(true, 60, true, true, false), 5)
	assert_eq(DiplomacyRules.classify(true, 60, true, true, true), 6)


## ACC-M10-RESULT-C11
func test_fame_wrap_precedes_cap_and_uses_two_distinct_level_caps() -> void:
	assert_eq(DiplomacyRules.fame(0, 40, 3, 4), 5600)
	assert_eq(DiplomacyRules.fame(65000, 40, 3, 4), 5064)
	assert_eq(DiplomacyRules.fame(49000, 40, 3, 4), 50000)


## ACC-M10-RESULT-C13
func test_friendship_integer_ratios_and_same_nation_double_debit() -> void:
	assert_eq(DiplomacyRules.target_friendship(100, 4, 0), 99)
	assert_eq(DiplomacyRules.target_friendship(100, 5, 4), 58)
	assert_eq(DiplomacyRules.home_friendship(100, 5, 4, false), 91)
	assert_eq(DiplomacyRules.home_friendship(100, 4, 4, false), 136)
	assert_eq(DiplomacyRules.home_friendship(186, 4, 4, false), 200)
	assert_eq(DiplomacyRules.home_friendship(90, 0, 0, true), 80)


func fixture(home: int = 0, answers: Array[Dictionary] = []) -> BattleSession:
	var session: BattleSession = CombatFixture.session(answers, fail_test)
	session.services.story = StoryService.new()
	session.state.person(session.state.player.hero_id).nation_id = home
	session.state.nations.clear()
	for id: int in 7:
		var row: NationState = NationState.new()
		row.id = id
		row.relations.assign([50, 50, 50, 50, 50, 50, 50])
		row.blockaded.assign([false, false, false, false, false, false, false])
		row.allied.assign([false, false, false, false, false, false, false])
		row.target_nation = -1
		session.state.nations.append(row)
	var fame: HeroFame = HeroFame.new()
	fame.id = session.state.player.hero_id
	fame.relations.assign([100, 100, 100, 100, 100, 100, 100])
	fame.rank = 3
	session.state.hero_fame.assign([fame])
	return session


## ACC-M10-RESULT-C04、ACC-M10-RESULT-C14
func test_cancel_code_eight_still_consumes_diplomacy_in_order() -> void:
	var session: BattleSession = fixture()
	var expected: GameRng = GameRng.create_main(session.ctx.rng.main.seed_state)
	var relation: int = 50 - expected.roll(5, &"test") - 3
	var target: int = 100 - expected.roll(5, &"test") - 10
	var home: int = 100 + expected.roll(5, &"test") + 5
	await DiplomacyFlow.run(session, 8)
	assert_eq((session.services.world as WorldService).get_relation(0, 1), relation)
	assert_eq((session.services.world as WorldService).get_relation(1, 0), relation)
	assert_eq(session.state.hero_fame[0].relations[1], target)
	assert_eq(session.state.hero_fame[0].relations[0], home)
	assert_eq(session.ctx.rng.main.seed_state, expected.seed_state)


## ACC-M10-RESULT-C15
func test_same_nation_exile_changes_nationality_not_affinity_and_resets_only_public() -> void:
	var session: BattleSession = fixture(
		1, [{"expect": "show_text:dos-zh:MESSAGE.DAT:byte:00003F3A"}]
	)
	var hero: Person = session.state.person(session.state.player.hero_id)
	hero.affinity_group = 4
	session.state.hero_fame[0].relations[1] = 42
	session.state.story.public_phase = 0x203
	session.state.story.personal_phase = 0x405
	for index: int in range(15, 20):
		StoryVars.new(session.state.story, "public").set_flag("flag_%d" % index, true)
	await DiplomacyFlow.run(session, 8)
	assert_eq(hero.nation_id, 6)
	assert_eq(hero.affinity_group, 4)
	assert_eq(session.state.hero_fame[0].rank, 0)
	assert_eq(session.state.story.public_phase, 0)
	assert_eq(session.state.story.personal_phase, 0x405)
	for index: int in range(15, 20):
		assert_eq(
			StoryVars.new(session.state.story, "public").flag("flag_%d" % index), index in [15, 19]
		)


## ACC-M10-RESULT-C14
func test_odd_outcome_has_no_diplomatic_writes_or_random() -> void:
	var session: BattleSession = fixture()
	var before: Dictionary = session.state.to_dict()
	await DiplomacyFlow.run(session, 9)
	assert_eq(session.state.to_dict(), before)
