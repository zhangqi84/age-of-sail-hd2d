# 需求：REQ-M09-BINDING   验收：ACC-M09-BINDING
extends GutTest


## ACC-M09-BINDING-C21
func test_built_catalog_loads_routes_and_colony_names() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		pending("本机原版数据未配置")
		return
	var data: GameData = GameData.load_from(directory)
	assert_not_null(data)
	var service: StoryService = StoryCatalog.load_from(directory, data)
	assert_not_null(service)
	if service == null:
		return
	assert_eq(service.scripts.size(), 7)
	assert_gt(service.runner.text_context.colony_names.size(), 0)
	for identifier: int in service.runner.text_context.colony_names:
		var text_id: String = service.runner.text_context.colony_names[identifier]
		assert_true(service.runner.text_entries.has(text_id), text_id)
	assert_not_null(service.runner.text_service)


## ACC-M09-BINDING-C21
func test_original_catalog_is_explicit_and_integrity_checked() -> void:
	var directory: String = SyntheticData.write_package()
	var data: GameData = GameData.load_from(directory)
	var script: Dictionary = {
		"format_version": 1,
		"script": "snr0",
		"entries":
		[
			{
				"id": "test",
				"scope": "public",
				"chapter": 0,
				"section": 0,
				"trigger": {"kind": "port_entry", "params": {}},
				"start": "done"
			}
		],
		"nodes": {"done": {"op": "end", "successors": []}}
	}
	_add_file(directory, "events/snr0.json", script)
	_add_file(
		directory, "events/index.json", {"scripts": [{"id": "snr0", "path": "events/snr0.json"}]}
	)
	var service: StoryService = StoryCatalog.load_from(directory, data)
	assert_not_null(service)
	if service == null:
		return
	assert_eq(service.scripts.size(), 1)
	var hero: int = service.scripts[0]["hero_id"]
	assert_eq(hero, -1)
	var file: FileAccess = FileAccess.open(
		directory.path_join("events/snr0.json"), FileAccess.WRITE
	)
	file.store_string("{}")
	file.close()
	assert_null(StoryCatalog.load_from(directory, data))


func _add_file(directory: String, relative: String, document: Dictionary) -> void:
	var path: String = directory.path_join(relative)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(document))
	file.close()
	var manifest: Dictionary = JSON.parse_string(
		PackFiles.read_text(directory.path_join("manifest.json"))
	)
	var files: Array = manifest["files"]
	files.append({"path": relative, "sha256": PackFiles.sha256(path)})
	file = FileAccess.open(directory.path_join("manifest.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(manifest))
	file.close()
