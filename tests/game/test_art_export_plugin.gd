# 验收：无（#229 导出插件基础设施自检：美术清单逐行校验、路径安全与发布排除规则）
extends GutTest

const ART_EXPORT := preload("res://addons/raw_classic_export/modern_art_export.gd")
const CLASSIC_EXPORT := preload("res://addons/raw_classic_export/raw_export.gd")


func test_manifest_rows_check_path_and_sha() -> void:
	var root: String = "user://test_art_export/"
	DirAccess.make_dir_recursive_absolute(root.path_join("shared"))
	var file: FileAccess = FileAccess.open(root + "shared/a.png", FileAccess.WRITE)
	file.store_string("modern bytes")
	file.close()
	var digest: String = PackFiles.sha256(root + "shared/a.png")
	assert_eq(ART_EXPORT.check_row({"path": "shared/a.png", "sha256": digest}, root), "")
	assert_string_contains(
		ART_EXPORT.check_row({"path": "shared/a.png", "sha256": "0".repeat(64)}, root), "SHA"
	)
	assert_string_contains(
		ART_EXPORT.check_row({"path": "shared/b.png", "sha256": digest}, root), "缺失"
	)
	assert_string_contains(ART_EXPORT.check_row({"path": "shared/a.png"}, root), "缺少")
	assert_string_contains(ART_EXPORT.check_row("shared/a.png", root), "格式无效")
	for unsafe: String in [
		"../a.png",
		"/abs/a.png",
		"shared//a.png",
		"shared/A.png",
		"shared\\a.png",
		"./a.png",
		"shared/é.png",
		""
	]:
		assert_false(ART_EXPORT.safe_path(unsafe), unsafe)
		assert_string_contains(
			ART_EXPORT.check_row({"path": unsafe, "sha256": digest}, root), "不安全"
		)
	assert_true(ART_EXPORT.safe_path("hd2d/characters/joao/idle/down/frame_000.png"))


func test_load_rows_rejects_missing_or_invalid_manifest() -> void:
	var root: String = "user://test_art_export/"
	DirAccess.make_dir_recursive_absolute(root)
	assert_eq(ART_EXPORT.load_rows(root + "absent.json"), [])
	var file: FileAccess = FileAccess.open(root + "bad.json", FileAccess.WRITE)
	file.store_string("[1, 2]")
	file.close()
	assert_eq(ART_EXPORT.load_rows(root + "bad.json"), [])
	file = FileAccess.open(root + "good.json", FileAccess.WRITE)
	file.store_string(JSON.stringify({"files": [{"path": "x.png", "sha256": "0"}]}))
	file.close()
	assert_eq(ART_EXPORT.load_rows(root + "good.json").size(), 1)


func test_repository_art_manifest_rows_all_verify() -> void:
	var rows: Array = ART_EXPORT.load_rows(ART_EXPORT.MANIFEST_PATH)
	assert_gt(rows.size(), 0, "content/art/export_manifest.json 必须存在")
	var failures: Array[String] = []
	for row: Variant in rows:
		var error: String = ART_EXPORT.check_row(row)
		if not error.is_empty():
			failures.append(error)
	assert_eq(failures, [] as Array[String], "清单过期时运行 tools/art/art_manifest.py")


func test_release_excludes_only_classic_images() -> void:
	for relative: String in [
		"images/index.json", "images/kao/000.png", "maps/tilesets/a.png", "font/original/1.png"
	]:
		assert_true(CLASSIC_EXPORT.is_classic_image(relative), relative)
	for relative: String in [
		"maps/city/000.json", "music/index.json", "font/original/index.json", "tables/goods.json"
	]:
		assert_false(CLASSIC_EXPORT.is_classic_image(relative), relative)


func test_release_manifest_drops_images_and_reads_back_identically() -> void:
	var text: String = JSON.stringify(
		{
			"data_version": "m2-测试",
			"schema_version": 1,
			"verified": true,
			"limitations": [{"count": 12345678901, "ratio": 0.1}],
			"files":
			[
				{"path": "images/index.json", "sha256": "a"},
				{"path": "maps/tilesets/t.png", "sha256": "b"},
				{"path": "maps/city/000.json", "sha256": "c"},
				{"path": "font/original/1.png", "sha256": "d"}
			]
		}
	)
	var original: Dictionary = JSON.parse_string(text)
	var bytes: PackedByteArray = CLASSIC_EXPORT.release_manifest(original)
	var packed: Dictionary = JSON.parse_string(bytes.get_string_from_utf8())
	var files: Array = original["files"]
	var expected: Dictionary = original.duplicate(true)
	expected["files"] = [files[2]]
	assert_eq_deep(packed, expected)
	assert_eq(files.size(), 4, "不改动传入的清单")


func test_raw_payload_selection_includes_sfx_index_and_ogg() -> void:
	var plugin: GDScript = CLASSIC_EXPORT
	assert_true(plugin.has_method("is_raw_payload"))
	if not plugin.has_method("is_raw_payload"):
		return
	for relative: String in [
		"sfx/index.json",
		"sfx/sfx_4.ogg",
		"music/index.json",
		"images/index.json",
		"maps/city/000.json",
		"font/original/1.png"
	]:
		var selected: bool = plugin.call("is_raw_payload", relative)
		assert_true(selected, relative)
	assert_false(CLASSIC_EXPORT.is_classic_image("sfx/sfx_4.ogg"))
	var packed: Dictionary = JSON.parse_string(
		(
			CLASSIC_EXPORT
			. release_manifest({"files": [{"path": "sfx/index.json"}, {"path": "sfx/sfx_4.ogg"}]})
			. get_string_from_utf8()
		)
	)
	var rows: Array = packed["files"]
	assert_eq(rows.size(), 2)


## 数据打成 .nkp 导出（docs/architecture/nkp-format.md）：四个打包类别的散放文件与工程里自带的包、清单
## 都不进包，由 tools/export_game.py 暂存的包代替；音乐、音效、字库、文本仍按原样。
func test_packed_categories_and_data_pack_files() -> void:
	for relative: String in [
		"tables/goods.json", "events/snr1.json", "maps/city/0.json", "images/a"
	]:
		assert_true(CLASSIC_EXPORT.is_packed_category(relative), relative)
	for relative: String in ["sfx/index.json", "music/a.ogg", "font/original/1.png", "text/a.json"]:
		assert_false(CLASSIC_EXPORT.is_packed_category(relative), relative)
	assert_true(CLASSIC_EXPORT.is_data_pack_file("packs.json"))
	assert_true(CLASSIC_EXPORT.is_data_pack_file("maps.nkp"))
	assert_false(CLASSIC_EXPORT.is_data_pack_file("text/packs.json"))
	assert_false(CLASSIC_EXPORT.is_data_pack_file("hd2d/duel/joao/idle.nkp"))
	assert_eq(CLASSIC_EXPORT.PACKS_ENV, "NK2_EXPORT_DATA_PACKS", "与 tools/export_game.py 同名")
