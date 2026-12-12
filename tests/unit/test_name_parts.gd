# 需求：REQ-M13-NAME   验收：ACC-M13-NAME、ACC-X-NAME-ZH
extends GutTest


func document() -> Dictionary:
	var rows: Array[Dictionary] = []
	var entries: Dictionary = {}
	for pair: int in 96:
		var first: String = "dos-zh:NAME.TBL:byte:%08X" % (pair * 26)
		var last: String = "dos-zh:NAME.TBL:byte:%08X" % (pair * 26 + 13)
		rows.append({"nation": pair / 16, "candidate": pair % 16, "first": first, "last": last})
		entries[first] = {"text": "甲"}
		entries[last] = {"text": "乙"}
	return {"entries": entries, "name_parts": rows}


func test_name_index_complete_validation_and_stable_queries() -> void:
	var data: GameData = GameData.new()
	assert_true(data.has_method("_load_name_parts"), "姓名索引尚未接入")
	if not data.has_method("_load_name_parts"):
		return
	var valid: bool = data.call("_load_name_parts", document())
	assert_true(valid)
	assert_eq(query(data, 0, 0, false), &"dos-zh:NAME.TBL:byte:00000000")
	assert_eq(query(data, 5, 15, true), &"dos-zh:NAME.TBL:byte:000009B3")
	assert_eq(query(data, 6, 0, false), &"")
	assert_eq(query(data, 0, 16, false), &"")
	for kind: String in ["missing", "duplicate", "fraction", "bool", "wrong_id", "no_text"]:
		var value: Dictionary = document()
		match kind:
			"missing":
				var rows: Array = value.name_parts
				rows.pop_back()
			"duplicate":
				value.name_parts[1] = value.name_parts[0]
			"fraction":
				value.name_parts[0].nation = 0.5
			"bool":
				value.name_parts[0].candidate = false
			"wrong_id":
				value.name_parts[0].first = value.name_parts[0].last
			"no_text":
				var entries: Dictionary = value.entries
				entries.erase("dos-zh:NAME.TBL:byte:00000000")
		valid = data.call("_load_name_parts", value)
		assert_false(valid, kind)
		assert_eq(query(data, 0, 0, false), &"dos-zh:NAME.TBL:byte:00000000")


func test_legacy_content_has_no_invented_name() -> void:
	var data: GameData = GameData.new()
	assert_true(data.has_method("name_part"))
	if data.has_method("name_part"):
		assert_eq(query(data, 0, 0, false), &"")


func query(data: GameData, nation: int, candidate: int, last: bool) -> StringName:
	return data.call("name_part", nation, candidate, last)


func test_package_load_uses_raw_name_for_duplicates_and_rejects_broken_index() -> void:
	var directory: String = SyntheticData.write_package()
	var value: Dictionary = document()
	add_payload(directory, "text/zh_hant_original.json", value)
	add_payload(
		directory,
		"text/zh_hant.json",
		{"entries": {"dos-zh:NAME.TBL:byte:00000000": {"text": "校勘名"}}}
	)
	var data: GameData = GameData.load_from(directory)
	assert_not_null(data)
	if data == null:
		return
	assert_eq(data.original_name("dos-zh:NAME.TBL:byte:00000000"), "甲")
	assert_eq(data.name_part(0, 0, false), &"dos-zh:NAME.TBL:byte:00000000")
	value.name_parts[0].nation = 6
	add_payload(directory, "text/zh_hant_original.json", value)
	assert_null(GameData.load_from(directory))


func add_payload(directory: String, relative: String, value: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(directory.path_join(relative.get_base_dir()))
	var path: String = directory.path_join(relative)
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(value))
	file.close()
	var manifest_path: String = directory.path_join("manifest.json")
	var manifest: Dictionary = JSON.parse_string(PackFiles.read_text(manifest_path))
	var files: Array = manifest.files
	var found: bool = false
	for entry: Dictionary in files:
		if entry.path == relative:
			entry.sha256 = PackFiles.sha256(path)
			found = true
	if not found:
		files.append({"path": relative, "sha256": PackFiles.sha256(path)})
	file = FileAccess.open(manifest_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(manifest))
	file.close()
