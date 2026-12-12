# 需求：REQ-M08-WEATHER   验收：ACC-M08-WEATHER
extends GutTest


## ACC-M08-WEATHER-C28
func test_queue_consumes_all_records_keeps_type_after_eof_and_wraps_byte() -> void:
	var world: WorldState = WorldState.new()
	world.event_x = [5, 5]
	world.event_y = [6, 6]
	world.event_types = [9, 8]
	var queue: Array[Vector3i] = []
	for index: int in 40:
		queue.append(Vector3i(index + 10, index + 20, index % 10))
	assert_eq(SeaEventRules.matching_slot(world, Vector2i(5, 6)), 0)
	for index: int in 40:
		SeaEventRules.clear_position(world, 0)
		assert_eq(world.event_types[0], 9 if index == 0 else (index - 1) % 10)
		SeaEventRules.refill(world, 0, queue)
		assert_eq(world.event_x[0], index + 10)
		assert_eq(world.event_types[0], index % 10)
	assert_eq(world.event_cursor, 40)
	for index: int in range(40, 256):
		SeaEventRules.refill(world, 0, queue)
		assert_eq(world.event_x[0], 0)
		assert_eq(world.event_y[0], 0)
		assert_eq(world.event_types[0], 9)
	assert_eq(world.event_cursor, 0)
	assert_eq(SeaEventRules.matching_slot(world, Vector2i.ZERO), 0)
	SeaEventRules.refill(world, 0, queue)
	assert_eq(world.event_x[0], 10)
	assert_eq(world.event_cursor, 1)
	assert_eq(world.event_types[1], 8)


## ACC-M08-WEATHER-C30
func test_crew_percentage_truncates_signed_low_word_without_health_side_effect() -> void:
	assert_eq(SeaEventRules.crew_after(99, 25), 75)
	assert_eq(SeaEventRules.crew_after(1, 25), 1)
	assert_eq(SeaEventRules.crew_after(500, 25), 375)
	# 边界独立算例：2000*25=50000，s16=-15536，/100截零=-155。
	assert_eq(SeaEventRules.crew_after(2000, 25), 2155)
	assert_eq(SeaEventRules.crew_after(65535, 25), 65535)
