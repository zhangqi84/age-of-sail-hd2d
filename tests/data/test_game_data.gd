# 需求：REQ-M01-IDENTITY   验收：ACC-M01-IDENTITY、ACC-X-CONTENT
# C-8：仅使用合成数据测试加载、指纹与只读边界。
extends GutTest


func before_each() -> void:
	Diagnostics.clear()


## DEC-SFX：效果音按清单校验，拒绝目录穿越和原版程序。
func test_sfx_payload_paths() -> void:
	assert_true(GameData.is_content_payload("sfx/index.json"))
	assert_true(GameData.is_content_payload("sfx/sfx_4.ogg"))
	assert_false(GameData.is_content_payload("sfx/../secret.json"))
	assert_false(GameData.is_content_payload("sfx/main.exe"))


func test_content_assets_check_hash_without_parsing_as_tables() -> void:
	_check_asset_package("music")
	_check_asset_package("sfx")
	assert_false(GameData.is_content_payload("music/../secret.json"))
	assert_false(GameData.is_content_payload("/text/x.json"))


func _check_asset_package(family: String) -> void:
	var directory: String = SyntheticData.write_package()
	DirAccess.make_dir_recursive_absolute(directory.path_join(family))
	var relative: String = family + "/synthetic.ogg"
	var path: String = directory.path_join(relative)
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(PackedByteArray([1, 2, 3]))
	file.close()
	var parsed: JSON = JSON.new()
	parsed.parse(PackFiles.read_text(directory.path_join("manifest.json")))
	var manifest: Dictionary = parsed.data
	var files: Array = manifest["files"]
	files.append({"path": relative, "sha256": PackFiles.sha256(path)})
	file = FileAccess.open(directory.path_join("manifest.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(manifest))
	file.close()
	assert_not_null(GameData.load_from(directory))
	file = FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(PackedByteArray([4]))
	file.close()
	assert_null(GameData.load_from(directory))


func test_load_and_readonly_copies() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	assert_not_null(data)
	if data == null:
		return
	assert_eq(data.data_version(), "synthetic")
	assert_eq(data.goods(0).category, 0)
	var initial: Dictionary = data.initial_state()
	initial.clear()
	assert_false(data.initial_state().is_empty())
	var rows: Array[Dictionary] = data.table(&"goods")
	rows[0]["category"] = 9
	assert_eq(data.goods(0).category, 0)
	var port: PortDef = data.port(0)
	port.id = 999
	assert_eq(data.port(0).id, 0)
	assert_eq(Diagnostics.history().size(), 0)


func test_hash_mismatch_and_missing_package_fail() -> void:
	var directory: String = SyntheticData.write_package()
	var file: FileAccess = FileAccess.open(
		directory.path_join("tables/goods.json"), FileAccess.WRITE
	)
	file.store_string("{}")
	file.close()
	assert_null(GameData.load_from(directory))
	assert_null(GameData.load_from("user://missing_m1_package"))
	assert_gt(Diagnostics.history().size(), 0)


func test_rejects_incomplete_static_table_with_matching_hash() -> void:
	var directory: String = SyntheticData.write_package()
	var path: String = directory.path_join("tables/ship_types.json")
	var parsed: JSON = JSON.new()
	parsed.parse(PackFiles.read_text(path))
	var table_data: Dictionary = parsed.data
	var rows: Array = table_data["entries"]
	rows.pop_back()  # 初态只引用0；删除未引用的24也必须拒绝。
	var output: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	output.store_string(JSON.stringify(table_data))
	output.close()
	var manifest_path: String = directory.path_join("manifest.json")
	parsed.parse(PackFiles.read_text(manifest_path))
	var manifest: Dictionary = parsed.data
	var files: Array = manifest["files"]
	for entry: Dictionary in files:
		if entry["path"] == "tables/ship_types.json":
			entry["sha256"] = PackFiles.sha256(path)
	output = FileAccess.open(manifest_path, FileAccess.WRITE)
	output.store_string(JSON.stringify(manifest))
	output.close()
	assert_null(GameData.load_from(directory))


func test_fleet_link_conditional_applies_at_record_boundary() -> void:
	var person: Dictionary = SyntheticData.record("Person")
	person["fleet_link"] = "reserved_fe"
	person["fleet_uid"] = 1000
	var spec: Dictionary = ContentSpecs.DEFINITIONS["Person"]
	assert_false(RecordValidation.check(person, spec, ContentSpecs.DEFINITIONS))
	person["fleet_uid"] = -1
	assert_true(RecordValidation.check(person, spec, ContentSpecs.DEFINITIONS))


func test_manifest_sources_schema_rejects_non_string_values() -> void:
	var spec: Dictionary = {"type": "object", "additionalProperties": {"type": "string"}}
	assert_true(RecordValidation.check({"source": "hash"}, spec, {}))
	assert_false(RecordValidation.check({"source": 123}, spec, {}))


## 交响音乐许可：同一合成包走实际GameData加载与SHA校验，不只比较生成正则。
func test_remaster_license_is_exact_hashed_payload() -> void:
	var directory: String = SyntheticData.write_package()
	var relative: String = "music/remaster/licenses/musescore_general_license.md"
	DirAccess.make_dir_recursive_absolute(directory.path_join("music/remaster/licenses"))
	var path: String = directory.path_join(relative)
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string("# MuseScore General\nMIT license test fixture\n")
	file.close()
	var parsed: JSON = JSON.new()
	parsed.parse(PackFiles.read_text(directory.path_join("manifest.json")))
	var manifest: Dictionary = parsed.data
	var files: Array = manifest["files"]
	files.append({"path": relative, "sha256": PackFiles.sha256(path)})
	file = FileAccess.open(directory.path_join("manifest.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(manifest))
	file.close()
	assert_true(GameData.is_content_payload(relative))
	assert_false(GameData.is_content_payload("music/remaster/licenses/other.md"))
	assert_false(GameData.is_content_payload("music/remaster/licenses/../secret.md"))
	assert_not_null(GameData.load_from(directory))
	file = FileAccess.open(path, FileAccess.WRITE)
	file.store_string("tampered license")
	file.close()
	assert_null(GameData.load_from(directory))
