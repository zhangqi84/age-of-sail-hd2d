# 需求：REQ-M11-PERSIST、REQ-M12-RESTORE   验收：ACC-X-SAVE-RECOVER
# #221 T3：自动槽子族之外的手动槽恢复与异常生命周期（内存后端故障注入）。
extends GutTest


func _state() -> GameState:
	return GameState.from_dict(SyntheticData.state_dict())


func _valid_bytes(state: GameState, stamp: int = 100) -> PackedByteArray:
	var data: SaveData = SaveData.capture(state, stamp, &"manual", &"sea")
	return JSON.stringify(data.to_dict()).to_utf8_buffer()


## ACC-X-SAVE-RECOVER-C06
## 手动槽的坏 JSON、空文件、未来版本各自分类为存在但无效，不被当作空槽，也不出现在可读列表；
## 同一后端的其他有效手动槽不受影响，仍可读回。
func test_manual_slots_classify_corrupt_empty_and_future_without_hiding_valid_ones() -> void:
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	var store: SaveStore = SaveStore.new(backend)
	var state: GameState = _state()
	state.player.money = 4242
	backend.files["slot_01"] = _valid_bytes(state)
	backend.files["slot_02"] = "broken".to_utf8_buffer()
	backend.files["slot_03"] = PackedByteArray([0])
	var future: Dictionary = SaveData.capture(state, 100).to_dict()
	future.save_version = SaveData.SAVE_VERSION + 1
	backend.files["slot_04"] = JSON.stringify(future).to_utf8_buffer()
	var rows: Array[SaveSlotStatus] = store.list_status()
	assert_true(rows[0].valid)
	assert_eq(rows[1].reason, &"json")
	assert_true(rows[1].exists and not rows[1].valid)
	assert_true(rows[2].exists and not rows[2].valid, "单字节垃圾不是空槽")
	assert_eq(rows[3].reason, &"save_version")
	assert_false(rows[4].exists)
	var listed: Array[SaveSlotInfo] = store.list()
	assert_eq(listed.size(), 1)
	assert_eq(listed[0].slot, "slot_01")
	assert_eq(store.load("slot_01").state.player.money, 4242)
	assert_eq(store.load("slot_02").error, ERR_PARSE_ERROR)
	assert_eq(store.load("slot_04").error, ERR_FILE_UNRECOGNIZED)


## ACC-X-SAVE-RECOVER-C06
## 写入失败与配额不足都不破坏已有有效手动档：原字节逐字节保留、仍可读回；
## 无效旧档可被一次成功的保存覆盖恢复，覆盖不依赖旧文件内容；非法槽名与空数据被拒绝。
func test_failed_write_keeps_old_manual_slot_and_valid_write_recovers_corrupt_one() -> void:
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	var store: SaveStore = SaveStore.new(backend)
	var state: GameState = _state()
	state.player.money = 111
	assert_eq(store.save("slot_05", SaveData.capture(state, 1, &"manual", &"sea")), OK)
	var original: PackedByteArray = backend.files["slot_05"].duplicate()
	state.player.money = 222
	var replacement: SaveData = SaveData.capture(state, 2, &"manual", &"sea")
	backend.fail_write = true
	assert_eq(store.save("slot_05", replacement), ERR_FILE_CANT_WRITE)
	backend.fail_write = false
	assert_eq(backend.files["slot_05"], original, "写失败不改原字节")
	assert_eq(store.load("slot_05").state.player.money, 111)
	backend.quota = 8
	assert_eq(store.save("slot_05", replacement), ERR_OUT_OF_MEMORY)
	backend.quota = 2147483647
	assert_eq(backend.files["slot_05"], original, "配额不足不改原字节")
	assert_eq(store.save("not_a_slot", replacement), ERR_INVALID_PARAMETER)
	assert_eq(store.save("slot_05", null), ERR_INVALID_PARAMETER)
	assert_false(backend.files.has("not_a_slot"))
	backend.files["slot_06"] = "broken".to_utf8_buffer()
	assert_eq(store.save("slot_06", replacement), OK)
	var rows: Array[SaveSlotStatus] = store.list_status()
	assert_true(rows[5].valid, "有效保存覆盖恢复坏槽")
	assert_eq(store.load("slot_06").state.player.money, 222)
	assert_eq(store.delete("slot_06"), OK)
	assert_false(store.list_status()[5].exists)
	assert_eq(store.delete("unknown"), ERR_INVALID_PARAMETER)


## ACC-X-SAVE-RECOVER-C06
## 不从 .bak 自动恢复手动槽：坏手动槽即使有有效备份也仍报无效，必须由玩家重新保存；
## 孤立 .bak 不进入列表。
func test_manual_slot_never_recovers_from_backup_file() -> void:
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	var store: SaveStore = SaveStore.new(backend)
	backend.files["slot_07.bak"] = _valid_bytes(_state())
	backend.files["slot_07"] = "broken".to_utf8_buffer()
	var status: SaveSlotStatus = store.list_status()[6]
	assert_true(status.exists and not status.valid)
	assert_eq(status.reason, &"json")
	assert_eq(store.list().size(), 0)
	assert_eq(store.load("slot_07").error, ERR_PARSE_ERROR)
	backend.files.erase("slot_07")
	assert_false(store.list_status()[6].exists, "只剩孤立备份时槽视为空")
