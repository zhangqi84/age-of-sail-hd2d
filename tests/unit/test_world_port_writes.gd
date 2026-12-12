# 需求：REQ-M08-NATION   验收：ACC-M08-NATION
# #84 K08提交边界与真实存档往返；纯合成输入。
extends GutTest


## ACC-M08-NATION-C48
func test_world_port_patch_uses_schema_bounds_and_copies_arrays() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	state.meta.persist_content_packs = true
	var economy: EconomyService = EconomyService.new(state, data, EventBus.new())
	assert_true(economy.has_method("apply_world_port"))
	if not economy.has_method("apply_world_port"):
		return
	var rates: Array[int] = [0, 1, 100, 128, 200, 255, 5, 6, 7, 8]
	assert_true(
		_apply(
			economy,
			0,
			{
				"commerce": 65535,
				"industry_investment": 50000,
				"market_rates": rates,
				"order_days": 255
			}
		)
	)
	rates[0] = 255
	assert_eq(state.port(0).market_rates[0], 0)
	var before: Dictionary = state.port(0).to_dict()
	for patch: Dictionary in [
		{"commerce": 65536},
		{"industry": -1},
		{"support": [0, 0]},
		{"market_rates": [256, 0, 0, 0, 0, 0, 0, 0, 0, 0]},
		{"id": 3},
		{"order_days": true},
		{"commerce": 5, "industry": -1}
	]:
		assert_false(_apply(economy, 0, patch))
		assert_eq(state.port(0).to_dict(), before)
	var store: SaveStore = SaveStore.new(MemorySaveBackend.new(), data)
	assert_eq(store.save("slot_01", SaveData.capture(state, 0)), OK)
	var loaded: GameState = store.load("slot_01").state
	assert_eq(loaded.to_dict(), state.to_dict())


func _apply(economy: EconomyService, port_id: int, patch: Dictionary) -> bool:
	var accepted: bool = economy.call("apply_world_port", port_id, patch)
	return accepted
