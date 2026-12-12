# 需求：REQ-M06-TRADE   验收：ACC-M06-TRADE、ACC-X-RNG-BOUND
extends GutTest


## ACC-M06-TRADE-C12、ACC-M06-TRADE-C19
func test_remove_first_carried_item_preserves_other_slots_and_rng() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var service: EconomyService = EconomyService.new(state, data, EventBus.new())
	assert_true(service.has_method("remove_first_carried_item"))
	if not service.has_method("remove_first_carried_item"):
		return
	var cases: Array[Dictionary] = [
		{"ids": [-1, 42, 43, 42], "want": [-1, -1, 43, 42], "removed": true},
		{"ids": [-1, 43, 42], "want": [-1, 43, -1], "removed": true},
		{"ids": [-1, 43], "want": [-1, 43], "removed": false}
	]
	for row: Dictionary in cases:
		var ids: Array = row["ids"]
		state.party.item_ids.assign(ids)
		var before: Dictionary = state.to_dict()
		var expected: Dictionary = before.duplicate(true)
		expected["party"]["item_ids"] = row["want"]
		var removed: bool = service.call("remove_first_carried_item", 42)
		var wanted: bool = row["removed"]
		assert_eq(removed, wanted)
		assert_eq(state.to_dict(), expected)
