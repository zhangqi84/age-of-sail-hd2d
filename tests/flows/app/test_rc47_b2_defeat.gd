# 需求：REQ-M11-APP   验收：ACC-M11-APP
extends GutTest


func _session(answers: Array[Dictionary]) -> GameSession:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new(answers, fail_test), EventBus.new()
	)
	assert_true(session.reset_title())
	session.save_store = SaveStore.new(MemorySaveBackend.new())
	session.timestamp_clock = func() -> int: return 123
	return session


func test_defeat_card_loads_latest_playable_and_skips_retirement() -> void:
	var session: GameSession = _session(
		[{"expect": "show_text:" + str(EndingFlow.TERMINAL_MESSAGES[0x1a])}]
	)
	var owner: GameState = session.ctx.state
	assert_null(SaveEntryFlow.latest_loadable_status(session))
	assert_eq(SaveEntryFlow.write(session, "slot_03", &"manual", &"port"), OK)
	session.timestamp_clock = func() -> int: return 456
	assert_eq(SaveEntryFlow.write(session, "auto_2", &"auto", &"port"), OK)
	session.timestamp_clock = func() -> int: return 789
	assert_eq(SaveEntryFlow.write(session, "suspend", &"suspend", &"port"), OK)
	assert_eq(
		SaveEntryFlow.write(session, "slot_02", &"ending", &"port", EndingFlow.terminal_mark(16)),
		OK
	)
	session.ending_presenter = func(spec: Dictionary) -> bool:
		assert_eq(str(spec["kind"]), "defeat")
		assert_eq(str(spec["key"]), "")
		assert_eq(str(spec["card"]["load_slot"]), "auto_2")
		assert_eq(str(spec["card"]["reason"].id), "ui:ending.defeat.battle_sunk")
		spec["action"] = &"load_latest"
		return true
	var trigger: FlowResult = FlowResult.make(FlowResult.Kind.GAME_OVER, 0x1a)
	trigger.data["defeat_reason"] = &"battle_sunk"
	var result: FlowResult = await EndingFlow.run(session, trigger)
	assert_eq(result.kind, FlowResult.Kind.LOAD_REQUESTED)
	assert_ne(session.ctx.state, owner)
	assert_eq(session.resume_point, &"port")
	assert_true(session.ending_resume.is_empty())


func test_direct_load_rejects_retirement_without_adopting() -> void:
	var session: GameSession = _session([{"expect": "show_text:ui:save.load_failed"}])
	var owner: GameState = session.ctx.state
	assert_eq(
		SaveEntryFlow.write(session, "slot_01", &"ending", &"port", EndingFlow.terminal_mark(16)),
		OK
	)
	assert_null(SaveEntryFlow.latest_loadable_status(session))
	var result: FlowResult = await SaveEntryFlow.load_slot_direct(session, "slot_01")
	assert_eq(result.kind, FlowResult.Kind.CANCELLED)
	assert_eq(session.ctx.state, owner)


func _break_ships(backend: MemorySaveBackend, slot: String) -> void:
	var doc: Dictionary = JSON.parse_string(backend.files[slot].get_string_from_utf8())
	doc["state"]["ships"] = [{"bogus": true}]
	backend.files[slot] = JSON.stringify(doc).to_utf8_buffer()


func test_defeat_skips_corrupt_state_and_rechecks_only_selected_slot() -> void:
	var session: GameSession = _session(
		[
			{"expect": "show_text:" + str(EndingFlow.TERMINAL_MESSAGES[0x1a])},
			{"expect": "show_text:ui:save.load_corrupt"}
		]
	)
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	session.save_store = SaveStore.new(backend)
	assert_eq(SaveEntryFlow.write(session, "slot_03", &"manual", &"port"), OK)
	session.timestamp_clock = func() -> int: return 456
	assert_eq(SaveEntryFlow.write(session, "auto_2", &"auto", &"port"), OK)
	_break_ships(backend, "auto_2")
	backend.files["slot_09"] = "bad".to_utf8_buffer()
	session.ending_presenter = func(spec: Dictionary) -> bool:
		assert_eq(str(spec["card"]["load_slot"]), "slot_03")
		spec["action"] = &"load_latest"
		return true
	var trigger: FlowResult = FlowResult.make(FlowResult.Kind.GAME_OVER, 0x1a)
	var result: FlowResult = await EndingFlow.run(session, trigger)
	assert_eq(result.kind, FlowResult.Kind.LOAD_REQUESTED)
	var owner: GameState = session.ctx.state
	var backup: PackedByteArray = backend.files["slot_03"].duplicate()
	_break_ships(backend, "slot_03")
	assert_null(SaveEntryFlow.latest_loadable_status(session))
	backend.files["slot_04"] = backup
	assert_eq(session.save_store.load("slot_04").error, OK)
	result = await SaveEntryFlow.load_slot_direct(session, "slot_03")
	assert_eq(result.kind, FlowResult.Kind.CANCELLED)
	assert_eq(session.ctx.state, owner)
