# 需求：REQ-M08-EXPLORE   验收：ACC-M08-EXPLORE
extends GutTest


## ACC-M08-EXPLORE-C34
func test_padding_init_reveal_wrap_and_finish_do_not_rewrite_counters() -> void:
	var world: WorldState = WorldState.new()
	world.charted_cells.resize(4320)
	world.charted_cells.fill(false)
	world.total_charted = 12
	world.unreported_charted = 7
	ChartRules.initialize(world)
	assert_eq(world.total_charted, 142)
	assert_eq(world.unreported_charted, 7)
	ChartRules.reveal(world, Vector2i(0, 0))
	assert_eq(world.total_charted, 148)
	assert_eq(world.unreported_charted, 13)
	assert_true(world.charted_cells[89])
	ChartRules.reveal(world, Vector2i(0, 0))
	assert_eq(world.total_charted, 148)
	ChartRules.finish(world)
	assert_eq(world.total_charted, 148)
	assert_eq(world.unreported_charted, 13)
	assert_eq(world.charted_cells.count(true), 4050)
	for row: int in 45:
		for padding: int in range(90, 96):
			assert_false(world.charted_cells[row * 96 + padding])
