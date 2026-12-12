# 需求：REQ-M12-RESTORE、REQ-M08-EXPLORE   验收：ACC-M03-LIFETIME、ACC-X-SAVE-RECOVER
# #321 航海日志：日期编码、满48条左移、页码，以及存档3→4迁移与往返。
extends GutTest


func entry(kind: int, subject: int) -> VoyageLogEntry:
	var result: VoyageLogEntry = VoyageLogEntry.new()
	result.kind = kind
	result.subject = subject
	return result


## ACC-M03-LIFETIME-C16
func test_date_code_round_trip_and_word_wrap() -> void:
	var calendar: Calendar = Calendar.new()
	calendar.year_offset = 3
	calendar.month = 4
	calendar.day = 9
	assert_eq(VoyageLogRules.date_code(calendar), 1249)
	assert_eq(VoyageLogRules.date_parts(1249), Vector3i(1504, 5, 10))
	calendar.year_offset = 255
	calendar.month = 11
	calendar.day = 30
	# (12*255+11)*31+30 = 95231，按WORD回绕为29695。
	assert_eq(VoyageLogRules.date_code(calendar), 29695)


## ACC-M03-LIFETIME-C16
func test_append_shifts_at_capacity_and_last_page() -> void:
	var log: Array[VoyageLogEntry] = []
	for index: int in 49:
		VoyageLogRules.append(log, entry(9, index))
	assert_eq(log.size(), 48)
	assert_eq(log[0].subject, 1)
	assert_eq(log[47].subject, 48)
	assert_eq(VoyageLogRules.last_page(0), 0)
	assert_eq(VoyageLogRules.last_page(6), 0)
	assert_eq(VoyageLogRules.last_page(7), 1)
	assert_eq(VoyageLogRules.last_page(48), 7)
	assert_eq(VoyageLogRules.fleet_class(20), 0)
	assert_eq(VoyageLogRules.fleet_class(24), 1)
	assert_eq(VoyageLogRules.fleet_class(25), 2)
	assert_eq(VoyageLogRules.fleet_class(67), 0)


## ACC-X-SAVE-RECOVER-C01
func test_version_three_save_migrates_to_empty_log_idempotently() -> void:
	var current: GameState = GameState.from_dict(SyntheticData.state_dict())
	var document: Dictionary = SaveData.capture(current, 101).to_dict()
	document["save_version"] = 3
	var state: Dictionary = document["state"]
	state.erase("voyage_log")
	var migrations: SaveMigrations = SaveMigrations.new()
	var migrated: Dictionary = migrations.migrate(document, 3)
	var version: int = migrated["save_version"]
	assert_eq(version, SaveData.SAVE_VERSION)
	var fields: Dictionary = migrated["state"]
	var migrated_log: Array = fields["voyage_log"]
	assert_eq(migrated_log, [])
	assert_false(state.has("voyage_log"), "迁移不改输入文档")
	# 幂等：再次套用第四步不改变结果；已有日志不被覆盖。
	var again: Dictionary = SaveMigrations._version_four(migrated.duplicate(true))
	var again_state: Dictionary = again["state"]
	var migrated_state: Dictionary = migrated["state"]
	assert_eq(again_state, migrated_state)
	var kept: Dictionary = document.duplicate(true)
	var kept_state: Dictionary = kept["state"]
	var row: Dictionary = {
		"date_code": 7, "kind": 0, "subject": 2, "detail": 1, "price_low": 0, "quantity": 0
	}
	kept_state["voyage_log"] = [row]
	var kept_fields: Dictionary = migrations.migrate(kept, 3)["state"]
	var kept_log: Array = kept_fields["voyage_log"]
	assert_eq(kept_log, [row])
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	backend.files["slot_01"] = JSON.stringify(document).to_utf8_buffer()
	var loaded: SaveLoadResult = SaveStore.new(backend).load("slot_01")
	assert_eq(loaded.error, OK)
	if loaded.error == OK:
		assert_true(loaded.state.voyage_log.is_empty())


## ACC-X-SAVE-RECOVER-C01
func test_save_round_trip_keeps_entries_and_omits_empty_log() -> void:
	var current: GameState = GameState.from_dict(SyntheticData.state_dict())
	assert_false(current.to_dict().has("voyage_log"), "空日志不改变旧快照形状")
	VoyageLogRules.append(current.voyage_log, entry(12, 3))
	current.voyage_log[0].price_low = 65535
	current.voyage_log[0].quantity = 10
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	var store: SaveStore = SaveStore.new(backend)
	assert_eq(store.save("slot_01", SaveData.capture(current, 102)), OK)
	var loaded: SaveLoadResult = store.load("slot_01")
	assert_eq(loaded.error, OK)
	if loaded.error != OK:
		return
	assert_eq(loaded.state.voyage_log.size(), 1)
	assert_eq(loaded.state.voyage_log[0].to_dict(), current.voyage_log[0].to_dict())
	var bad: Dictionary = current.to_dict()
	var rows: Array = bad["voyage_log"]
	var broken: Dictionary = rows[0]
	broken["quantity"] = 65536
	assert_null(GameState.from_dict(bad), "WORD越界拒绝，不截断掩盖")
