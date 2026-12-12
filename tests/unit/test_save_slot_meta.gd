# 验收：无（A2 城市帧 16：存档列表每行显示金币与缩略图，线 4 界面、线 2 接口，主导 11-12 同意）
# SaveSlotInfo 带持有金钱与缩略图；缩略图由表现层经 GameSession.thumbnail_provider 注入，
# 以 base64 写在存档的可选键 thumbnail 里，不升 SAVE_VERSION；旧档没有此键照常读，坏图不拒读整份存档。
extends GutTest


func _png(width: int = 32, height: int = 18) -> PackedByteArray:
	var image: Image = Image.create(width, height, false, Image.FORMAT_RGB8)
	image.fill(Color(0.2, 0.4, 0.6))
	return image.save_png_to_buffer()


func _session(store: SaveStore) -> GameSession:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	assert_true(session.reset_title())
	session.save_store = store
	session.timestamp_clock = func() -> int: return 1000
	return session


func test_slot_info_carries_gold_and_thumbnail_from_provider() -> void:
	var store: SaveStore = SaveStore.new(MemorySaveBackend.new())
	var session: GameSession = _session(store)
	session.ctx.state.player.money = 49986
	var picture: PackedByteArray = _png()
	session.thumbnail_provider = func() -> PackedByteArray: return picture
	assert_eq(SaveEntryFlow.write(session, "slot_01", &"manual", &"port"), OK)
	var info: SaveSlotInfo = store.list()[0]
	assert_eq(info.gold, 49986, "持有金钱原值，界面再拆金块与金币")
	assert_eq(info.thumbnail, picture, "缩略图 PNG 字节原样读回")
	assert_eq(store.list_status()[0].info.thumbnail, picture, "槽状态里也有")


func test_no_provider_or_empty_writes_no_thumbnail() -> void:
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	var store: SaveStore = SaveStore.new(backend)
	var session: GameSession = _session(store)
	assert_eq(SaveEntryFlow.write(session, "slot_01", &"manual", &"port"), OK)
	session.thumbnail_provider = func() -> PackedByteArray: return PackedByteArray()
	assert_eq(SaveEntryFlow.write(session, "slot_02", &"manual", &"port"), OK)
	for info: SaveSlotInfo in store.list():
		assert_true(info.thumbnail.is_empty(), "没注入或返回空：没有缩略图")
	var raw: Dictionary = JSON.parse_string(backend.files["slot_01"].get_string_from_utf8())
	assert_false(raw.has("thumbnail"), "不写空键")


func test_oversized_or_non_png_is_dropped_but_save_succeeds() -> void:
	var store: SaveStore = SaveStore.new(MemorySaveBackend.new())
	var session: GameSession = _session(store)
	var junk: PackedByteArray = PackedByteArray([1, 2, 3, 4, 5, 6, 7, 8, 9])
	session.thumbnail_provider = func() -> PackedByteArray: return junk
	assert_eq(SaveEntryFlow.write(session, "slot_01", &"manual", &"port"), OK, "坏图不影响存档")
	var huge: PackedByteArray = _png()
	huge.resize(SaveData.THUMBNAIL_MAX_BYTES + 1)
	session.thumbnail_provider = func() -> PackedByteArray: return huge
	assert_eq(SaveEntryFlow.write(session, "slot_02", &"manual", &"port"), OK)
	for info: SaveSlotInfo in store.list():
		assert_true(info.thumbnail.is_empty())


func test_old_save_without_key_and_corrupt_key_still_load() -> void:
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	var saved: SaveData = SaveData.capture(state, 100)
	var document: Dictionary = saved.to_dict()
	assert_false(document.has("thumbnail"))
	assert_not_null(SaveData.from_dict(document), "旧档没有 thumbnail 键照常读")
	document["thumbnail"] = "不是base64"
	var loaded: SaveData = SaveData.from_dict(document)
	assert_not_null(loaded, "缩略图坏了不拒读整份存档")
	assert_true(loaded.thumbnail.is_empty())
	document["thumbnail"] = Marshalls.raw_to_base64(_png())
	assert_eq(SaveData.from_dict(document).thumbnail, _png())
	assert_eq(SaveData.SAVE_VERSION, 6, "可选键，不升存档版本")
