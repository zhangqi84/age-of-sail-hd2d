# 验收：无（12-09 发布包瘦身方案一～三：白名单插画 q90 有损、其余无损 WebP、按文件头选解码器、不打包用不上的结局原图）
# tools/export/split_packs.gd 只在解码结果与原 PNG 逐字节一致时才换；ArtResolver.decode_image
# 按 RIFF....WEBP 文件头选解码器，包内路径与扩展名不变。
extends GutTest

const SplitPacks = preload("res://tools/export/split_packs.gd")
const ModernArtExportScript = preload("res://addons/raw_classic_export/modern_art_export.gd")
const ROOT: String = "user://test_art_webp_lossless"
const SMALL_ART: String = "res://content/art/shared/ui_hd2d/a0/keycap/a.png"
const LARGE_ART: String = "res://content/art/shared/facilities/bank_0.png"
## 方案一白名单里的写实插画（512² 发现物、1080p 剧情），抽检有损后的信噪比。
const LOSSY_SAMPLES: Array[String] = [
	"res://content/art/shared/discoveries/0.png",
	"res://content/art/shared/story/ev1_0.png",
]


func after_each() -> void:
	if not DirAccess.dir_exists_absolute(ROOT):
		return
	for name: String in DirAccess.get_files_at(ROOT):
		DirAccess.remove_absolute(ROOT.path_join(name))
	DirAccess.remove_absolute(ROOT)


func _rgba_fixture() -> Image:
	# 带半透明与全透明像素；全透明处的颜色也不为零，确认无损编码不改动不可见像素。
	var image: Image = Image.create_empty(64, 48, false, Image.FORMAT_RGBA8)
	for y: int in image.get_height():
		for x: int in image.get_width():
			var alpha: float = 0.0 if x < 8 else float(y) / 47.0
			image.set_pixel(x, y, Color8(x * 4, y * 5, (x * y) % 256, int(alpha * 255.0)))
	return image


func _assert_same(decoded: Image, source: Image) -> void:
	assert_eq(decoded.get_format(), source.get_format())
	assert_eq(decoded.get_size(), source.get_size())
	assert_true(decoded.get_data() == source.get_data(), "像素字节应与原图逐字节一致")


func test_lossless_webp_is_pixel_identical_for_rgba_and_rgb() -> void:
	var rgba: Image = _rgba_fixture()
	var rgb: Image = _rgba_fixture()
	rgb.convert(Image.FORMAT_RGB8)
	for source: Image in [rgba, rgb]:
		var png: PackedByteArray = source.save_png_to_buffer()
		var webp: PackedByteArray = SplitPacks.lossless_webp(png)
		assert_false(webp.is_empty(), "小图应换成无损 WebP")
		assert_true(ArtResolver.is_webp(webp))
		assert_lt(webp.size(), png.size())
		var decoded: Image = Image.new()
		assert_eq(ArtResolver.decode_image(decoded, webp), OK)
		_assert_same(decoded, source)


func test_real_art_png_round_trips_through_decode_image() -> void:
	var png: PackedByteArray = FileAccess.get_file_as_bytes(SMALL_ART)
	assert_false(png.is_empty(), SMALL_ART)
	var source: Image = Image.new()
	assert_eq(source.load_png_from_buffer(png), OK)
	var webp: PackedByteArray = SplitPacks.lossless_webp(png)
	assert_false(webp.is_empty())
	var decoded: Image = Image.new()
	assert_eq(ArtResolver.decode_image(decoded, webp), OK)
	_assert_same(decoded, source)


func test_large_png_converts_and_invalid_png_stays_png() -> void:
	var large: Image = Image.create_empty(1024, 1024, false, Image.FORMAT_RGB8)
	for y: int in large.get_height():
		for x: int in large.get_width():
			large.set_pixel(x, y, Color8(x % 256, y % 256, (x ^ y) % 256))
	var webp: PackedByteArray = SplitPacks.lossless_webp(large.save_png_to_buffer())
	assert_false(webp.is_empty(), "大图同样换")
	var decoded: Image = Image.new()
	assert_eq(ArtResolver.decode_image(decoded, webp), OK)
	_assert_same(decoded, large)
	assert_true(SplitPacks.lossless_webp(PackedByteArray()).is_empty())
	# 坏数据：引擎 PNG 解码器自己报 4 行错，返回空，调用方照旧放原文件。
	assert_true(SplitPacks.lossless_webp(PackedByteArray([1, 2, 3, 4])).is_empty())
	assert_engine_error_count(4, "坏 PNG 只有引擎解码器的报错")


func test_skip_prefixes_match_relative_art_paths() -> void:
	assert_false(SplitPacks.skipped(SMALL_ART))
	for prefix: String in SplitPacks.LOSSLESS_SKIP_PREFIXES:
		assert_true(SplitPacks.skipped(SplitPacks.ART_ROOT + prefix + "x.png"), prefix)


func test_decode_image_picks_decoder_by_header() -> void:
	var source: Image = _rgba_fixture()
	var png: PackedByteArray = source.save_png_to_buffer()
	assert_false(ArtResolver.is_webp(png))
	var decoded: Image = Image.new()
	assert_eq(ArtResolver.decode_image(decoded, png), OK)
	_assert_same(decoded, source)
	# 文件头像 WebP、内容不完整：解码失败返回错误码，调用方按缺图处理，不崩。
	var broken: PackedByteArray = "RIFF".to_ascii_buffer()
	broken.append_array(PackedByteArray([0, 0, 0, 0]))
	broken.append_array("WEBPVP8L".to_ascii_buffer())
	assert_true(ArtResolver.is_webp(broken))
	assert_false(ArtResolver.is_webp(PackedByteArray([82, 73, 70, 70])))
	assert_ne(ArtResolver.decode_image(Image.new(), PackedByteArray()), OK, "空字节不进解码器")
	assert_ne(ArtResolver.decode_image(Image.new(), broken), OK)
	assert_engine_error_count(3, "残缺 WebP 只有引擎解码器的报错")


func test_write_art_swaps_pngs_and_writes_stats() -> void:
	assert_eq(DirAccess.make_dir_recursive_absolute(ROOT), OK)
	var files: Array[String] = [SMALL_ART, LARGE_ART]
	var stats: Dictionary = {}
	var pck: String = ROOT.path_join("art.pck")
	assert_eq(SplitPacks.write_art(pck, files, stats), OK)
	var converted: int = stats.get("converted", -1)
	var lossy_count: int = stats.get("lossy", -1)
	var saved: int = stats.get("saved", 0)
	assert_eq(converted, 2, "界面切图换无损、设施插画换有损")
	assert_eq(lossy_count, 1, "只有白名单里的设施插画走有损")
	assert_gt(saved, 0)
	assert_true(FileAccess.file_exists(pck))
	assert_false(DirAccess.dir_exists_absolute(ROOT.path_join(SplitPacks.STAGE_DIR)), "暂存目录应清掉")


func test_export_omit_only_drops_ending_originals_never_shown_full_screen() -> void:
	var rows: Array = ModernArtExportScript.load_rows(SplitPacks.ART_MANIFEST)
	var listed: Dictionary = {}
	for raw: Variant in rows:
		var row: Dictionary = raw
		listed[str(row["path"])] = true
	var art: Dictionary = SplitPacks.art_entries()
	var files: Array = art["files"]
	for path: String in SplitPacks.EXPORT_OMIT:
		assert_true(listed.has(path), "不打包的条目应在导出清单里：" + path)
		assert_false(files.has(SplitPacks.ART_ROOT + path), "不进 art.pck：" + path)
		# 宽幅版必须在包里，遮幅段才不缺图。
		var wide: String = (
			SplitPacks.ART_ROOT + path.trim_suffix(".png") + EndingArt.WIDE_SUFFIX + ".png"
		)
		assert_true(files.has(wide), "宽幅版在包里：" + wide)
		# “终”屏用 16:9 原图：后日谈与史书全景不能不打包。
		var key: String = "ending:" + path.get_file().get_basename()
		assert_false(EndingCutscenePlan.HISTORY_ART.has(StringName(key)), key)
		for hero: int in EndingCutscenePlan.HERO_IMAGES:
			assert_ne(key, "ending:e%d_epilogue" % hero)


func test_lossy_whitelist_is_by_directory() -> void:
	for path: String in [
		LARGE_ART,
		LOSSY_SAMPLES[0],
		LOSSY_SAMPLES[1],
		"res://content/art/shared/ship_cards/0.png",
		"res://content/art/shared/ship_cards/v/0.png",
	]:
		assert_true(SplitPacks.lossy(path), path)
	for path: String in [
		SMALL_ART,
		"res://content/art/shared/portraits/portrait_20/bust_512.png",
		"res://content/art/shared/ship_cards/lineart/0.png",
		"res://content/art/shared/ship_cards/lineart_small/0.png",
		"res://content/art/shared/ui_hd2d/duel_ult/x.png",
		"res://content/art/hd2d/battle/coast/new_world/east_v1.png",
	]:
		assert_false(SplitPacks.lossy(path), "名单外照旧无损：" + path)


func test_lossy_webp_keeps_size_format_and_psnr() -> void:
	for path: String in LOSSY_SAMPLES:
		var png: PackedByteArray = FileAccess.get_file_as_bytes(path)
		var source: Image = Image.new()
		assert_eq(source.load_png_from_buffer(png), OK, path)
		var webp: PackedByteArray = SplitPacks.lossy_webp(png)
		assert_false(webp.is_empty(), path)
		assert_lt(webp.size(), png.size())
		var decoded: Image = Image.new()
		assert_eq(ArtResolver.decode_image(decoded, webp), OK)
		assert_eq(decoded.get_size(), source.get_size())
		assert_eq(decoded.get_format(), source.get_format())
		assert_gte(SplitPacks.psnr(source, decoded), SplitPacks.LOSSY_MIN_PSNR, path)


func test_lossy_webp_refuses_images_with_alpha() -> void:
	var png: PackedByteArray = _rgba_fixture().save_png_to_buffer()
	assert_true(SplitPacks.lossy_webp(png).is_empty(), "带透明通道的不走有损")
	assert_false(SplitPacks.lossless_webp(png).is_empty(), "退回无损")


func test_psnr_uses_standard_rgb_definition() -> void:
	# 两个像素的 RGB 图，只有一个通道差 10：标准 MSE = 100 / (2 × 3)，PSNR = 10·log10(255² / MSE) ≈ 35.91 dB。
	var a: Image = Image.create_empty(2, 1, false, Image.FORMAT_RGB8)
	var b: Image = Image.create_empty(2, 1, false, Image.FORMAT_RGB8)
	b.set_pixel(0, 0, Color8(10, 0, 0))
	var expected: float = 10.0 * log(255.0 * 255.0 / (100.0 / 6.0)) / log(10.0)
	assert_almost_eq(SplitPacks.psnr(a, b), expected, 0.01)
	assert_gt(SplitPacks.psnr(a, a.duplicate() as Image), 100.0, "完全一致")
