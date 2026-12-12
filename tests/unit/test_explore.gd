# 需求：REQ-M08-EXPLORE   验收：ACC-M08-EXPLORE
extends GutTest


## ACC-M08-EXPLORE-C21
func test_search_uses_low_friendship_byte_and_wraps_final_score() -> void:
	assert_eq(ExploreRules.search_score(100, 100, 0), 50)
	assert_eq(ExploreRules.search_score(99, 99, 0), 48)
	assert_eq(ExploreRules.search_score(100, 100, 255), 49)
	assert_eq(ExploreRules.search_score(100, 100, 256), 50)


## ACC-M08-EXPLORE-C22
## ACC-M08-EXPLORE-C24
func test_chinese_casualty_percentage_and_unsigned_charm_underflow() -> void:
	assert_eq(ExploreRules.casualty_percent(0, 0), 50)
	assert_eq(ExploreRules.casualty_percent(50, 25), 25)
	assert_eq(ExploreRules.casualty_percent(100, 25), 0)
	assert_eq(ExploreRules.plunder_charm(0), 254)
	assert_eq(ExploreRules.plunder_charm(1), 255)
	assert_eq(ExploreRules.plunder_charm(49), 47)
	assert_eq(ExploreRules.plunder_charm(50), 50)
	assert_eq(ExploreRules.plunder_charm(51), 50)


## ACC-M08-EXPLORE-C25
## ACC-M08-EXPLORE-C27
func test_water_discards_fraction_even_zero_confirmation_and_repair_rounds_up() -> void:
	assert_eq(ExploreRules.water_after(19, 0), 10)
	assert_eq(ExploreRules.water_after(19, 2), 30)
	assert_eq(ExploreRules.water_after(65535, 0), 0)
	assert_eq(ExploreRules.repair_limit(1, 100), 1)
	assert_eq(ExploreRules.repair_limit(6, 100), 2)
	assert_eq(ExploreRules.repair_limit(50, 3), 3)


## ACC-M08-EXPLORE-C05
## ACC-M08-EXPLORE-C28
func test_report_special_hundred_reward_and_locate_draw_order() -> void:
	assert_eq(ExploreRules.report_reward(100, 0), Vector2i(100000, 1500))
	assert_eq(ExploreRules.report_reward(99, 3), Vector2i(9900, 792))
	var rng: GameRng = GameRng.create_main(0)
	rng.set_trace(true)
	var result: Dictionary = ExploreRules.locate(Vector2i(179, 640), rng)
	assert_eq(
		result, {"longitude": 0, "latitude": 0, "longitude_message": 128, "latitude_message": 126}
	)
	assert_eq(rng.trace().size(), 2)
	assert_eq(rng.trace()[0].tag, &"world.map.longitude")
	assert_eq(rng.trace()[1].tag, &"world.map.latitude")
