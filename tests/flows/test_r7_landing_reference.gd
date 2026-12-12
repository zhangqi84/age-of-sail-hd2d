# 需求：REQ-M05-NAV、REQ-M08-EXPLORE   验收：ACC-M11-PERSIST、ACC-X-SAVE-RECOVER
extends GutTest

const EXT_SITE: int = 1000000


func before_each() -> void:
	Diagnostics.clear()


func data() -> GameData:
	return GameData.load_from(SyntheticData.write_package())


func diagnosed_reference() -> bool:
	for row: Dictionary in Diagnostics.history():
		var details: Dictionary = row["data"]
		if (
			row["code"] == &"model.invalid_reference"
			and details.get("location", "") == "VoyageControl.current_landing_site_id"
		):
			return true
	return false


## R7:REF01：合法整数不是存在地点；真实模型须拒绝悬空ID并说明引用字段。
func test_model_rejects_nonexistent_landing_site() -> void:
	var document: Dictionary = SyntheticData.state_dict()
	var voyage: Dictionary = document["voyage"]
	voyage["current_landing_site_id"] = EXT_SITE
	assert_null(GameState.from_dict(document))
	assert_true(diagnosed_reference())


## R7:REF02：保存活动模型前同样校验悬空地点，不能写出一个成功槽位。
func test_save_rejects_nonexistent_landing_site() -> void:
	var game_data: GameData = data()
	var state: GameState = GameState.from_dict(game_data.initial_state())
	state.voyage.current_landing_site_id = EXT_SITE
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	var store: SaveStore = SaveStore.new(backend, game_data)
	assert_eq(store.save("slot_01", SaveData.capture(state, 1)), ERR_INVALID_DATA)
	assert_false(backend.files.has("slot_01"))
	assert_true(diagnosed_reference())


## R7:REF03：从外部读入的悬空ID也拒绝，不能只在保存入口校验。
func test_load_rejects_nonexistent_landing_site() -> void:
	var game_data: GameData = data()
	var state: GameState = GameState.from_dict(game_data.initial_state())
	state.voyage.current_landing_site_id = EXT_SITE
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	backend.files["slot_01"] = JSON.stringify(SaveData.capture(state, 1).to_dict()).to_utf8_buffer()
	var loaded: SaveLoadResult = SaveStore.new(backend, game_data).load("slot_01")
	assert_eq(loaded.error, ERR_INVALID_DATA)
	assert_null(loaded.state)
	assert_true(diagnosed_reference())


## R7:REF04：真实原版集合中的地点可正常保存和读取。
func test_original_landing_site_round_trip() -> void:
	var game_data: GameData = data()
	var state: GameState = GameState.from_dict(game_data.initial_state())
	state.voyage.current_landing_site_id = 42
	var store: SaveStore = SaveStore.new(MemorySaveBackend.new(), game_data)
	assert_eq(store.save("slot_01", SaveData.capture(state, 1)), OK)
	var loaded: SaveLoadResult = store.load("slot_01")
	assert_eq(loaded.error, OK)
	if loaded.error == OK:
		assert_eq(loaded.state.voyage.current_landing_site_id, 42)


## R7:REF05：不能以原100项上限修补；已安装定义且有状态的大扩展ID合法。
func test_installed_extension_landing_site_round_trip() -> void:
	var game_data: GameData = extended_data()
	assert_not_null(game_data)
	if game_data == null:
		return
	assert_not_null(game_data.discovery(EXT_SITE))
	# 正式新会话经template_state登记已安装包元数据；裸initial_state仅含合并实体。
	var state: GameState = GameState.template_state(game_data)
	assert_not_null(state)
	if state == null:
		return
	assert_eq(state.meta.content_packs.size(), 1)
	state.voyage.current_landing_site_id = EXT_SITE
	assert_not_null(GameState.from_dict(state.to_dict()))
	var store: SaveStore = SaveStore.new(MemorySaveBackend.new(), game_data)
	assert_eq(store.save("slot_01", SaveData.capture(state, 1)), OK)
	var loaded: SaveLoadResult = store.load("slot_01")
	assert_eq(
		loaded.error,
		OK,
		(
			"reason=%s details=%s diagnostics=%s"
			% [loaded.reason, loaded.details, Diagnostics.history()]
		)
	)
	if loaded.error == OK:
		assert_eq(loaded.state.voyage.current_landing_site_id, EXT_SITE)


## R7:REF06：省略optional字段和显式-1均表示无地点，仍保留旧kind。
func test_missing_optional_site_and_minus_one_remain_compatible() -> void:
	var game_data: GameData = data()
	for omitted: bool in [true, false]:
		var document: Dictionary = game_data.initial_state()
		var voyage: Dictionary = document["voyage"]
		voyage["landing_kind"] = 3
		if omitted:
			voyage.erase("current_landing_site_id")
		else:
			voyage["current_landing_site_id"] = -1
		var state: GameState = GameState.from_dict(document)
		assert_not_null(state)
		if state == null:
			continue
		assert_eq(state.voyage.current_landing_site_id, -1)
		assert_eq(state.voyage.landing_kind, 3)
		var store: SaveStore = SaveStore.new(MemorySaveBackend.new(), game_data)
		assert_eq(store.save("slot_01", SaveData.capture(state, 1)), OK)
		var loaded: SaveLoadResult = store.load("slot_01")
		assert_eq(loaded.error, OK)
		if loaded.error == OK:
			assert_eq(loaded.state.voyage.current_landing_site_id, -1)
			assert_eq(loaded.state.voyage.landing_kind, 3)


## 仅写user://合成包；复用已核PackFixture的完整扩展加载与SHA校验路径。
func extended_data() -> GameData:
	var directory: String = PackFixture.write_package()
	var pack_path: String = directory.path_join("packs/ext_demo")
	var header: Dictionary = GameData._read_object(pack_path.path_join("pack.json"))
	var registry: Dictionary = GameData._read_object(directory.path_join("packs/registry.json"))
	var initial: Dictionary = GameData._read_object(pack_path.path_join("initial_state.json"))
	var definition: Dictionary = SyntheticData.record("DiscoveryDef")
	definition["id"] = EXT_SITE
	definition["key"] = "ext_demo:discovery:landing"
	var site: Dictionary = SyntheticData.record("DiscoveryState")
	site["id"] = EXT_SITE
	initial["discoveries"] = [site]
	header["id_ranges"]["discoveries"] = [EXT_SITE, EXT_SITE + 99]
	registry["ext_demo"]["discoveries"] = [EXT_SITE, EXT_SITE + 99]
	var table_path: String = pack_path.path_join("tables/discoveries.json")
	PackFixture._write(
		table_path, {"schema": "discoveries", "schema_version": 1, "entries": [definition]}
	)
	PackFixture._write(pack_path.path_join("initial_state.json"), initial)
	PackFixture._write(directory.path_join("packs/registry.json"), registry)
	var pack_files: Array = header["files"]
	pack_files.append({"path": "tables/discoveries.json", "sha256": ""})
	for row: Dictionary in pack_files:
		var relative: String = row["path"]
		row["sha256"] = PackFiles.sha256(pack_path.path_join(relative))
	PackFixture._write(pack_path.path_join("pack.json"), header)
	var manifest_path: String = directory.path_join("manifest.json")
	var manifest: Dictionary = GameData._read_object(manifest_path)
	var files: Array = manifest["files"]
	files.append({"path": "packs/ext_demo/tables/discoveries.json", "sha256": ""})
	for row: Dictionary in files:
		var relative: String = row["path"]
		row["sha256"] = PackFiles.sha256(directory.path_join(relative))
	PackFixture._write(manifest_path, manifest)
	return GameData.load_from(directory, ["ext_demo"])
