# 验收：无（RC-442：RC20 两小时项里打开存读档列表顿 0.7～1.0 秒；主导 12-01 定方案 A）
# 槽状态只做轻量解析：JSON、存档头、版本、内容包同完整读档，不过照旧标损坏；摘要只建几项，不反序列化整个
# GameState。核对：摘要各字段与完整读档一致（真实数据满 13 槽）；只是状态层坏的档菜单里按有效档显示，
# 点读档报存档损坏、不进游戏；JSON 坏、存档头坏仍标损坏；轻量列表比逐槽完整读档快得多。
# 线 2 补充：只有菜单走轻量解析；list_status 与自动槽轮换（next_auto_slot，先空、再坏、后最旧）仍完整校验。
extends GutTest

const SLOTS: PackedStringArray = [
	"slot_01",
	"slot_02",
	"slot_03",
	"slot_04",
	"slot_05",
	"slot_06",
	"slot_07",
	"slot_08",
	"slot_09",
	"slot_10",
	"auto_1",
	"auto_2",
	"auto_3",
]


func _png() -> PackedByteArray:
	var image: Image = Image.create(64, 36, false, Image.FORMAT_RGB8)
	image.fill(Color(0.3, 0.5, 0.2))
	return image.save_png_to_buffer()


func _session(data: GameData, input: ScriptedInteraction, store: SaveStore) -> GameSession:
	var session: GameSession = GameSession.new(data, input, EventBus.new())
	assert_true(session.reset_title())
	session.save_store = store
	session.timestamp_clock = func() -> int: return 1000
	var picture: PackedByteArray = _png()
	session.thumbnail_provider = func() -> PackedByteArray: return picture
	return session


## 各槽写成不同的样子（金钱、日期、港口、改名、海上），摘要逐项都有东西可比。
func _fill(session: GameSession) -> void:
	var state: GameState = session.ctx.state
	for index: int in SLOTS.size():
		var slot: String = SLOTS[index]
		state.player.money = 1000 + index * 12345
		state.player.custom_name = "" if index % 3 else "测试名%d" % index
		state.calendar.day = 1 + index
		if index < state.port_locations.size():
			state.world.current_port_id = state.port_locations[index].id
		var kind: StringName = &"auto" if slot.begins_with("auto") else &"manual"
		var resume: StringName = &"sea" if index == 4 else &"port"
		assert_eq(SaveEntryFlow.write(session, slot, kind, resume), OK, slot)


func _text(value: Variant) -> String:
	if value is TextRef:
		var ref: TextRef = value
		var args: Array[String] = []
		for arg: Variant in ref.args:
			args.append(_text(arg))
		return "%s(%s)" % [ref.id, ", ".join(args)]
	if value is GameDate:
		var date: GameDate = value
		return "%d-%d-%d %d:%d" % [date.year, date.month, date.day, date.hour, date.minute]
	return str(value)


func _check_summary(store: SaveStore, data: GameData) -> void:
	var statuses: Array[SaveSlotStatus] = store.list_menu_status()
	var written: int = 0
	for status: SaveSlotStatus in statuses:
		if not SLOTS.has(status.slot):
			assert_false(status.exists, "%s 没写" % status.slot)
			continue
		written += 1
		assert_true(status.valid, "%s 有效" % status.slot)
		if not status.valid:
			continue
		var full: SaveSlotInfo = SaveSlotInfo.from_loaded(
			status.slot, store.load(status.slot), data
		)
		var light: SaveSlotInfo = status.info
		for field: String in [
			"slot",
			"hero_id",
			"hero_name",
			"rank_label",
			"date",
			"port_id",
			"port_name",
			"game_time_seconds",
			"saved_at_unix",
			"kind",
			"ending",
			"gold",
			"thumbnail",
			"hero_full",
		]:
			assert_eq(
				_text(light.get(field)),
				_text(full.get(field)),
				"%s 的 %s 与完整读档一致" % [status.slot, field]
			)
	assert_eq(written, SLOTS.size(), "13 槽都写了")


func test_summary_matches_full_load_synthetic() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var store: SaveStore = SaveStore.new(MemorySaveBackend.new(), data)
	_fill(_session(data, ScriptedInteraction.new([], fail_test), store))
	_check_summary(store, data)


## 真实数据满 13 槽：摘要一致，且轻量列表比逐槽完整读档快得多（不再反序列化整个 GameState）。
func test_summary_matches_full_load_real_data_and_is_fast() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		pending("需要 NEWKOUKAI2_DATA")
		return
	var data: GameData = GameData.load_from(directory)
	var store: SaveStore = SaveStore.new(MemorySaveBackend.new(), data)
	_fill(_session(data, ScriptedInteraction.new([], fail_test), store))
	_check_summary(store, data)
	var light: int = Time.get_ticks_usec()
	store.list_menu_status()
	light = Time.get_ticks_usec() - light
	var full: int = Time.get_ticks_usec()
	for slot: String in SLOTS:
		store.load(slot)
	full = Time.get_ticks_usec() - full
	print("NK2_RC442 list_status=%.1fms full_loads=%.1fms" % [light / 1000.0, full / 1000.0])
	assert_lt(light * 3, full, "轻量列表至少比逐槽完整读档快 3 倍")


## 状态层坏（船只记录坏）：列表里按有效档显示摘要；点读档报存档损坏，不进游戏。
func test_state_layer_corrupt_slot_fails_at_load_not_in_list() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	var store: SaveStore = SaveStore.new(backend, data)
	var input: ScriptedInteraction = (
		ScriptedInteraction
		. new(
			[
				{"expect": "app.load", "choose": 0},
				{"expect": "show_text:ui:save.load_corrupt"},
				{"expect": "app.load", "cancelled": true},
			],
			fail_test
		)
	)
	var session: GameSession = _session(data, input, store)
	session.ctx.state.player.money = 777
	assert_eq(SaveEntryFlow.write(session, "slot_01", &"manual", &"port"), OK)
	var document: Dictionary = JSON.parse_string(backend.files["slot_01"].get_string_from_utf8())
	document["state"]["ships"] = [{"bogus": true}]
	backend.files["slot_01"] = JSON.stringify(document).to_utf8_buffer()
	var status: SaveSlotStatus = store.list_menu_status()[0]
	assert_true(status.valid, "状态层坏的档菜单里按有效档显示")
	assert_false(store.list_status()[0].valid, "完整校验的 list_status 仍标坏")
	assert_eq(status.info.gold, 777, "摘要照常")
	var loaded: SaveLoadResult = store.load("slot_01")
	assert_ne(loaded.error, OK, "完整读档仍校验出来")
	assert_eq(loaded.reason, &"state")
	session.ctx.state.player.money = 5
	var owner: GameState = session.ctx.state
	var result: FlowResult = await SaveEntryFlow.run(session)
	assert_ne(result.kind, FlowResult.Kind.LOAD_REQUESTED, "没进游戏")
	assert_same(session.ctx.state, owner, "当前局不换")
	assert_eq(session.ctx.state.player.money, 5)
	assert_eq(input.remaining(), 0)


## JSON 坏、存档头坏：列表照旧标损坏。
func test_json_or_header_broken_still_marked_corrupt() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	var store: SaveStore = SaveStore.new(backend, data)
	var session: GameSession = _session(data, ScriptedInteraction.new([], fail_test), store)
	for slot: String in ["slot_01", "slot_02", "slot_03"]:
		assert_eq(SaveEntryFlow.write(session, slot, &"manual", &"port"), OK)
	backend.files["slot_01"] = "{not json".to_utf8_buffer()
	var document: Dictionary = JSON.parse_string(backend.files["slot_02"].get_string_from_utf8())
	document.erase("state")
	backend.files["slot_02"] = JSON.stringify(document).to_utf8_buffer()
	var calendar: Dictionary = JSON.parse_string(backend.files["slot_03"].get_string_from_utf8())
	calendar["state"]["calendar"]["month"] = 99
	backend.files["slot_03"] = JSON.stringify(calendar).to_utf8_buffer()
	var statuses: Array[SaveSlotStatus] = store.list_menu_status()
	assert_false(statuses[0].valid, "JSON 坏标损坏")
	assert_eq(statuses[0].reason, &"json")
	assert_false(statuses[1].valid, "存档头坏标损坏")
	assert_false(statuses[2].valid, "日历坏（摘要要用）标损坏")
	assert_true(statuses[3].exists == false, "空槽照旧")


## 三个自动槽都有档、其中一个只是状态层坏：自动存档仍先覆盖它，不去覆盖最旧的好档（DEC-M5-PRODUCT）。
func test_next_auto_slot_still_picks_state_corrupt_slot() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	var store: SaveStore = SaveStore.new(backend, data)
	var session: GameSession = _session(data, ScriptedInteraction.new([], fail_test), store)
	var stamps: Array[int] = [100, 300, 200]
	for index: int in 3:
		var at: int = stamps[index]
		session.timestamp_clock = func() -> int: return at
		assert_eq(SaveEntryFlow.write(session, SaveStore.AUTO_SLOTS[index], &"auto", &"port"), OK)
	assert_eq(store.next_auto_slot(), "auto_1", "都好时选最旧")
	var document: Dictionary = JSON.parse_string(backend.files["auto_3"].get_string_from_utf8())
	document["state"]["ships"] = [{"bogus": true}]
	backend.files["auto_3"] = JSON.stringify(document).to_utf8_buffer()
	assert_eq(store.next_auto_slot(), "auto_3", "状态层坏的自动槽先覆盖")
