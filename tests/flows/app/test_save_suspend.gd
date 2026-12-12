# 需求：REQ-M11-PERSIST   验收：ACC-M11-PERSIST、ACC-X-SAVE-RECOVER
extends GutTest


func _session(answers: Array[Dictionary] = []) -> GameSession:
	var session: GameSession = GameSession.new(
		GameData.load_from(SyntheticData.write_package()),
		ScriptedInteraction.new(answers, fail_test),
		EventBus.new()
	)
	assert_true(session.reset_title())
	session.save_store = SaveStore.new(MemorySaveBackend.new())
	session.timestamp_clock = func() -> int: return 100
	return session


func _save(session: GameSession, slot: String, at: int = 100) -> void:
	assert_eq(
		session.save_store.save(slot, SaveData.capture(session.ctx.state, at, &"suspend", &"sea")),
		OK
	)


func test_status_keeps_empty_valid_corrupt_future_and_missing_pack_slots() -> void:
	var session: GameSession = _session()
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	session.save_store = SaveStore.new(backend)
	_save(session, "slot_02")
	backend.files["slot_03"] = "broken".to_utf8_buffer()
	var future: Dictionary = SaveData.capture(session.ctx.state, 100).to_dict()
	future.save_version = SaveData.SAVE_VERSION + 1
	backend.files["slot_04"] = JSON.stringify(future).to_utf8_buffer()
	var missing: Dictionary = SaveData.capture(session.ctx.state, 100).to_dict()
	missing.content_packs = [{"id": "missing", "version": "1.0", "sha256": "a".repeat(64)}]
	var packs: Array = missing.content_packs
	missing.state.meta.content_packs = packs.duplicate(true)
	backend.files["slot_05"] = JSON.stringify(missing).to_utf8_buffer()
	var rows: Array[SaveSlotStatus] = session.save_store.list_status()
	assert_eq(rows.size(), SaveStore.SLOTS.size())
	assert_false(rows[0].exists)
	assert_true(rows[1].valid)
	assert_not_null(rows[1].info)
	assert_true(rows[2].exists)
	assert_false(rows[2].valid)
	assert_null(rows[2].info)
	assert_eq(rows[2].reason, &"json")
	assert_eq(rows[3].reason, &"save_version")
	assert_eq(rows[4].reason, &"content_packs")


func test_menu_alignment_and_invalid_load_only_disabled() -> void:
	var session: GameSession = _session()
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	backend.files["slot_01"] = "broken".to_utf8_buffer()
	session.save_store = SaveStore.new(backend)
	_save(session, "suspend")
	var load_menu: SaveMenuSpec = SaveEntryFlow.build_menu(session, true)
	var save_menu: SaveMenuSpec = SaveEntryFlow.build_menu(session, false)
	assert_eq(
		load_menu.options.size(), SaveEntryFlow.MANUAL_SLOT_COUNT + SaveStore.AUTO_SLOTS.size()
	)
	assert_eq(save_menu.options.size(), SaveEntryFlow.MANUAL_SLOT_COUNT)
	assert_true(save_menu.saving)
	assert_false(load_menu.options[0].enabled)
	assert_true(save_menu.options[0].enabled)
	assert_true(load_menu.options[1].enabled, "空槽读取语义保持")
	for index: int in load_menu.options.size():
		assert_eq(load_menu.options[index].value, index)
		assert_ne(load_menu.slots[index].slot, "suspend")
	assert_eq(load_menu.slots[-1].slot, "auto_3")


func test_only_city_and_sea_step_wait_can_write() -> void:
	var session: GameSession = _session()
	for row: Array in [
		[GameFlow.Phase.TITLE, &"", &"sea"],
		[GameFlow.Phase.PORT, &"", &"port"],
		[GameFlow.Phase.SEA, &"battle", &"sea"],
		[GameFlow.Phase.PORT, &"city", &"sea"],
		[GameFlow.Phase.NEW_GAME, &"city", &"port"]
	]:
		session.phase = row[0]
		var kind: StringName = row[1]
		session.set_step_input(kind)
		var resume: StringName = row[2]
		assert_eq(SuspendFlow.write_protect(session, resume), ERR_UNAVAILABLE)
	for row: Array in [
		[GameFlow.Phase.PORT, &"city", &"port"], [GameFlow.Phase.SEA, &"sea", &"sea"]
	]:
		session.phase = row[0]
		var kind: StringName = row[1]
		session.set_step_input(kind)
		var resume: StringName = row[2]
		assert_eq(SuspendFlow.write_protect(session, resume), OK)
		assert_eq(session.save_store.load("suspend").data.resume_point, resume)
		assert_true(session.suspend_written)
		SuspendFlow.on_resume(session)
		assert_false(session.save_store.list_status()[-1].exists)


func test_resume_only_cleans_this_process_protection() -> void:
	var session: GameSession = _session()
	_save(session, "suspend")
	SuspendFlow.on_resume(session)
	assert_true(session.save_store.list_status()[-1].exists)
	session.suspend_written = true
	SuspendFlow.on_resume(session)
	assert_false(session.save_store.list_status()[-1].exists)


func test_newer_or_equal_suspend_yes_uses_shared_adoption_and_clears() -> void:
	for auto_at: int in [99, 100]:
		var session: GameSession = _session(
			[{"expect": "confirm:ui:save.suspend_continue", "choose": 1, "wait_units": 100}]
		)
		session.ctx.state.world.saved_sea_x = 111
		session.ctx.state.world.saved_sea_y = 222
		session.ctx.state.player.money = 321
		StoryService.adopt_current_day(session.ctx.state)
		_save(session, "suspend", 100)
		_save(session, "auto_1", auto_at)
		var loaded: SaveLoadResult = session.save_store.load("suspend")
		var expected: GameSession = _session()
		assert_true(SaveEntryFlow.adopt_loaded(expected, loaded))
		session.ctx.state.player.money = 7
		assert_eq((await SuspendFlow.offer(session)).kind, FlowResult.Kind.LOAD_REQUESTED)
		assert_true(EntrySelector._equal(session.ctx.state.to_dict(), expected.ctx.state.to_dict()))
		assert_eq(session.ctx.rng.main.seed_state, expected.ctx.rng.main.seed_state)
		assert_eq((session.ctx.services.world as WorldService).sea_origin, Vector2i(111, 222))
		assert_eq(session.resume_point, &"sea")
		assert_false(session.save_store.list_status()[-1].exists)
		assert_eq((session.interaction as ScriptedInteraction).remaining(), 0)


func test_no_deletes_and_reentering_title_does_not_offer_again() -> void:
	var session: GameSession = _session(
		[{"expect": "confirm:ui:save.suspend_continue", "choose": 0}]
	)
	_save(session, "suspend")
	var seed: int = session.ctx.rng.main.seed_state
	assert_eq((await SuspendFlow.offer(session)).kind, FlowResult.Kind.OK)
	assert_eq(session.ctx.rng.main.seed_state, seed)
	assert_false(session.save_store.list_status()[-1].exists)
	assert_true(session.reset_title())
	_save(session, "suspend")
	await SuspendFlow.offer(session)
	assert_true(session.save_store.list_status()[-1].exists, "只启动首次检查，不因回标题重复询问")
	assert_eq((session.interaction as ScriptedInteraction).remaining(), 0)


## RC-091：较旧的中断档不问是否继续，直接删除，但要给一句说明。
func test_older_suspend_is_deleted_without_prompt() -> void:
	var session: GameSession = _session([{"expect": "show_text:ui:save.suspend_older_discarded"}])
	_save(session, "suspend", 99)
	_save(session, "auto_1", 100)
	Diagnostics.clear()
	await SuspendFlow.offer(session)
	assert_false(session.save_store.list_status()[-1].exists)
	assert_true(
		Diagnostics.history().any(
			func(row: Dictionary) -> bool: return row.code == &"app.suspend_discarded"
		)
	)
	assert_eq((session.interaction as ScriptedInteraction).remaining(), 0)


func test_invalid_suspend_deletes_and_shows_classified_failure() -> void:
	var session: GameSession = _session([{"expect": "show_text:ui:save.load_corrupt"}])
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	backend.files["suspend"] = "broken".to_utf8_buffer()
	session.save_store = SaveStore.new(backend)
	var owner: GameState = session.ctx.state
	await SuspendFlow.offer(session)
	assert_same(session.ctx.state, owner)
	assert_false(backend.files.has("suspend"))
	assert_eq((session.interaction as ScriptedInteraction).remaining(), 0)


func test_title_reset_and_normal_load_clear_suspend() -> void:
	var session: GameSession = _session()
	_save(session, "suspend")
	assert_true(session.reset_title())
	assert_false(session.save_store.list_status()[-1].exists)
	_save(session, "suspend")
	_save(session, "slot_01")
	assert_true(SaveEntryFlow.adopt_loaded(session, session.save_store.load("slot_01")))
	assert_false(session.save_store.list_status()[-1].exists)


func test_failed_load_reason_mapping() -> void:
	for row: Array in [
		[&"json", &"ui:save.load_corrupt"],
		[&"save_version", &"ui:save.load_version"],
		[&"content_packs", &"ui:save.load_content"],
		[&"checksum", &"ui:save.load_checksum"],
		[&"read", &"ui:save.load_failed"]
	]:
		var reason: StringName = row[0]
		var expected: StringName = row[1]
		assert_eq(SaveEntryFlow.load_failure(reason).id, expected)


class ReplacedDuringConfirmation:
	extends ScriptedInteraction
	var backend: MemorySaveBackend

	func confirm(question: TextRef) -> Choice:
		var answer: Choice = await super.confirm(question)
		backend.files["suspend"] = "broken".to_utf8_buffer()
		return answer


func test_suspend_replaced_while_confirming_fails_without_adoption_and_deletes() -> void:
	var session: GameSession = _session()
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	var input: ReplacedDuringConfirmation = ReplacedDuringConfirmation.new(
		[
			{"expect": "confirm:ui:save.suspend_continue", "choose": 1},
			{"expect": "show_text:ui:save.load_corrupt"}
		],
		fail_test
	)
	input.backend = backend
	session.interaction = input
	assert_true(session.reset_title())
	session.save_store = SaveStore.new(backend)
	_save(session, "suspend")
	var owner: GameState = session.ctx.state
	await SuspendFlow.offer(session)
	assert_same(session.ctx.state, owner)
	assert_false(backend.files.has("suspend"))
	assert_eq(input.remaining(), 0)


func test_game_flow_new_game_clears_protection_and_does_not_reoffer_on_title() -> void:
	var session: GameSession = _session(
		[
			{"expect": "app.title", "choose": 1},
			{"expect": "app.heroes", "cancelled": true},
			{"expect": "app.title", "choose": 3},
			{"expect": "confirm:ui:title.quit_confirm", "choose": 1}
		]
	)
	session.suspend_checked = true
	_save(session, "suspend")
	assert_eq((await GameFlow.run(session)).value, 0x80)
	assert_false(session.save_store.list_status()[-1].exists)
	assert_eq((session.interaction as ScriptedInteraction).remaining(), 0)


func test_corrupt_load_displays_reason_and_keeps_live_state_and_list() -> void:
	var session: GameSession = _session(
		[
			{"expect": "app.load", "choose": 0},
			{"expect": "show_text:ui:save.load_corrupt"},
			{"expect": "app.load", "cancelled": true}
		]
	)
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	backend.files["slot_01"] = "broken".to_utf8_buffer()
	session.save_store = SaveStore.new(backend)
	var owner: GameState = session.ctx.state
	await SaveEntryFlow.run(session)
	assert_same(session.ctx.state, owner)
	assert_eq((session.interaction as ScriptedInteraction).menus.size(), 2)
	assert_eq((session.interaction as ScriptedInteraction).remaining(), 0)


func test_summary_leaves_duration_to_list_time() -> void:
	var info: SaveSlotInfo = SaveSlotInfo.new()
	info.slot = "slot_01"
	info.hero_name = "测试"
	info.date = GameDate.new()
	info.game_time_seconds = 3661
	var label: TextRef = SaveEntryFlow.slot_label(null, "slot_01", [info], 1)
	assert_eq(label.args.size(), 6)


func test_invalid_version_is_corrupt_and_future_version_is_classified() -> void:
	var session: GameSession = _session()
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	session.save_store = SaveStore.new(backend)
	for value: Variant in [-1, "3", null, 1.5, true]:
		var document: Dictionary = SaveData.capture(session.ctx.state, 100).to_dict()
		document.save_version = value
		backend.files["slot_01"] = JSON.stringify(document).to_utf8_buffer()
		var loaded: SaveLoadResult = session.save_store.load("slot_01")
		assert_eq(loaded.reason, &"save_version_invalid")
		assert_eq(SaveEntryFlow.load_failure(loaded.reason).id, &"ui:save.load_corrupt")
		assert_eq(
			SaveEntryFlow.build_menu(session, true).options[0].label.id, &"ui:save.corrupt_slot"
		)
	var document: Dictionary = SaveData.capture(session.ctx.state, 100).to_dict()
	document.save_version = SaveData.SAVE_VERSION + 1
	backend.files["slot_01"] = JSON.stringify(document).to_utf8_buffer()
	var menu: SaveMenuSpec = SaveEntryFlow.build_menu(session, true)
	assert_eq(menu.options[0].label.id, &"ui:save.version_slot")
	assert_false(menu.options[0].enabled)


func test_missing_pack_row_has_content_label_and_is_disabled() -> void:
	var session: GameSession = _session()
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	session.save_store = SaveStore.new(backend)
	var document: Dictionary = SaveData.capture(session.ctx.state, 100).to_dict()
	document.content_packs = [{"id": "missing", "version": "1.0", "sha256": "a".repeat(64)}]
	var packs: Array = document.content_packs
	document.state.meta.content_packs = packs.duplicate(true)
	backend.files["slot_01"] = JSON.stringify(document).to_utf8_buffer()
	var menu: SaveMenuSpec = SaveEntryFlow.build_menu(session, true)
	assert_eq(menu.options[0].label.id, &"ui:save.content_slot")
	assert_false(menu.options[0].enabled)


class ReorderedSaveStore:
	extends SaveStore

	func list_status() -> Array[SaveSlotStatus]:
		var statuses: Array[SaveSlotStatus] = super.list_status()
		return [statuses[8], statuses[1]]

	# RC-442：存读档菜单改用轻量的 list_menu_status，同样换序。
	func list_menu_status() -> Array[SaveSlotStatus]:
		var statuses: Array[SaveSlotStatus] = super.list_menu_status()
		return [statuses[8], statuses[1]]


## A2 城市 16（主导 11-18）：空档位直接写入，不再问；写进选中的那一格。
func test_empty_write_saves_directly_to_selected_status_slot() -> void:
	var input: ScriptedInteraction = ScriptedInteraction.new(
		[{"expect": "app.save", "choose": 0}], fail_test
	)
	var session: GameSession = _session()
	session.interaction = input
	assert_true(session.reset_title())
	session.phase = GameFlow.Phase.SEA
	session.manual_save_open = true
	session.ctx.state.world.current_port_id = -1
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	session.save_store = ReorderedSaveStore.new(backend)
	assert_eq((await SaveEntryFlow.run(session, false)).kind, FlowResult.Kind.OK)
	assert_true(backend.files.has("slot_09"))
	assert_false(backend.files.has("slot_01"))
	assert_eq(input.remaining(), 0)
