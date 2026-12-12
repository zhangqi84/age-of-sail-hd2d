# 需求：REQ-M11-PERSIST、REQ-M12-RESTORE   验收：ACC-X-SAVE-RECOVER、ACC-M11-PERSIST、ACC-M12-RESTORE
extends GutTest

const SAVE_ENTRY_FIXTURES = preload("res://tests/flows/app/test_save_entry.gd")


class MigrationFaultBackend:
	extends MemorySaveBackend
	var stage: String = ""
	var target_writes: int = 0

	func write_atomic(name: String, bytes: PackedByteArray) -> Error:
		if name == "auto_1":
			target_writes += 1
		if stage == "write" and name == "auto_1":
			return ERR_FILE_CANT_WRITE
		return super.write_atomic(name, bytes)

	func read(name: String) -> PackedByteArray:
		return (
			"different".to_utf8_buffer()
			if stage == "read" and name == "auto_1"
			else super.read(name)
		)

	func remove(name: String) -> Error:
		return ERR_FILE_CANT_WRITE if stage == name else super.remove(name)


var _directories: Array[String] = []
var _serial: int = 0


func after_each() -> void:
	for directory: String in _directories:
		for name: String in DirAccess.get_files_at(directory):
			assert_eq(DirAccess.remove_absolute(directory.path_join(name)), OK)
		assert_eq(DirAccess.remove_absolute(directory), OK)
	_directories.clear()


func _backend(disk: bool) -> SaveBackend:
	if not disk:
		return MemorySaveBackend.new()
	_serial += 1
	var directory: String = "user://m5b_auto_boundary_%d" % _serial
	assert_false(DirAccess.dir_exists_absolute(directory), "独占临时目录不能复用残留文件")
	_directories.append(directory)
	return UserDirSaveBackend.new(directory)


func _saved(time: int, kind: StringName = &"auto") -> SaveData:
	return SaveData.capture(GameState.from_dict(SyntheticData.state_dict()), time, kind, &"port")


func _bytes(reason: StringName = &"", time: int = 100) -> PackedByteArray:
	if reason == &"json":
		return "{bad".to_utf8_buffer()
	var saved: SaveData = _saved(time)
	if reason == &"content_packs":
		var pack: Dictionary = {"id": "uninstalled", "version": "1.0", "sha256": "0".repeat(64)}
		saved.content_packs = [pack]
		saved.state["meta"]["content_packs"] = [pack]
	var document: Dictionary = saved.to_dict()
	if reason == &"save_version":
		document["save_version"] = SaveData.SAVE_VERSION + 1
	return JSON.stringify(document).to_utf8_buffer()


func _status(store: SaveStore, slot: String) -> SaveSlotStatus:
	for status: SaveSlotStatus in store.list_status():
		if status.slot == slot:
			return status
	return null


func _diagnostic(code: StringName) -> Dictionary:
	for row: Dictionary in Diagnostics.history():
		if row["code"] == code:
			return row["data"]
	return {}


## ACC-X-SAVE-RECOVER-C01、ACC-M11-PERSIST-C11：三类自动档不可读原因、轮换优先与菜单分类保持一致。
func test_auto_invalid_reason_matrix_memory_and_real_files() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	var reasons: Array[StringName] = [&"json", &"save_version", &"content_packs"]
	var labels: Array[StringName] = [
		&"ui:save.corrupt_slot", &"ui:save.version_slot", &"ui:save.content_slot"
	]
	for disk: bool in [false, true]:
		for index: int in reasons.size():
			var backend: SaveBackend = _backend(disk)
			var store: SaveStore = SaveStore.new(backend)
			assert_eq(store.save("auto_1", _saved(100)), OK)
			assert_eq(backend.write_atomic("auto_2", _bytes(reasons[index])), OK)
			assert_eq(store.save("auto_3", _saved(90)), OK)
			var raw: PackedByteArray = backend.read("auto_2")
			var status: SaveSlotStatus = _status(store, "auto_2")
			assert_true(status.exists)
			assert_false(status.valid)
			assert_eq(status.reason, reasons[index])
			assert_eq(store.next_auto_slot(), "auto_2")
			assert_eq(store.latest_auto_status().slot, "auto_1")
			session.save_store = store
			var menu: SaveMenuSpec = SaveEntryFlow.build_menu(session, true)
			assert_eq(menu.options[11].label.id, labels[index])
			assert_false(menu.options[11].enabled)
			assert_eq(backend.read("auto_2"), raw, "分类和轮换只读查询不修复源文件")


## ACC-X-SAVE-RECOVER-C02、ACC-M11-PERSIST-C12：旧auto的三种无效分类均保留原件/备份；
## 不混入十四槽状态，但读档菜单以“不可读”显示（C8），不会从列表消失。
func test_invalid_legacy_reason_matrix_keeps_source_and_backup() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	var labels: Dictionary = {
		&"json": &"ui:save.corrupt_slot",
		&"save_version": &"ui:save.version_slot",
		&"content_packs": &"ui:save.content_slot"
	}
	for disk: bool in [false, true]:
		for reason: StringName in [&"json", &"save_version", &"content_packs"]:
			var backend: SaveBackend = _backend(disk)
			assert_eq(backend.write_atomic("auto", _bytes()), OK)
			assert_eq(backend.write_atomic("auto", _bytes(reason)), OK)
			var original: PackedByteArray = backend.read("auto")
			var backup: PackedByteArray = backend.read("auto.bak")
			Diagnostics.clear()
			var store: SaveStore = SaveStore.new(backend)
			assert_ne(store.migrate_legacy_auto(), OK)
			var details: Dictionary = _diagnostic(&"persist.legacy_auto_invalid")
			var actual_reason: StringName = details.get("reason", &"")
			assert_eq(actual_reason, reason)
			assert_eq(backend.read("auto"), original)
			assert_eq(backend.read("auto.bak"), backup)
			assert_false(backend.list().has("auto_1"))
			assert_eq(store.list().size(), 0)
			for status: SaveSlotStatus in store.list_status():
				assert_ne(status.slot, "auto")
			var legacy: SaveSlotStatus = store.legacy_auto_status()
			assert_not_null(legacy)
			assert_true(legacy.exists)
			assert_false(legacy.valid)
			assert_eq(legacy.reason, reason)
			session.save_store = store
			var menu: SaveMenuSpec = SaveEntryFlow.build_menu(session, true)
			var last: MenuOption = menu.options[-1]
			assert_eq(menu.slots[-1].slot, SaveStore.LEGACY_AUTO_SLOT)
			var expected_label: StringName = labels[reason]
			assert_eq(last.label.id, expected_label)
			var name_ref: TextRef = last.label.args[0]
			assert_eq(name_ref.id, &"ui:save.legacy_auto")
			assert_false(last.enabled)
			for status: SaveSlotStatus in SaveEntryFlow.build_menu(session, false).slots:
				assert_ne(status.slot, SaveStore.LEGACY_AUTO_SLOT, "保存菜单不能写旧槽")
			assert_eq(backend.read("auto"), original, "显示不修改、不删除原件")


## ACC-X-SAVE-RECOVER-C03、ACC-M11-PERSIST-C13：目标auto1存在即保留旧文件，不以有效性覆盖目标。
func test_existing_auto_one_keeps_all_legacy_bytes() -> void:
	for disk: bool in [false, true]:
		for invalid_target: bool in [false, true]:
			var backend: SaveBackend = _backend(disk)
			assert_eq(backend.write_atomic("auto", _bytes()), OK)
			assert_eq(backend.write_atomic("auto", _bytes(&"json")), OK)
			assert_eq(
				backend.write_atomic("auto_1", _bytes(&"json" if invalid_target else &"", 200)), OK
			)
			var original: PackedByteArray = backend.read("auto")
			var backup: PackedByteArray = backend.read("auto.bak")
			var target: PackedByteArray = backend.read("auto_1")
			Diagnostics.clear()
			assert_eq(SaveStore.new(backend).migrate_legacy_auto(), OK)
			assert_eq(backend.read("auto"), original)
			assert_eq(backend.read("auto.bak"), backup)
			assert_eq(backend.read("auto_1"), target)
			assert_eq(Diagnostics.history().size(), 1)
			var row: Dictionary = Diagnostics.history()[0]
			var code: StringName = row["code"]
			assert_eq(code, &"persist.legacy_auto_kept")


## ACC-X-SAVE-RECOVER-C04、ACC-M11-PERSIST-C14：写入/读回/删auto失败均保留原件，批准保留bak。
func test_migration_fault_stages_preserve_both_original_files() -> void:
	for stage: String in ["write", "read", "auto"]:
		var backend: MigrationFaultBackend = MigrationFaultBackend.new()
		var original: PackedByteArray = _bytes(&"", 200)
		var backup: PackedByteArray = _bytes(&"", 100)
		assert_eq(backend.write_atomic("auto", backup), OK)
		assert_eq(backend.write_atomic("auto", original), OK)
		backend.stage = stage
		Diagnostics.clear()
		assert_ne(SaveStore.new(backend).migrate_legacy_auto(), OK)
		assert_eq(backend.read("auto"), original, "失败阶段=" + stage)
		assert_eq(
			backend.read("auto.bak").hex_encode().sha256_text(),
			backup.hex_encode().sha256_text(),
			"备份字节必须保留，失败阶段=" + stage
		)
		var detail: Dictionary = _diagnostic(&"persist.legacy_auto_failed")
		assert_true(detail.has("error"))


## ACC-X-SAVE-RECOVER-C05、ACC-M11-PERSIST-C15：最新/最旧并列均取前槽，manual时间及内容不参与自动轮换。
func test_time_ties_slot_order_and_manual_bytes_are_unchanged() -> void:
	for disk: bool in [false, true]:
		var backend: SaveBackend = _backend(disk)
		var store: SaveStore = SaveStore.new(backend)
		assert_eq(store.save("slot_01", _saved(0, &"manual")), OK)
		assert_eq(store.save("slot_10", _saved(999, &"manual")), OK)
		var first: PackedByteArray = backend.read("slot_01")
		var last: PackedByteArray = backend.read("slot_10")
		for slot: String in SaveStore.AUTO_SLOTS:
			assert_eq(store.save(slot, _saved(100)), OK)
		assert_eq(store.next_auto_slot(), "auto_1")
		assert_eq(store.latest_auto_status().slot, "auto_1")
		assert_eq(store.save("auto_1", _saved(200)), OK)
		assert_eq(store.next_auto_slot(), "auto_2")
		assert_eq(store.latest_auto_status().slot, "auto_1")
		assert_eq(backend.read("slot_01"), first)
		assert_eq(backend.read("slot_10"), last)
		var statuses: Array[SaveSlotStatus] = store.list_status()
		assert_eq(statuses[0].slot, "slot_01")
		assert_eq(statuses[9].slot, "slot_10")
		assert_eq(statuses[10].slot, "auto_1")
		assert_eq(statuses[11].slot, "auto_2")
		assert_eq(statuses[12].slot, "auto_3")
		assert_eq(statuses[13].slot, "suspend")


## ACC-M11-PERSIST-C10：现代进港自动保存使用独立槽，保持十个手动槽，与原版四入口分列。
func test_port_autosave_preserves_manual_slots_and_state() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	assert_true(session.reset_title())
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	session.save_store = SaveStore.new(backend)
	session.timestamp_clock = func() -> int: return 123
	session.ctx.state.world.current_port_id = 0
	var manual_bytes: Array[PackedByteArray] = []
	for index: int in SaveEntryFlow.MANUAL_SLOT_COUNT:
		var slot: String = "slot_%02d" % (index + 1)
		assert_eq(session.save_store.save(slot, _saved(index, &"manual")), OK)
		manual_bytes.append(backend.read(slot))
	var city: SAVE_ENTRY_FIXTURES.EntryCity = SAVE_ENTRY_FIXTURES.EntryCity.new()
	city.store = session.save_store
	session.ctx.services.city = city
	var before: Dictionary = session.ctx.state.to_dict()
	await PortFlow.run(session)
	assert_true(city.entered)
	var loaded: SaveLoadResult = session.save_store.load("auto_1")
	assert_eq(loaded.error, OK)
	assert_eq(loaded.data.kind, &"auto")
	assert_eq(loaded.data.saved_at_unix, 123)
	assert_eq(session.ctx.state.to_dict(), before)
	for index: int in SaveEntryFlow.MANUAL_SLOT_COUNT:
		assert_eq(backend.read("slot_%02d" % (index + 1)), manual_bytes[index])
	assert_eq(
		SaveEntryFlow.build_menu(session, false).slots.size(), SaveEntryFlow.MANUAL_SLOT_COUNT
	)


## ACC-X-SAVE-RECOVER-C07、ACC-M11-PERSIST-C16：迁移后保留孤立bak，隐藏且绝不据它恢复。
func test_orphan_backup_remains_invisible_and_never_restores_auto() -> void:
	for disk: bool in [false, true]:
		var backend: SaveBackend = _backend(disk)
		var backup: PackedByteArray = _bytes(&"", 100)
		var original: PackedByteArray = _bytes(&"", 200)
		assert_eq(backend.write_atomic("auto", backup), OK)
		assert_eq(backend.write_atomic("auto", original), OK)
		var store: SaveStore = SaveStore.new(backend)
		assert_eq(store.migrate_legacy_auto(), OK)
		assert_true(backend.read("auto").is_empty())
		assert_eq(backend.read("auto.bak"), backup)
		assert_eq(backend.read("auto_1"), original)
		for status: SaveSlotStatus in store.list_status():
			assert_false(status.slot in ["auto", "auto.bak"])
		assert_eq(backend.remove("auto_1"), OK)
		assert_eq(store.migrate_legacy_auto(), OK)
		assert_false(backend.list().has("auto"))
		assert_false(backend.list().has("auto_1"))
		assert_eq(backend.read("auto.bak"), backup)
		assert_eq(store.list().size(), 0)


## ACC-X-SAVE-RECOVER-C08、ACC-M11-PERSIST-C17：删除失败后重启只再删auto，不覆盖已读回auto1。
func test_delete_retry_is_idempotent_and_does_not_rewrite_auto_one() -> void:
	var backend: MigrationFaultBackend = MigrationFaultBackend.new()
	var backup: PackedByteArray = _bytes(&"", 100)
	var original: PackedByteArray = _bytes(&"", 200)
	assert_eq(backend.write_atomic("auto", backup), OK)
	assert_eq(backend.write_atomic("auto", original), OK)
	backend.stage = "auto"
	Diagnostics.clear()
	assert_eq(SaveStore.new(backend).migrate_legacy_auto(), ERR_FILE_CANT_WRITE)
	assert_eq(backend.target_writes, 1)
	assert_eq(backend.read("auto_1"), original)
	var details: Dictionary = _diagnostic(&"persist.legacy_auto_failed")
	var error: int = details.get("error", OK)
	assert_eq(error, ERR_FILE_CANT_WRITE)
	backend.stage = ""
	assert_eq(SaveStore.new(backend).migrate_legacy_auto(), OK)
	assert_true(backend.read("auto").is_empty())
	assert_eq(backend.read("auto.bak"), backup)
	assert_eq(backend.read("auto_1"), original)
	assert_eq(backend.target_writes, 1)
	assert_eq(SaveStore.new(backend).migrate_legacy_auto(), OK)
	assert_eq(backend.target_writes, 1)


## ACC-X-SAVE-RECOVER-C09、ACC-M11-PERSIST-C18：相同无效auto/auto1不足以证明已迁移，仍保留。
func test_equal_but_invalid_target_does_not_authorize_source_delete() -> void:
	for disk: bool in [false, true]:
		var backend: SaveBackend = _backend(disk)
		var raw: PackedByteArray = _bytes(&"json")
		assert_eq(backend.write_atomic("auto", raw), OK)
		assert_eq(backend.write_atomic("auto_1", raw), OK)
		Diagnostics.clear()
		assert_eq(SaveStore.new(backend).migrate_legacy_auto(), OK)
		assert_eq(backend.read("auto"), raw)
		assert_eq(backend.read("auto_1"), raw)
		var row: Dictionary = Diagnostics.history()[0]
		var code: StringName = row["code"]
		assert_eq(code, &"persist.legacy_auto_kept")


class CountingBackend:
	extends MemorySaveBackend
	var reads: Dictionary = {}

	func read(name: String) -> PackedByteArray:
		var count: int = reads.get(name, 0)
		reads[name] = count + 1
		return super.read(name)


## C9：构建菜单与选择自动槽各只解码一次，不按自动槽逐个重复完整解码。
func test_menu_and_next_auto_slot_decode_each_slot_once() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	var backend: CountingBackend = CountingBackend.new()
	var store: SaveStore = SaveStore.new(backend)
	assert_eq(store.save("slot_01", _saved(50, &"manual")), OK)
	for index: int in 3:
		assert_eq(store.save(SaveStore.AUTO_SLOTS[index], _saved(100 + index)), OK)
	session.save_store = store
	backend.reads.clear()
	var menu: SaveMenuSpec = SaveEntryFlow.build_menu(session, true)
	for slot: String in ["slot_01", "auto_1", "auto_2", "auto_3"]:
		var reads: int = backend.reads.get(slot, 0)
		assert_eq(reads, 1, slot)
	var latest_name: TextRef = menu.options[12].label.args[0]
	assert_eq(latest_name.id, &"ui:save.auto_latest")
	backend.reads.clear()
	assert_eq(store.next_auto_slot(), "auto_1")
	assert_false(backend.reads.has("slot_01"), "选自动槽只看三个自动槽")
	for slot: String in SaveStore.AUTO_SLOTS:
		var reads: int = backend.reads.get(slot, 0)
		assert_eq(reads, 1, slot)
