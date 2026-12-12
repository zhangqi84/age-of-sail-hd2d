class_name CityFixture
extends RefCounted


static func package() -> String:
	var directory: String = SyntheticData.write_package()
	var tiles: Array[int] = []
	tiles.resize(96 * 96)
	tiles.fill(0)
	var doors: Array[Dictionary] = []
	for building: int in 12:
		doors.append(
			{
				"building_id": building,
				"x": 30 if building == 3 else 255,
				"y": 30 if building == 3 else 255
			}
		)
	var document: Dictionary = {
		"schema": "city_map",
		"schema_version": 1,
		"id": 0,
		"map_id": 0,
		"tileset_id": 0,
		"width": 96,
		"height": 96,
		"tiles": tiles,
		"collision_meta": [0, 10, 20, 30],
		"doors": doors
	}
	DirAccess.make_dir_recursive_absolute(directory.path_join("maps/city"))
	var relative: String = "maps/city/000.json"
	var file: FileAccess = FileAccess.open(directory.path_join(relative), FileAccess.WRITE)
	file.store_string(JSON.stringify(document))
	file.close()
	var manifest: Dictionary = JSON.parse_string(
		PackFiles.read_text(directory.path_join("manifest.json"))
	)
	var files: Array = manifest["files"]
	files.append({"path": relative, "sha256": PackFiles.sha256(directory.path_join(relative))})
	file = FileAccess.open(directory.path_join("manifest.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(manifest))
	file.close()
	return directory
