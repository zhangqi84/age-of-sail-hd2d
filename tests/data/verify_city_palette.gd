# 本机已导出数据的逐行合同核验；不把原版生成JSON作为CI夹具。
# godot --headless --path <repo> --script tests/data/verify_city_palette.gd -- <data目录>
extends SceneTree


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var root: String = args[0] if not args.is_empty() else "res://data"
	var manifest_raw: Variant = JSON.parse_string(
		PackFiles.read_text(root.path_join("manifest.json"))
	)
	if not manifest_raw is Dictionary:
		_fail("缺少manifest")
		return
	var manifest: Dictionary = manifest_raw
	var expected_sha: String = ""
	for row: Dictionary in manifest.get("files", []):
		if row.get("path") == "maps/palette_select.json":
			expected_sha = row["sha256"]
	var path: String = root.path_join("maps/palette_select.json")
	if not manifest.get("verified", false) or expected_sha.is_empty():
		_fail("合同未被verified清单锁定")
		return
	if PackFiles.sha256(path) != expected_sha:
		_fail("palette_select SHA不符")
		return
	var raw: Variant = JSON.parse_string(PackFiles.read_text(path))
	if not raw is Array:
		_fail("合同不是逐行数组")
		return
	var rows: Array = raw
	var city: CityService = CityService.new()
	var seen: Dictionary = {}
	for row: Dictionary in rows:
		var clock: int = row["clock"]
		var override: int = row["reverse_override"]
		var invert: int = row["DAC_invert"]
		var identifier: String = row["palette_id"]
		var palette: int = identifier.get_slice(":", identifier.get_slice_count(":") - 1).to_int()
		var key: Vector2i = Vector2i(clock, override)
		if (
			seen.has(key)
			or city.get_palette_selection(clock, override != 0) != Vector2i(palette, invert)
		):
			_fail("行不符或重复：%s" % row["id"])
			return
		seen[key] = true
	if rows.size() != 72 * 2:
		_fail("缺少72时刻乘两种override的完整范围")
		return
	print("CITY_PALETTE_CONTRACT_OK rows=%d sha256=%s" % [rows.size(), expected_sha])
	quit(0)


func _fail(message: String) -> void:
	printerr(message)
	quit(1)
