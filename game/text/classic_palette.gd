# K03导出BRG4→DAC RGB6；默认使用已核菜单前驱初始表，不宣称复刻动态场景调色。
class_name ClassicPalette
extends RefCounted
const INITIAL: String = "MAIN.EXE:PALETTE:DS8C36-init"


static func load_from(directory: String, identifier: String = INITIAL) -> Array[Color]:
	# TODO(needs-research): 通用对话在各场景的调色表选择未闭合；只复用已核初始表。
	if identifier == INITIAL:
		Diagnostics.warn(&"text.palette_context_pending", {"id": identifier})
	var path: String = directory.path_join("images/index.json")
	var expected: String = ""
	var manifest: Dictionary = ArtResolver._object(directory.path_join("manifest.json"))
	for row: Dictionary in manifest.get("files", []):
		if row.get("path") == "images/index.json":
			expected = row.get("sha256", "")
	if expected.is_empty() or PackFiles.sha256(path) != expected:
		Diagnostics.warn(&"text.palette_unverified")
		return []
	var index: Dictionary = ArtResolver._object(path)
	for entry: Dictionary in index.get("graph_palettes", []):
		if entry.get("id") != identifier:
			continue
		var result: Array[Color] = []
		for raw: Array in entry.get("rgb6", []):
			if raw.size() != 3:
				return []
			var r: float = raw[0]
			var g: float = raw[1]
			var b: float = raw[2]
			if minf(r, minf(g, b)) < 0 or maxf(r, maxf(g, b)) > 63:
				return []
			result.append(Color(r / 63.0, g / 63.0, b / 63.0))
		return result
	Diagnostics.warn(&"text.palette_missing", {"id": identifier})
	return []
