# 需求：REQ-M08-EXPLORE   验收：ACC-M08-EXPLORE
extends GutTest


## ACC-M08-EXPLORE-C16
func test_near_fog_and_boundary_skip_draws_far_failure_consumes_one() -> void:
	var rng: GameRng = GameRng.create_main(25)
	rng.set_trace(true)
	var view: Rect2i = Rect2i(0, 0, 24, 24)
	assert_eq(LookoutRules.detect(Vector2i(10, 10), Vector2i(12, 12), Rect2i(), 0, true, 0, rng), 1)
	assert_eq(LookoutRules.detect(Vector2i(10, 10), Vector2i(13, 10), view, 5, true, 255, rng), 0)
	assert_eq(LookoutRules.detect(Vector2i(20, 10), Vector2i(24, 10), view, 5, false, 255, rng), 0)
	assert_eq(rng.trace().size(), 0)
	assert_eq(LookoutRules.detect(Vector2i(10, 10), Vector2i(13, 10), view, 5, false, 0, rng), -1)
	assert_eq(rng.trace().size(), 1)
	assert_eq(LookoutRules.detect(Vector2i(10, 10), Vector2i(13, 10), view, 5, false, 255, rng), 1)
	assert_eq(rng.trace().size(), 2)
