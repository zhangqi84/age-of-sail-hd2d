@tool
extends EditorExportPlugin
# DEC-ART-RELEASE / #229：调试导出保留忠实2D所需的原版图像；发布导出排除全部原版图像，
# 并改写包内 data/manifest.json，去掉被排除的条目，GameData 仍逐项验 SHA。
const MANIFEST_PATH := "res://data/manifest.json"
const SPLIT_FEATURE := "split_packs"
## tools/export_game.py 把数据按类别打成 .nkp 放在这个环境变量给的目录（docs/architecture/nkp-format.md）。
const PACKS_ENV := "NK2_EXPORT_DATA_PACKS"
const PACKED_CATEGORIES: Array[String] = ["tables/", "events/", "maps/", "images/"]

var _debug: bool = true
## 本次导出的数据走 .nkp：包与 packs.json 由 _export_begin 加入，打包类别的散放文件不进包。
var _packed: bool = false


func _get_name() -> String:
	return "ClassicRawExport"


## 发布包排除的原版图像（相对 data/）：images/ 全部、maps/ 与 font/original/ 下的 PNG。
## 与 tools/art/export_check.py 的 is_classic_image 保持一致。
static func is_classic_image(relative: String) -> bool:
	return (
		relative.begins_with("images/")
		or (relative.begins_with("maps/") and relative.ends_with(".png"))
		or (relative.begins_with("font/original/") and relative.ends_with(".png"))
	)


## 分包导出（与 PackMount.FEATURE 相同）：音乐、音效不进基础包。
static func is_audio(relative: String) -> bool:
	return relative.begins_with("music/") or relative.begins_with("sfx/")


## 打成 .nkp 的数据类别（pack_data.py CATEGORIES）。
static func is_packed_category(relative: String) -> bool:
	for prefix: String in PACKED_CATEGORIES:
		if relative.begins_with(prefix):
			return true
	return false


## 工程数据目录自己打过包时留下的包与清单（data/*.nkp、data/packs.json）；导出用暂存目录里的。
static func is_data_pack_file(relative: String) -> bool:
	return relative == "packs.json" or (relative.ends_with(".nkp") and not "/" in relative)


## .gdignore下的内容按清单原始SHA带入；音效与音乐保持同一导出路径。
static func is_raw_payload(relative: String) -> bool:
	return (
		relative.begins_with("images/")
		or relative.begins_with("maps/")
		or relative.begins_with("music/")
		or relative.begins_with("sfx/")
		or relative.ends_with(".png")
	)


func _export_begin(features: PackedStringArray, is_debug: bool, _path: String, _flags: int) -> void:
	# images/、maps/、music/、sfx/均有.gdignore；各自由同名前缀按SHA显式带入。
	# OGG以原字节读取，避免依赖引擎导入缓存；其余PNG沿用扩展名规则。
	_debug = is_debug
	_add_data_packs(OS.get_environment(PACKS_ENV))
	var manifest: Dictionary = _manifest()
	if manifest.is_empty():
		return
	var skipped: int = 0
	for row: Dictionary in manifest.get("files", []):
		var relative: String = row.get("path", "")
		if relative.is_absolute_path() or ".." in relative.split("/") or "\\" in relative:
			_fail("内容路径无效：" + relative)
			continue
		if not is_raw_payload(relative) or (_packed and is_packed_category(relative)):
			continue
		if features.has(SPLIT_FEATURE) and is_audio(relative):
			# 资源打包设计 §5.3：音乐、音效另打 audio.pck，基础包不带。
			continue
		if not _debug and is_classic_image(relative):
			skipped += 1
			continue
		var source: String = "res://data/" + relative
		var expected: String = row.get("sha256", "")
		if not FileAccess.file_exists(source) or FileAccess.get_sha256(source) != expected:
			_fail("classic导出载荷缺失或SHA不符：" + relative)
			continue
		add_file(source, FileAccess.get_file_as_bytes(source), false)
	_info("mode=%s classic_images_excluded=%d" % ["debug" if _debug else "release", skipped])


func _export_file(path: String, _type: String, _features: PackedStringArray) -> void:
	var relative: String = path.trim_prefix("res://data/")
	if (
		_packed
		and relative != path
		and (is_packed_category(relative) or is_data_pack_file(relative))
	):
		skip()
		return
	if not _debug and is_classic_image(path.trim_prefix("res://data/")):
		skip()
		return
	if _debug or path != MANIFEST_PATH:
		return
	var manifest: Dictionary = _manifest()
	if manifest.is_empty():
		return
	skip()
	add_file(path, release_manifest(manifest), false)


## 暂存目录里的 .nkp 与 packs.json 原样放到包内 data/；没有暂存目录时照旧带散放文件。
func _add_data_packs(stage: String) -> void:
	_packed = not stage.is_empty()
	if not _packed:
		return
	var files: PackedStringArray = DirAccess.get_files_at(stage)
	if not files.has("packs.json"):
		_fail("数据包暂存目录缺少 packs.json：" + stage)
		return
	for file: String in files:
		if is_data_pack_file(file):
			add_file(
				"res://data/" + file, FileAccess.get_file_as_bytes(stage.path_join(file)), false
			)
	_info("data_packs=%d" % (files.size() - 1))


## 发布包内的 data/manifest.json：去掉原版图像条目，其余字段不变。
## JSON 数值读回仍是同一浮点值，GameData 看到的字段与原清单一致。
static func release_manifest(manifest: Dictionary) -> PackedByteArray:
	var result: Dictionary = manifest.duplicate(true)
	var kept: Array = []
	for row: Variant in manifest.get("files", []):
		if not (row is Dictionary and is_classic_image((row as Dictionary).get("path", ""))):
			kept.append(row)
	result["files"] = kept
	return JSON.stringify(result, "  ", true, true).to_utf8_buffer()


func _manifest() -> Dictionary:
	if not FileAccess.file_exists(MANIFEST_PATH):
		_fail("缺少内容清单")
		return {}
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST_PATH))
	if not raw is Dictionary:
		_fail("内容清单格式无效")
		return {}
	return raw


func _info(message: String) -> void:
	get_export_platform().add_message(
		EditorExportPlatform.EXPORT_MESSAGE_INFO, "ClassicRawExport", message
	)


func _fail(message: String) -> void:
	get_export_platform().add_message(
		EditorExportPlatform.EXPORT_MESSAGE_ERROR, "ClassicRawExport", message
	)
