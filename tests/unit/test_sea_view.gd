# 需求：REQ-M05-NAV   验收：ACC-M05-NAV
extends GutTest


## ACC-M05-NAV-C29
func test_initialize_and_strict_one_cell_scroll_keep_world_coordinates() -> void:
	assert_eq(SeaViewRules.initialize(Vector2i(720, 0)), Vector2i(720, 0))
	assert_eq(SeaViewRules.initialize(Vector2i(2159, 1079)), Vector2i(2136, 1056))
	assert_eq(SeaViewRules.follow(Vector2i(100, 100), Vector2i(116, 106), 5), Vector2i(100, 100))
	assert_eq(SeaViewRules.follow(Vector2i(100, 100), Vector2i(117, 105), 5), Vector2i(101, 99))
	assert_eq(SeaViewRules.follow(Vector2i(720, 1056), Vector2i(700, 1079), 5), Vector2i(720, 1056))


## ACC-M05-NAV-C29
func test_radius_multiplies_word_before_max_and_caps_before_telescope() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	state.player_fleet().ships[0].crew = 1000
	state.inventories[0].secondary_crew_percent = 66
	assert_eq(SeaViewRules.lookout_range(state, false), 4)  # WORD(66000)=464。
	assert_eq(SeaViewRules.lookout_range(state, true), 8)
	state.inventories[0].secondary_crew_percent = 65
	assert_eq(SeaViewRules.lookout_range(state, true), 24)
