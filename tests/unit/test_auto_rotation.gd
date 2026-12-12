# 需求：REQ-M11-PERSIST   验收：ACC-X-SAVE-RECOVER、ACC-M11-PERSIST
extends GutTest


class BrokenReadback:
	extends MemorySaveBackend

	func read(name: String) -> PackedByteArray:
		return "{bad".to_utf8_buffer() if name == "auto_1" else super.read(name)


func saved(time: int) -> SaveData:
	return SaveData.capture(GameState.from_dict(SyntheticData.state_dict()), time, &"auto", &"port")


# 验收：ACC-X-SAVE-RECOVER
func test_rotation_empty_invalid_oldest_and_tie() -> void:
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	var store: SaveStore = SaveStore.new(backend)
	assert_true(store.has_method("next_auto_slot"))
	if not store.has_method("next_auto_slot"):
		return
	for number: int in 3:
		assert_eq(str(store.call("next_auto_slot")), "auto_%d" % (number + 1))
		assert_eq(store.save("auto_%d" % (number + 1), saved(10 + number)), OK)
	assert_eq(str(store.call("next_auto_slot")), "auto_1")
	backend.files["auto_2"] = "bad".to_utf8_buffer()
	assert_eq(str(store.call("next_auto_slot")), "auto_2")
	assert_eq(store.save("auto_2", saved(10)), OK)
	assert_eq(str(store.call("next_auto_slot")), "auto_1")
	var latest: SaveSlotStatus = store.call("latest_auto_status")
	assert_eq(latest.slot, "auto_3")
	backend.files.erase("auto_3")
	backend.files["auto_1"] = "bad".to_utf8_buffer()
	assert_eq(str(store.call("next_auto_slot")), "auto_3", "空槽先于损坏槽")


# 验收：ACC-X-SAVE-RECOVER
func test_legacy_migration_readback_and_failures_keep_original() -> void:
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	var bytes: PackedByteArray = JSON.stringify(saved(50).to_dict()).to_utf8_buffer()
	backend.files["auto"] = bytes
	backend.files["auto.bak"] = bytes
	var store: SaveStore = SaveStore.new(backend)
	assert_true(store.has_method("migrate_legacy_auto"))
	if not store.has_method("migrate_legacy_auto"):
		return
	assert_eq(migrate(store), OK)
	assert_false(backend.files.has("auto"))
	assert_eq(backend.read("auto.bak"), bytes, "批准6230864539：孤立备份保留")
	assert_eq(store.load("auto_1").data.saved_at_unix, 50)
	backend.files["auto"] = bytes
	assert_eq(migrate(store), OK)
	assert_false(backend.files.has("auto"), "相同且完整校验通过的auto1只重试删除旧auto")
	backend.files.erase("auto_1")
	backend.files["auto"] = "bad".to_utf8_buffer()
	assert_ne(migrate(store), OK)
	assert_eq(backend.files["auto"], "bad".to_utf8_buffer())
	var broken: BrokenReadback = BrokenReadback.new()
	broken.files["auto"] = bytes
	store = SaveStore.new(broken)
	assert_ne(migrate(store), OK)
	assert_eq(broken.files["auto"], bytes)


func migrate(store: SaveStore) -> int:
	var result: int = store.call("migrate_legacy_auto")
	return result
