# 需求：REQ-M12-RESTORE   验收：ACC-M12-RESTORE、ACC-X-SAVE-RECOVER
extends GutTest


func test_actual_atomic_replace_backup_read_and_traversal() -> void:
	# 专用测试目录；不接触user://saves的真实玩家文件。
	var root: String = "user://m3_a_storage_test"
	var backend: UserDirSaveBackend = UserDirSaveBackend.new(root)
	var first: PackedByteArray = "第一份完整存档".to_utf8_buffer()
	var second: PackedByteArray = "第二份完整存档".to_utf8_buffer()
	assert_eq(backend.write_atomic("slot_01", first), OK)
	assert_eq(backend.write_atomic("slot_01", second), OK)
	assert_eq(backend.read("slot_01"), second)
	assert_eq(PackFiles.read_bytes(root.path_join("slot_01.bak")), first)
	assert_false(PackFiles.exists(root.path_join("slot_01.json.tmp")))
	assert_true(backend.list().has("slot_01"))
	assert_eq(backend.write_atomic("../escape", first), ERR_INVALID_PARAMETER)
	assert_eq(
		UserDirSaveBackend.new("res://saves").write_atomic("auto", first), ERR_INVALID_PARAMETER
	)
	# 残留临时文件不影响正式读回，下次写入覆盖临时文件。
	var pending: FileAccess = FileAccess.open(root.path_join("slot_01.json.tmp"), FileAccess.WRITE)
	pending.store_buffer("half".to_utf8_buffer())
	pending.close()
	assert_eq(backend.read("slot_01"), second)
	assert_eq(backend.write_atomic("slot_01", first), OK)
	assert_eq(PackFiles.read_bytes(root.path_join("slot_01.bak")), second)
	assert_eq(backend.remove("slot_01"), OK)
	assert_true(backend.read("slot_01").is_empty())


class RejectMigratedRead:
	extends UserDirSaveBackend

	func read(name: String) -> PackedByteArray:
		return "bad".to_utf8_buffer() if name == "auto_1" else super.read(name)


# 验收：ACC-X-SAVE-RECOVER
func test_legacy_auto_real_files_success_and_failed_readback() -> void:
	var directory: String = "user://m5_b_legacy_auto_test"
	var backend: UserDirSaveBackend = UserDirSaveBackend.new(directory)
	for name: String in ["auto", "auto.bak", "auto_1", "auto_1.bak"]:
		backend.remove(name)
	var data: SaveData = SaveData.capture(
		GameState.from_dict(SyntheticData.state_dict()), 123, &"auto", &"port"
	)
	var bytes: PackedByteArray = JSON.stringify(data.to_dict()).to_utf8_buffer()
	assert_eq(backend.write_atomic("auto", bytes), OK)
	assert_eq(backend.write_atomic("auto", bytes), OK)
	var store: SaveStore = SaveStore.new(backend)
	assert_false(SaveStore.SLOTS.has("auto"))
	for status: SaveSlotStatus in store.list_status():
		assert_ne(status.slot, "auto")
	assert_eq(store.migrate_legacy_auto(), OK)
	assert_eq(backend.read("auto_1"), bytes)
	assert_true(backend.read("auto").is_empty())
	assert_eq(backend.read("auto.bak"), bytes, "批准6230864539：孤立备份保留且列表隐藏")
	assert_eq(backend.remove("auto_1"), OK)
	assert_eq(backend.write_atomic("auto", bytes), OK)
	var broken: RejectMigratedRead = RejectMigratedRead.new(directory)
	assert_ne(SaveStore.new(broken).migrate_legacy_auto(), OK)
	assert_eq(backend.read("auto"), bytes)
	assert_eq(backend.remove("../auto.bak"), ERR_INVALID_PARAMETER)
	for name: String in ["auto", "auto.bak", "auto_1", "auto_1.bak"]:
		backend.remove(name)
	assert_eq(DirAccess.remove_absolute(directory), OK)
