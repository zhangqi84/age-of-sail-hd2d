# #42：把纯合成源包装配到临时原版测试包；不包含原版数据。
class_name PackFixture
extends RefCounted


static func write_package(include_ship: bool = false) -> String:
	var directory: String = SyntheticData.write_package()
	var source: String = "res://tests/fixtures/packs/"
	var manifest: Dictionary = GameData._read_object(directory.path_join("manifest.json"))
	var header: Dictionary = GameData._read_object(source + "ext_demo/pack.json")
	var documents: Dictionary = {"registry.json": GameData._read_object(source + "registry.json")}
	var entries: Array = header["files"]
	for entry: Dictionary in entries:
		var path: String = entry["path"]
		var doc: Dictionary = GameData._read_object(source + "ext_demo/" + path)
		if path == "events/arrival.json":
			# 与 Python compile_human 的独立固定期望；构建测试另核对此输出。
			doc["entries"][0]["trigger"]["params"]["person"] = {"kind": "person", "_id": 1000}
		documents["ext_demo/" + path] = doc
	if include_ship:
		var ship: Dictionary = SyntheticData.record("ShipTypeDef")
		ship.merge(
			{
				"id": 1000,
				"key": "ext_demo:ship_type:test",
				"name_text_id": "ext_demo:greeting",
				"template_name_text_id": "ext_demo:greeting",
				"capacity": 500,
				"template_crew_capacity": 80,
				"template_material": 2,
				"cannon_slots": 40
			},
			true
		)
		documents["ext_demo/tables/ship_types.json"] = {
			"schema": "ship_types", "schema_version": 1, "entries": [ship]
		}
		entries.append({"path": "tables/ship_types.json", "sha256": "0".repeat(64)})
		header["id_ranges"]["ship_types"] = [1000, 1099]
		documents["registry.json"]["ext_demo"]["ship_types"] = [1000, 1099]
	for name: String in documents:
		var doc: Dictionary = documents[name]
		_write(directory.path_join("packs/" + name), doc)
	for entry: Dictionary in entries:
		var name: String = entry["path"]
		entry["sha256"] = PackFiles.sha256(directory.path_join("packs/ext_demo/" + name))
	documents["ext_demo/pack.json"] = header
	_write(directory.path_join("packs/ext_demo/pack.json"), header)
	var files: Array = manifest["files"]
	for name: String in documents:
		files.append(
			{
				"path": "packs/" + name,
				"sha256": PackFiles.sha256(directory.path_join("packs/" + name))
			}
		)
	_write(directory.path_join("manifest.json"), manifest)
	return directory


static func _write(path: String, value: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(value))
	file.close()
