# 需求：REQ-M10-RESULT   验收：ACC-M10-RESULT
# #82：schema条件和诊断会话边界；合成夹具，不是原版回放。
extends GutTest


## ACC-M10-RESULT-C34
func test_inventory_captain_cannot_turn_delivery_record_into_invalid_save() -> void:
	var session: BattleSession = CombatFixture.session([], fail_test)
	var row: ShipInventory = session.state.inventories[0]
	row.captain_id = -1
	row.delivery_port_id = 0
	var before: Dictionary = row.to_dict()
	assert_false(session.services.fleet.commit_battle_inventory(row.ship_uid, {"captain_id": 0}))
	assert_eq(row.to_dict(), before)
	assert_true(session.services.fleet.commit_battle_inventory(row.ship_uid, {"food": 12}))
	row.delivery_port_id = -1
	assert_true(session.services.fleet.commit_battle_inventory(row.ship_uid, {"captain_id": 0}))
	var store: SaveStore = SaveStore.new(MemorySaveBackend.new(), session.ctx.data)
	assert_eq(store.save("slot_01", SaveData.capture(session.state, 0)), OK)
	assert_eq(store.load("slot_01").error, OK)


## ACC-M10-COMMAND-C41
func test_retreat_warning_repeats_for_new_battle_only() -> void:
	Diagnostics.clear()
	for battle_index: int in 2:
		var map: BattleMap = BattleMap.new()
		AiDestination.fallback(map, Vector2i(20, 20))
		AiDestination.fallback(map, Vector2i(21, 20))
		var count: int = 0
		for entry: Dictionary in Diagnostics.history():
			if entry["code"] == &"combat.retreat_transposed_oob":
				count += 1
		assert_eq(count, battle_index + 1)
