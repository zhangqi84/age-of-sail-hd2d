# #129：仅加载离线已核候选表与K03 atlas；不把未转录码伪装Unicode。
class_name OriginalNameTables
extends RefCounted

## #238：发布版只用现代字库，仍沿用相同候选表。
var use_modern_glyphs: bool = ArtResolver.feature_probe.call(ArtResolver.RELEASE_FEATURE)
var tables: Dictionary = {}
var glyphs: Dictionary = {}
var _root: String = ""
var _atlases: Dictionary = {}


func load_content(data_root: String) -> bool:
	tables = {}
	glyphs = {}
	_atlases.clear()
	_root = data_root
	var name_path: String = data_root.path_join("font/original/name_selectors.json")
	var font_path: String = data_root.path_join("font/original/index.json")
	if not PackFiles.exists(name_path) or not PackFiles.exists(font_path):
		return false
	var raw: Variant = JSON.parse_string(PackFiles.read_text(name_path))
	var font: Variant = JSON.parse_string(PackFiles.read_text(font_path))
	if not raw is Dictionary or not font is Dictionary:
		return false
	var document: Dictionary = raw
	var font_index: Dictionary = font
	if document.get("schema", 0) != 1 or not font_index.get("verified", false):
		return false
	var categories: Array = document.get("tables", [])
	var common: Dictionary = document.get("common_alternative", {})
	if categories.is_empty() or not _valid_table(common):
		return false
	for category: Dictionary in categories:
		if not _valid_table(category):
			return false
	tables = document
	glyphs = font_index.get("glyphs", {})
	return true


func glyph_texture(font_key: String) -> Texture2D:
	if use_modern_glyphs or not glyphs.has(font_key):
		return null
	var item: Dictionary = glyphs[font_key]
	var file: String = item.get("file", "")
	if file.is_empty() or file.is_absolute_path() or ".." in file.split("/"):
		return null
	if not _atlases.has(file):
		var path: String = _root.path_join(file)
		# 与 ArtResolver 一样直接读包内 PNG 字节，导出后不依赖图片导入映射。
		var bytes: PackedByteArray = (
			PackFiles.read_bytes(path) if PackFiles.exists(path) else PackedByteArray()
		)
		var image: Image = Image.new()
		if bytes.is_empty() or image.load_png_from_buffer(bytes) != OK or image.is_empty():
			return null
		_atlases[file] = ImageTexture.create_from_image(image)
	var position: Array = item.get("position", [])
	var size: Array = item.get("size", [])
	if position.size() != 2 or size.size() != 2:
		return null
	var atlas: Texture2D = _atlases[file]
	var x: float = position[0]
	var y: float = position[1]
	var width: float = size[0]
	var height: float = size[1]
	var region: Rect2 = Rect2(x, y, width, height)
	if width <= 0 or height <= 0 or not Rect2(Vector2.ZERO, atlas.get_size()).encloses(region):
		return null
	var texture: AtlasTexture = AtlasTexture.new()
	texture.atlas = atlas
	texture.region = region
	return texture


func _valid_table(table: Dictionary) -> bool:
	var pages: Array = table.get("pages", [])
	var transitions: Array = table.get("page_transitions", [])
	if pages.is_empty() or pages.size() != transitions.size():
		return false
	for transition: Dictionary in transitions:
		var next: int = transition.get("next", -1)
		var previous: int = transition.get("previous", -1)
		if next < 0 or previous < 0 or next >= pages.size() or previous >= pages.size():
			return false
	return true
