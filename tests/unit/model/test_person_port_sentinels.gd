# 需求：REQ-M03-STATE   验收：ACC-M03-STATE（#264 原剧情Person.port_id FE/FF保存往返）
extends GutTest


func test_person_port_original_non_port_values_roundtrip_full_state_and_rng() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	assert_true(session.reset_title())
	var state: GameState = session.ctx.state
	var store: SaveStore = SaveStore.new(MemorySaveBackend.new(), data)
	for raw: int in [254, 255]:
		# 中文SNR1:110E/2E14写FE，1026/1880写FF；仅保留原值，不猜业务语义。
		state.person(70).port_id = raw
		var before: Dictionary = state.to_dict()
		var saved: Error = store.save("slot_01", SaveData.capture(state, 0))
		assert_eq(saved, OK)
		if saved != OK:
			continue
		var loaded: SaveLoadResult = store.load("slot_01")
		assert_eq(loaded.error, OK)
		assert_not_null(loaded.state)
		if loaded.state != null:
			assert_eq(loaded.state.person(70).port_id, raw)
			assert_eq(loaded.state.to_dict(), before)
		assert_eq(state.to_dict(), before, "存读不得改活动状态或三个随机源")


func test_only_person_port_declares_these_values_other_bad_references_fail() -> void:
	var state: Dictionary = SyntheticData.state_dict()
	state["persons"][70]["port_id"] = 130
	assert_false(StateReferences.validate(state))
	state["persons"][70]["port_id"] = 254
	state["notables"][0]["port_id"] = 254
	assert_false(StateReferences.validate(state))
	state["notables"][0]["port_id"] = 0
	state["persons"][70]["port_id"] = 999
	assert_false(StateReferences.validate(state))
