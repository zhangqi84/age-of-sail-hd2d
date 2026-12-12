# 需求：REQ-M05-CITY、REQ-M07-PEOPLE   验收：ACC-M05-CITY、ACC-M07-PEOPLE
# #317 队形交换计划（2571B）、酬金发言人（9010）与忠诚上调（25C2A）。
extends GutTest


## ACC-M05-CITY
func test_swap_plan_follows_original_pointer_update_with_slot_holes() -> void:
	var plan: Array[Vector2i] = FormationRules.swap_plan([0, 2, 3], [3, 0, 2])
	assert_eq(plan, [Vector2i(0, 3), Vector2i(2, 3)] as Array[Vector2i])
	assert_eq(FormationRules.remaining([0, 2, 3], [3]), [0, 2] as Array[int])
	assert_true(FormationRules.swap_plan([0, 1], [0, 1]).is_empty())


## ACC-M07-PEOPLE
func test_speaker_priority_and_last_member_fallback() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	state.party.person_ids.fill(-1)
	assert_eq(WageRules.speaker(state), -1)
	state.party.person_ids[0] = 5
	state.party.person_ids[3] = 6
	state.person(5).post = Person.Post.UNEMPLOYED
	state.person(6).post = Person.Post.UNEMPLOYED
	assert_eq(WageRules.speaker(state), 6, "都不匹配时为最后检查到的非空槽")
	state.person(5).post = Person.Post.CAPTAIN
	state.person(6).post = Person.Post.CHIEF_NAVIGATOR
	assert_eq(WageRules.speaker(state), 6, "航海长先于船长")
	state.person(5).post = Person.Post.ACCOUNTANT
	assert_eq(WageRules.speaker(state), 5)


## ACC-M07-PEOPLE
func test_raised_loyalty_uses_unsigned_division_and_caps_at_100() -> void:
	assert_eq(WageRules.raised_loyalty(50, 100, 200), 70)
	assert_eq(WageRules.raised_loyalty(50, 100, 104), 50)
	assert_eq(WageRules.raised_loyalty(79, 0, 2000), 100)
