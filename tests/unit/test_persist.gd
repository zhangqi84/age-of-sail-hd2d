# 需求：REQ-M12-RESTORE   验收：ACC-M12-RESTORE、ACC-X-SAVE-RECOVER
extends GutTest


func test_real_pack_loader_initials_integrate_with_old_save() -> void:
	var data: GameData = GameData.load_from(PackFixture.write_package(), ["ext_demo"])
	assert_not_null(data)
	var current: GameState = GameState.from_dict(SyntheticData.state_dict())
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	var store: SaveStore = SaveStore.new(backend, data)
	assert_eq(store.save("slot_02", SaveData.capture(current, 104)), OK)
	var loaded: SaveLoadResult = store.load("slot_02")
	assert_eq(loaded.error, OK)
	if loaded.error != OK:
		return
	assert_not_null(loaded.state.person(1000))
	assert_eq(loaded.state.meta.content_packs, data.packs())
	assert_eq(loaded.state.rng.main.seed_state, current.rng.main.seed_state)
	assert_eq(loaded.state.person(0).to_dict(), current.person(0).to_dict())
	assert_eq(store.save("slot_02", SaveData.capture(loaded.state, 105)), OK)
	assert_eq(store.load("slot_02").state.to_dict(), loaded.state.to_dict())


func test_roundtrip_summary_backup_delete_and_fault_transaction() -> void:
	var current: GameState = GameState.from_dict(SyntheticData.state_dict())
	var data: SaveData = SaveData.capture(current, 100)
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	var events: EventBus = EventBus.new()
	var store: SaveStore = SaveStore.new(backend, null, events)
	assert_eq(store.save("slot_01", data), OK)
	var original: PackedByteArray = backend.read("slot_01")
	data.state["player"]["money"] = 123
	backend.fail_write = true
	assert_eq(store.save("slot_01", data), ERR_FILE_CANT_WRITE)
	assert_eq(backend.read("slot_01"), original)
	backend.fail_write = false
	backend.quota = 1
	assert_eq(store.save("slot_01", data), ERR_OUT_OF_MEMORY)
	assert_eq(backend.read("slot_01"), original)
	backend.quota = 2147483647
	assert_eq(store.save("slot_01", data), OK)
	assert_eq(backend.read("slot_01.bak"), original)
	var restored: SaveLoadResult = store.load("slot_01")
	assert_eq(restored.error, OK)
	assert_eq(restored.state.player.money, 123)
	assert_eq(current.player.money, 10000)
	assert_eq(restored.state.calendar.to_dict(), current.calendar.to_dict())
	var slots: Array[SaveSlotInfo] = store.list()
	assert_eq(slots.size(), 1)
	assert_eq(slots[0].saved_at_unix, 100)
	assert_eq(slots[0].hero_id, current.player.hero_id)
	backend.files["slot_01"] = "{bad".to_utf8_buffer()
	assert_eq(store.load("slot_01").error, ERR_PARSE_ERROR)
	assert_eq(current.player.money, 10000)
	assert_eq(store.delete("slot_01"), OK)
	assert_eq(store.list().size(), 0)
	assert_eq(store.save("../escape", data), ERR_INVALID_PARAMETER)
	assert_eq(store.delete("slot_11"), ERR_INVALID_PARAMETER)


func test_validation_versions_and_test_only_migration() -> void:
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	var current: GameState = GameState.from_dict(SyntheticData.state_dict())
	var data: SaveData = SaveData.capture(current, 101, &"suspend", &"sea")
	var document: Dictionary = data.to_dict()
	document["save_version"] = 0
	backend.files["suspend"] = JSON.stringify(document).to_utf8_buffer()
	assert_ne(SaveStore.new(backend).load("suspend").error, OK)
	var migrations: SaveMigrations = SaveMigrations.new()
	assert_true(migrations.register(0, _migration))
	var store: SaveStore = SaveStore.new(backend, null, null, migrations)
	assert_eq(store.load("suspend").error, OK)
	assert_eq(store.list()[0].port_id, -1)
	var original_version: int = document["save_version"]
	assert_eq(original_version, 0, "迁移不修改输入")
	document["save_version"] = SaveData.SAVE_VERSION + 1
	backend.files["suspend"] = JSON.stringify(document).to_utf8_buffer()
	assert_eq(store.load("suspend").reason, &"save_version")
	document = data.to_dict()
	document["rules_version"] = "older"
	document["state"]["meta"]["rules_version"] = "older"
	backend.files["suspend"] = JSON.stringify(document).to_utf8_buffer()
	assert_eq(store.load("suspend").error, OK)
	document["state"]["calendar"]["month"] = 13
	backend.files["suspend"] = JSON.stringify(document).to_utf8_buffer()
	assert_eq(store.load("suspend").reason, &"state")


func test_missing_mismatched_and_added_pack_initials() -> void:
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	var game_data: GameData = GameData.load_from(SyntheticData.write_package())
	var current: GameState = GameState.from_dict(SyntheticData.state_dict())
	var data: SaveData = SaveData.capture(current, 102)
	var pack: Dictionary = {"id": "ext_test", "version": "1.0", "sha256": "0".repeat(64)}
	data.content_packs = [pack]
	data.state["meta"]["content_packs"] = [pack]
	var store: SaveStore = SaveStore.new(backend, game_data)
	assert_eq(store.save("auto_1", data), OK)
	assert_eq(store.load("auto_1").reason, &"content_packs")
	game_data._packs = [{"id": "ext_test", "version": "2.0", "sha256": "0".repeat(64)}]
	assert_eq(store.load("auto_1").reason, &"content_packs")
	game_data._packs = [pack]
	assert_eq(store.load("auto_1").error, OK)
	data = SaveData.capture(current, 103)
	assert_eq(store.save("auto_1", data), OK)
	var person: Dictionary = current.person(1).to_dict()
	person["id"] = 1000
	person["fleet_link"] = "none"
	person["fleet_uid"] = -1
	game_data._pack_initials["ext_test"] = {"persons": [person]}
	var restored: SaveLoadResult = store.load("auto_1")
	assert_eq(restored.error, OK)
	assert_not_null(restored.state.person(1000))
	assert_eq(restored.state.meta.content_packs, [pack])
	assert_null(current.person(1000))
	person["id"] = 0
	game_data._pack_initials["ext_test"] = {"persons": [person]}
	assert_eq(store.load("auto_1").reason, &"pack_initial")
	assert_eq(current.person(0).id, 0)


func _migration(value: Dictionary) -> Dictionary:
	value["save_version"] = 1
	return value


func test_legacy_nation_events_load_from_matching_initial_record_only() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var initial: Array = data._initial.nations
	initial[0]["event_port_ids"] = [41, 99, 129, 200, 254, 255, 0]
	var state: GameState = GameState.from_dict(data.initial_state())
	var document: Dictionary = SaveData.capture(state, 106).to_dict()
	var nations: Array = document.state.nations
	for row: Dictionary in nations:
		row.erase("event_port_ids")
	# 有该字段的新档必须保留现值，不能被初态覆盖；按id查找而非数组位置。
	nations[1]["event_port_ids"] = [7, 6, 5, 4, 3, 2, 1]
	nations.reverse()
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	backend.files["slot_01"] = JSON.stringify(document).to_utf8_buffer()
	var store: SaveStore = SaveStore.new(backend, data)
	var loaded: SaveLoadResult = store.load("slot_01")
	assert_eq(loaded.error, OK)
	if loaded.error != OK:
		return
	assert_eq(
		BattleWorldCommit.nation(loaded.state, 0).event_port_ids, [41, 99, 129, 200, 254, 255, 0]
	)
	assert_eq(BattleWorldCommit.nation(loaded.state, 1).event_port_ids, [7, 6, 5, 4, 3, 2, 1])
	assert_eq(store.save("slot_02", SaveData.capture(loaded.state, 107)), OK)
	assert_eq(store.load("slot_02").state.to_dict(), loaded.state.to_dict())
	assert_eq(SaveData.SAVE_VERSION, 6)
	# 没有同国初值不可伪造FF。
	initial.remove_at(0)
	assert_ne(store.load("slot_01").error, OK)
	# 已有字段畸形不可用默认值掩盖。
	for row: Dictionary in nations:
		if row.id == 0:
			row["event_port_ids"] = [256, 0, 0, 0, 0, 0, 0]
	backend.files["slot_01"] = JSON.stringify(document).to_utf8_buffer()
	assert_ne(store.load("slot_01").error, OK)


## #1904：精细航向只在本步，旧档仍以八向和原有的格内分数恢复。
func test_legacy_sea_save_keeps_position_and_heading_after_course_upgrade() -> void:
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	var fleet: Fleet = state.player_fleet()
	fleet.heading = 7
	fleet.fraction_x = 17
	fleet.fraction_y = 59
	var old: Dictionary = SaveData.capture(state, 109, &"suspend", &"sea").to_dict()
	old["rules_version"] = "1"
	old["state"]["meta"]["rules_version"] = "1"
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	backend.files["suspend"] = JSON.stringify(old).to_utf8_buffer()
	var store: SaveStore = SaveStore.new(backend)
	var result: SaveLoadResult = store.load("suspend")
	assert_eq(result.error, OK)
	if result.error != OK:
		return
	var restored: Fleet = result.state.player_fleet()
	assert_eq(restored.heading, 7)
	assert_eq(Vector2i(restored.fraction_x, restored.fraction_y), Vector2i(17, 59))
	assert_eq(result.state.meta.rules_version, "2")
	var saved: SaveData = SaveData.capture(result.state, 110, &"suspend", &"sea")
	assert_eq(saved.rules_version, "2")
	assert_eq(store.save("suspend", saved), OK)
	assert_eq(store.load("suspend").state.to_dict(), result.state.to_dict())
