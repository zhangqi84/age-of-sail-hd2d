# 需求：REQ-M11-PERSIST   验收：ACC-M11-PERSIST、ACC-X-SAVE-RECOVER
extends GutTest


class EntryCity:
	extends CityService
	var entered: bool = false
	var auto_present_on_entry: bool = false
	var store: SaveStore

	func run_walk(_ctx: FlowContext, _port_id: int) -> CityExit:
		entered = true
		auto_present_on_entry = not store.list().is_empty()
		return CityExit.interrupted(FlowResult.make(FlowResult.Kind.CANCELLED))


func test_v1_load_v2_save_roundtrip_time_and_origin() -> void:
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	var old: Dictionary = SaveData.capture(state, 100).to_dict()
	old.save_version = 1
	old.erase("game_time_seconds")
	backend.files["slot_01"] = JSON.stringify(old).to_utf8_buffer()
	var store: SaveStore = SaveStore.new(backend)
	var loaded: SaveLoadResult = store.load("slot_01")
	assert_eq(loaded.error, OK)
	assert_eq(loaded.data.game_time_seconds, 0)
	loaded.state.world.saved_sea_x = 111
	loaded.state.world.saved_sea_y = 222
	var current: SaveData = SaveData.capture(loaded.state, 101)
	current.game_time_seconds = 789
	assert_eq(store.save("slot_01", current), OK)
	var reread: SaveLoadResult = store.load("slot_01")
	assert_eq(reread.data.game_time_seconds, 789)
	assert_eq(reread.state.world.saved_sea_x, 111)
	assert_eq(reread.state.world.saved_sea_y, 222)
	assert_eq(store.list()[0].game_time_seconds, 789)


func test_failed_load_keeps_current_state_then_valid_load_replaces_it() -> void:
	var input: ScriptedInteraction = ScriptedInteraction.new(
		[
			{"expect": "app.load", "choose": 0},
			{"expect": "show_text:ui:save.load_failed"},
			{"expect": "app.load", "choose": 1},
			{"expect": "confirm:ui:save.load_confirm", "choose": 1}
		],
		fail_test
	)
	var session: GameSession = GameSession.new(
		GameData.load_from(SyntheticData.write_package()), input, EventBus.new()
	)
	assert_true(session.reset_title())
	var saved: GameState = session.ctx.state.duplicate_state()
	saved.player.money = 123
	saved.rng.main.seed_state = 456
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	session.save_store = SaveStore.new(backend)
	assert_eq(session.save_store.save("slot_02", SaveData.capture(saved, 1, &"manual", &"sea")), OK)
	var old: GameState = session.ctx.state
	var result: FlowResult = await SaveEntryFlow.run(session)
	assert_eq(result.kind, FlowResult.Kind.LOAD_REQUESTED)
	assert_eq(old.player.money, 10000)
	assert_eq(session.ctx.state.player.money, 123)
	assert_eq(session.ctx.rng.main.seed_state, 456)
	assert_eq(session.resume_point, &"sea")
	assert_eq(input.remaining(), 0)


func test_save_timestamp_and_play_duration_use_separate_injected_clocks() -> void:
	var session: GameSession = GameSession.new(
		GameData.load_from(SyntheticData.write_package()),
		ScriptedInteraction.new([], fail_test),
		EventBus.new(),
		"",
		func() -> int: return 500
	)
	assert_true(session.reset_title())
	session.timestamp_clock = func() -> int: return 1800000000
	session.restart_elapsed(42)
	session.save_store = SaveStore.new(MemorySaveBackend.new())
	assert_eq(SaveEntryFlow.write(session, "slot_01", &"manual", &"sea"), OK)
	var loaded: SaveLoadResult = session.save_store.load("slot_01")
	assert_eq(loaded.data.saved_at_unix, 1800000000)
	assert_eq(loaded.data.game_time_seconds, 42)


func test_session_save_load_matches_live_state_and_all_three_rng_streams() -> void:
	var input: ScriptedInteraction = ScriptedInteraction.new(
		[
			{"expect": "app.load", "choose": 0},
			{"expect": "confirm:ui:save.load_confirm", "choose": 1}
		],
		fail_test
	)
	var session: GameSession = _session(input)
	session.ctx.state.world.saved_sea_x = 111
	session.ctx.state.world.saved_sea_y = 222
	StoryService.adopt_current_day(session.ctx.state)
	session.ctx.rng.main.roll(101, &"test")
	session.ctx.rng.story.roll(101, &"test")
	# ext保持未消费，覆盖原来被to_dict省略而读档后重新派生的缺陷。
	var live: Dictionary = session.ctx.state.to_dict().duplicate(true)
	var seeds: Array[int] = _seeds(session)
	assert_eq(SaveEntryFlow.write(session, "slot_01", &"manual", &"sea"), OK)
	session.ctx.state.player.money = 1
	session.ctx.rng.main.roll(101, &"after-save")
	session.ctx.rng.story.roll(101, &"after-save")
	session.ctx.rng.ext.roll(101, &"after-save")
	assert_eq((await SaveEntryFlow.run(session)).kind, FlowResult.Kind.LOAD_REQUESTED)
	assert_true(EntrySelector._equal(live, session.ctx.state.to_dict()), "完整内存状态恢复")
	assert_eq(_seeds(session), seeds, "main/story/ext均采用保存瞬间的内存值")
	assert_eq((session.ctx.services.world as WorldService).sea_origin, Vector2i(111, 222))
	assert_eq(input.remaining(), 0)


func test_missing_timestamp_clock_writes_zero_and_diagnoses() -> void:
	var session: GameSession = _session(ScriptedInteraction.new([], fail_test))
	session.clock = func() -> int: return 500
	session.timestamp_clock = Callable()
	Diagnostics.clear()
	assert_eq(SaveEntryFlow.write(session, "slot_01", &"manual", &"sea"), OK)
	assert_eq(session.save_store.load("slot_01").data.saved_at_unix, 0)
	assert_eq(_diagnostic_count(&"app.timestamp_clock_unwired"), 1)


func test_port_entry_writes_auto_before_city_walk() -> void:
	var session: GameSession = _session(ScriptedInteraction.new([], fail_test))
	var city: EntryCity = EntryCity.new()
	city.store = session.save_store
	session.ctx.services.city = city
	await PortFlow.run(session)
	assert_true(city.entered)
	assert_true(city.auto_present_on_entry, "自动存档先于城市漫步")
	var loaded: SaveLoadResult = session.save_store.load("auto_1")
	assert_eq(loaded.error, OK)
	if loaded.error == OK:
		assert_eq(loaded.data.kind, &"auto")
		assert_eq(loaded.data.resume_point, &"port")


func test_autosave_failure_notifies_and_still_enters_city() -> void:
	var input: ScriptedInteraction = ScriptedInteraction.new(
		[{"expect": "show_text:ui:save.auto_failed"}], fail_test
	)
	var session: GameSession = _session(input)
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	backend.fail_write = true
	session.save_store = SaveStore.new(backend)
	var city: EntryCity = EntryCity.new()
	city.store = session.save_store
	session.ctx.services.city = city
	Diagnostics.clear()
	var result: FlowResult = await PortFlow.run(session)
	assert_eq(result.kind, FlowResult.Kind.CANCELLED)
	assert_true(city.entered, "写入失败仍继续进港")
	assert_false(backend.files.has("auto_1"))
	assert_eq(_diagnostic_count(&"app.autosave_failed"), 1)
	assert_eq(input.remaining(), 0)


func test_manual_save_requires_sea_phase_and_function_menu() -> void:
	var session: GameSession = _session(ScriptedInteraction.new([], fail_test))
	for invalid: Dictionary in [
		{"phase": GameFlow.Phase.PORT, "port": -1, "open": true},
		{"phase": GameFlow.Phase.SEA, "port": -1, "open": false},
		{"phase": GameFlow.Phase.SEA, "port": 0, "open": true}
	]:
		session.phase = invalid.phase
		session.ctx.state.world.current_port_id = invalid.port
		session.manual_save_open = invalid.open
		assert_eq((await SaveEntryFlow.run(session, false)).kind, FlowResult.Kind.CANCELLED)
	assert_eq(session.save_store.list().size(), 0)


func test_auto_slot_load_restores_saved_sea_origin() -> void:
	var input: ScriptedInteraction = ScriptedInteraction.new(
		[
			{"expect": "app.load", "choose": SaveEntryFlow.MANUAL_SLOT_COUNT},
			{"expect": "confirm:ui:save.load_confirm", "choose": 1}
		],
		fail_test
	)
	var session: GameSession = _session(input)
	session.ctx.state.world.saved_sea_x = 123
	session.ctx.state.world.saved_sea_y = 234
	assert_eq(SaveEntryFlow.write(session, "auto_1", &"auto", &"port"), OK)
	session.ctx.state.world.saved_sea_x = 0
	assert_eq((await SaveEntryFlow.run(session)).kind, FlowResult.Kind.LOAD_REQUESTED)
	assert_eq(session.resume_point, &"port")
	assert_eq((session.ctx.services.world as WorldService).sea_origin, Vector2i(123, 234))
	assert_eq(input.remaining(), 0)


func test_legacy_missing_origin_rebuilds_without_charting_and_warns_once() -> void:
	var input: ScriptedInteraction = ScriptedInteraction.new(
		[
			{"expect": "app.load", "choose": 0},
			{"expect": "confirm:ui:save.load_confirm", "choose": 1}
		],
		fail_test
	)
	var session: GameSession = _session(input)
	var old: Dictionary = SaveData.capture(session.ctx.state, 0).to_dict()
	var old_state: Dictionary = old.state
	var old_world: Dictionary = old_state.world
	old_world.erase("saved_sea_x")
	old_world.erase("saved_sea_y")
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	backend.files["slot_01"] = JSON.stringify(old).to_utf8_buffer()
	session.save_store = SaveStore.new(backend)
	var charted: Array = session.ctx.state.world.charted_cells.duplicate()
	Diagnostics.clear()
	assert_eq((await SaveEntryFlow.run(session)).kind, FlowResult.Kind.LOAD_REQUESTED)
	var world: WorldService = session.ctx.services.world as WorldService
	var fleet: Fleet = session.ctx.state.player_fleet()
	assert_eq(world.sea_origin, SeaViewRules.initialize(Vector2i(fleet.world_x, fleet.world_y)))
	assert_eq(session.ctx.state.world.charted_cells, charted)
	# 即便缺省值再次出现，同一服务也只诊断一次。
	session.ctx.state.world.saved_sea_x = -1
	session.ctx.state.world.saved_sea_y = -1
	world.restore_saved_sea_origin()
	assert_eq(_diagnostic_count(&"world.legacy_sea_origin_rebuilt"), 1)


func test_function_menu_return_to_title_uses_return_protocol() -> void:
	var input: ScriptedInteraction = ScriptedInteraction.new(
		[
			{"expect": "app.sea_options", "choose": 3},
			{"expect": "confirm:ui:title.return_confirm", "choose": 1}
		],
		fail_test
	)
	var session: GameSession = _session(input)
	var result: FlowResult = await SeaOptionsFlow.run(session)
	assert_eq(result.kind, FlowResult.Kind.RETURN_TO_TITLE)
	assert_eq(result.value, 0x88)
	assert_false(session.manual_save_open)
	assert_eq(input.remaining(), 0)


func test_palace_rejects_missing_hero_safely() -> void:
	var session: GameSession = _session(ScriptedInteraction.new([], fail_test))
	session.ctx.state.persons.clear()
	var fame: HeroFame = NationDomain.fame(session.ctx.state)
	fame.relations[0] = 100
	assert_false(await PortFlow.palace_allowed(session.ctx, 0, fame))


func _session(input: ScriptedInteraction) -> GameSession:
	var session: GameSession = GameSession.new(
		GameData.load_from(SyntheticData.write_package()), input, EventBus.new()
	)
	assert_true(session.reset_title())
	session.timestamp_clock = func() -> int: return 100
	session.save_store = SaveStore.new(MemorySaveBackend.new())
	return session


func _seeds(session: GameSession) -> Array[int]:
	return [
		session.ctx.rng.main.seed_state,
		session.ctx.rng.story.seed_state,
		session.ctx.rng.ext.seed_state
	]


func _diagnostic_count(code: StringName) -> int:
	return (
		Diagnostics.history().filter(func(row: Dictionary) -> bool: return row.code == code).size()
	)


# 验收：ACC-M11-PERSIST、ACC-X-SAVE-RECOVER
func test_six_autosaves_rotate_and_latest_label_uses_query() -> void:
	var session: GameSession = GameSession.new(
		GameData.load_from(SyntheticData.write_package()),
		ScriptedInteraction.new([], fail_test),
		EventBus.new()
	)
	assert_true(session.reset_title())
	session.save_store = SaveStore.new(MemorySaveBackend.new())
	var timestamps: Array[int] = [100]
	session.timestamp_clock = func() -> int: return timestamps[0]
	for index: int in 6:
		timestamps[0] = 100 + index
		session.ctx.state.player.money = 1000 + index
		await SaveEntryFlow.autosave(session)
	for index: int in SaveStore.AUTO_SLOTS.size():
		var loaded: SaveLoadResult = session.save_store.load(SaveStore.AUTO_SLOTS[index])
		assert_eq(loaded.data.saved_at_unix, 103 + index)
		assert_eq(loaded.state.player.money, 1003 + index)
	var menu: SaveMenuSpec = SaveEntryFlow.build_menu(session, true)
	assert_eq(menu.slots.size(), 13)
	var summary: TextRef = menu.options[-1].label
	var label: TextRef = summary.args[0]
	assert_eq(label.id, &"ui:save.auto_latest")
	assert_eq(label.args, [3])
	assert_eq(SaveEntryFlow.build_menu(session, false).slots.size(), 10)
