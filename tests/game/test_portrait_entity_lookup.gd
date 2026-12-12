# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT、ACC-X-DEVICE
# #163第12项：合成索引验证实体→头像记录→原版KAO；不接入对话。
extends GutTest


func test_four_lookup_levels_use_synthetic_indexes() -> void:
	for available: String in ["entity", "record", "kao", "missing"]:
		var root: String = "user://portrait_entity_" + available
		DirAccess.make_dir_recursive_absolute(root.path_join("art/shared"))
		DirAccess.make_dir_recursive_absolute(root.path_join("images"))
		var image: Image = Image.create(2, 2, false, Image.FORMAT_RGBA8)
		image.fill(Color.GREEN)
		image.save_png(root.path_join("art/shared/entity.png"))
		image.fill(Color.BLUE)
		image.save_png(root.path_join("art/shared/record.png"))
		image.fill(Color.RED)
		image.save_png(root.path_join("images/kao.png"))
		var shared: Dictionary = {}
		if available == "entity":
			shared["original:person:1"] = "entity.png"
		if available in ["entity", "record"]:
			shared["original:portrait:7"] = "record.png"
		_write(root.path_join("art/shared/index.json"), {"assets": shared})
		var classic: Array = []
		if available != "missing":
			classic.append({"id": "test:kao", "file": "images/kao.png"})
		_write(root.path_join("images/index.json"), {"assets": classic})
		var files: Array = []
		for relative: String in ["images/index.json", "images/kao.png"]:
			files.append({"path": relative, "sha256": PackFiles.sha256(root.path_join(relative))})
		_write(root.path_join("manifest.json"), {"files": files})
		var slot: PortraitSlot = PortraitSlot.new()
		slot.resolver = ArtResolver.new(root, root.path_join("art"))
		add_child_autofree(slot)
		slot.show_entity(&"original:person:1", 7, &"test:kao")
		if available == "missing":
			assert_null(slot.texture)
			assert_false(slot.visible)
		else:
			assert_not_null(slot.texture)
			var expected: Color = (
				Color.GREEN
				if available == "entity"
				else Color.BLUE if available == "record" else Color.RED
			)
			assert_eq(slot.texture.get_image().get_pixel(0, 0), expected)
		# 负记录号跳过记录级，空实体仍可使用KAO。
		slot.show_entity(&"", -1, &"test:kao")
		assert_eq(slot.visible, available != "missing")


func _write(path: String, object: Dictionary) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(object))
	file.close()
