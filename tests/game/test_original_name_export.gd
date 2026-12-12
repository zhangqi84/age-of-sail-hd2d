# 需求：REQ-M13-NAME   验收：ACC-M13-NAME、ACC-X-NAME-ZH
# #292：模拟包内原始 PNG 载荷，没有 Godot 图片导入记录；不依赖真实原版字库。
extends GutTest

const ROOT: String = "user://r5_original_name_export"
const PAYLOAD: String = "atlas.raw"


func after_each() -> void:
	DirAccess.remove_absolute(ROOT.path_join(PAYLOAD))
	DirAccess.remove_absolute(ROOT)


func test_glyph_decodes_raw_png_payload_without_texture_import_metadata() -> void:
	DirAccess.make_dir_recursive_absolute(ROOT)
	var image: Image = Image.create(8, 4, false, Image.FORMAT_RGBA8)
	image.fill(Color.RED)
	# 扩展名故意不是 PNG；正确路径应按 PNG 字节解码，不能依赖图片路径加载器。
	var output: FileAccess = FileAccess.open(ROOT.path_join(PAYLOAD), FileAccess.WRITE)
	output.store_buffer(image.save_png_to_buffer())
	output.close()
	var source: OriginalNameTables = OriginalNameTables.new()
	source.use_modern_glyphs = false
	source._root = ROOT
	source.glyphs = {"fake:export": {"file": PAYLOAD, "position": [4, 0], "size": [4, 4]}}
	var texture: Texture2D = source.glyph_texture("fake:export")
	assert_not_null(texture)
	if texture == null:
		return
	assert_eq(texture.get_size(), Vector2(4, 4))
	assert_eq(texture.get_image().get_pixel(0, 0), Color.RED)
