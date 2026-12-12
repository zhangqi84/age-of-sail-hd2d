# 资源打包设计 §5.3：按清单把美术、音频打成独立 PCK（art.pck、audio.pck）。
# 导出插件在带 split_packs 特性的导出里不把这两类放进基础包，由 tools/export_game.py 在导出后
# 调 pack_tool.gd 打出这两个包，放在基础包旁边。逐项按清单核 SHA，任何一项不符都不出包。
extends RefCounted

const ART_ROOT: String = "res://content/art/"
const ART_MANIFEST: String = "res://content/art/export_manifest.json"
const DATA_ROOT: String = "res://data/"
const DATA_MANIFEST: String = "res://data/manifest.json"
const ModernArtExport = preload("res://addons/raw_classic_export/modern_art_export.gd")
const ClassicRawExport = preload("res://addons/raw_classic_export/raw_export.gd")
## 12-09 方案二：打包时把 PNG 换成无损 WebP，包内路径与扩展名不变，ArtResolver.decode_image 按文件头选解码器。
## 前缀在这里的目录不换。海战海岸绘制图（2048²）本机实测单张解码 42.5→47.2 ms、慢约 11%，
## 进海首次卡顿敏感（RC-369），保持 PNG；其余大图解码合计慢约 4.5%、小图更快。
const LOSSLESS_SKIP_PREFIXES: PackedStringArray = ["hd2d/battle/coast/"]
## 包内转码表：files 为包内路径 → sha256（包内字节）、size、source_sha256（清单里的原图）、codec；
## omitted 为有意不打包的清单条目（EXPORT_OMIT）。
## 只在 art.pck 里，仓库里没有；tools/art/export_check.py 据此核对换过的文件。
const TRANSCODE_TABLE: String = "res://content/art/export_transcode.json"
const CODEC_WEBP_LOSSLESS: String = "webp_lossless"
const CODEC_WEBP_LOSSY: String = "webp_lossy_q90"
## 12-09 方案一（用户定 q90）：只有这些目录（相对 content/art/，只认直属文件、不含子目录）里的不透明写实插画
## 走有损 WebP；界面切图、立绘、精灵帧、带透明通道的、像素风或带硬边线稿的一律不在名单里，照旧无损。
## 船卡只收彩绘（ship_cards/ 与 ship_cards/v/），线稿 ship_cards/lineart*/ 不收。
## 本机实测各类解码合计都比无损快（设施 3596→2490 ms、结局 2161→1296、剧情 1367→882、
## 发现物 820→737、海上事件 149→127、船卡 397→233）。海战海岸绘制图不转（见 LOSSLESS_SKIP_PREFIXES）。
const LOSSY_DIRS: PackedStringArray = [
	"shared/facilities",
	"shared/endings",
	"shared/story",
	"shared/discoveries",
	"shared/sea_events",
	"shared/ship_cards",
	"shared/ship_cards/v",
]
const LOSSY_QUALITY: float = 0.90
## 有损结果的峰值信噪比低于这个值就退回无损（引擎 Image.compute_image_metrics）。
const LOSSY_MIN_PSNR: float = 36.0
## 12-09 方案三：发布包里用不上、但仓库与清单照旧保留的美术（相对 content/art/）。
## 结局插画有 8:3 宽幅版（<名>_83）时遮幅段一律用宽幅版（EndingArt.scene），16:9 原图只在“终”屏
## （SEGMENT_FIN，取最后一张插画）用到；下面 13 张从不是“终”屏前的最后一张（后日谈 e*_epilogue、
## 史书全景 h1～h4 才是），不进 art.pck。登记在转码表 omitted 里，tools/art/export_check.py 据此放行。
const EXPORT_OMIT: PackedStringArray = [
	"shared/endings/d_bg.png",
	"shared/endings/d_epilogue.png",
	"shared/endings/e0_bg.png",
	"shared/endings/e0_climax.png",
	"shared/endings/e1_climax.png",
	"shared/endings/e2_bg.png",
	"shared/endings/e2_climax.png",
	"shared/endings/e3_bg.png",
	"shared/endings/e3_climax.png",
	"shared/endings/e4_bg.png",
	"shared/endings/e4_climax.png",
	"shared/endings/e5_climax.png",
	"shared/endings/r_epilogue.png",
]
const STAGE_DIR: String = ".art_webp_stage"
## 无损编码用引擎默认压缩档（method 2、因子 25）。12-09 本机探针：最高档（6、100）只多省约 5 个百分点，
## 打包慢 18 倍；压缩档只影响体积与打包耗时，不影响解码结果。


## 美术包的文件：export_manifest.json 每一行，加清单本身。返回 {"files": [...], "errors": [...]}。
static func art_entries() -> Dictionary:
	var files: Array[String] = []
	var errors: Array[String] = []
	var rows: Array = ModernArtExport.load_rows(ART_MANIFEST)
	if rows.is_empty():
		errors.append("缺少或无效的美术导出清单：" + ART_MANIFEST)
	for raw: Variant in rows:
		var problem: String = ModernArtExport.check_row(raw, ART_ROOT)
		if not problem.is_empty():
			errors.append(problem)
			continue
		var row: Dictionary = raw
		if EXPORT_OMIT.has(str(row["path"])):
			continue
		files.append(ART_ROOT + str(row["path"]))
	files.append(ART_MANIFEST)
	return {"files": files, "errors": errors}


## 音频包的文件：data/manifest.json 里 music/、sfx/ 下的每一项（音乐、音效与各自的索引）。
static func audio_entries() -> Dictionary:
	var files: Array[String] = []
	var errors: Array[String] = []
	var rows: Array = ModernArtExport.load_rows(DATA_MANIFEST)
	if rows.is_empty():
		errors.append("缺少或无效的内容清单：" + DATA_MANIFEST)
	for raw: Variant in rows:
		if not raw is Dictionary:
			errors.append("内容清单条目格式无效")
			continue
		var row: Dictionary = raw
		var relative: String = str(row.get("path", ""))
		if not ClassicRawExport.is_audio(relative):
			continue
		var source: String = DATA_ROOT + relative
		if not FileAccess.file_exists(source):
			errors.append("音频文件缺失：" + relative)
		elif FileAccess.get_sha256(source) != str(row.get("sha256", "")):
			errors.append("音频 SHA 不符：" + relative)
		else:
			files.append(source)
	return {"files": files, "errors": errors}


## 包内路径与工程里的 res:// 路径相同，载入后调用方照旧按原路径读。
static func write(pck_path: String, files: Array[String]) -> Error:
	var packer: PCKPacker = PCKPacker.new()
	var error: Error = packer.pck_start(pck_path)
	if error != OK:
		return error
	for path: String in files:
		error = packer.add_file(path, path)
		if error != OK:
			return error
	return packer.flush()


## 一张 PNG 的无损 WebP 版：比原文件小，且解码后格式、宽高、像素字节
## 与原 PNG 逐字节一致才返回，否则返回空数组（调用方照旧放原 PNG）。
static func lossless_webp(png: PackedByteArray) -> PackedByteArray:
	var source: Image = Image.new()
	if png.is_empty() or source.load_png_from_buffer(png) != OK or source.is_empty():
		return PackedByteArray()
	var webp: PackedByteArray = source.save_webp_to_buffer(false)
	if webp.is_empty() or webp.size() >= png.size():
		return PackedByteArray()
	var back: Image = Image.new()
	if back.load_webp_from_buffer(webp) != OK:
		return PackedByteArray()
	if (
		back.get_format() != source.get_format()
		or back.get_size() != source.get_size()
		or back.get_data() != source.get_data()
	):
		return PackedByteArray()
	return webp


## 美术包：PNG 能无损换成更小的 WebP 就换（见 lossless_webp），其余原样；另加转码表。
## stats 里写入 converted（换了几张）与 saved（省下的字节数）。
static func write_art(pck_path: String, files: Array[String], stats: Dictionary) -> Error:
	var stage: String = pck_path.get_base_dir().path_join(STAGE_DIR)
	var converted: int = 0
	var lossy_count: int = 0
	var saved: int = 0
	if DirAccess.make_dir_recursive_absolute(stage) != OK:
		return ERR_CANT_CREATE
	var packer: PCKPacker = PCKPacker.new()
	var error: Error = packer.pck_start(pck_path)
	var table: Dictionary = {}
	var staged: Array[String] = []
	for path: String in files:
		if error != OK:
			break
		var source: String = path
		if path.get_extension() == "png" and not skipped(path):
			var png: PackedByteArray = FileAccess.get_file_as_bytes(path)
			var codec: String = CODEC_WEBP_LOSSLESS
			var webp: PackedByteArray = lossy_webp(png) if lossy(path) else PackedByteArray()
			if webp.is_empty():
				webp = lossless_webp(png)
			else:
				codec = CODEC_WEBP_LOSSY
				lossy_count += 1
			if not webp.is_empty():
				source = stage.path_join("%d.webp" % staged.size())
				error = _store(source, webp)
				staged.append(source)
				table[path.trim_prefix(ART_ROOT)] = {
					"codec": codec,
					"sha256": _sha256(webp),
					"size": webp.size(),
					"source_sha256": _sha256(png),
				}
				converted += 1
				saved += png.size() - webp.size()
		if error == OK:
			error = packer.add_file(path, source)
	if error == OK:
		var table_file: String = stage.path_join("export_transcode.json")
		var omitted: Array[String] = []
		omitted.assign(EXPORT_OMIT)
		var body: String = JSON.stringify(
			{"schema_version": 1, "files": table, "omitted": omitted}, "\t", true
		)
		error = _store(table_file, body.to_utf8_buffer())
		staged.append(table_file)
		if error == OK:
			error = packer.add_file(TRANSCODE_TABLE, table_file)
	if error == OK:
		error = packer.flush()
	for file: String in staged:
		DirAccess.remove_absolute(file)
	DirAccess.remove_absolute(stage)
	stats["converted"] = converted
	stats["lossy"] = lossy_count
	stats["saved"] = saved
	return error


static func _store(path: String, bytes: PackedByteArray) -> Error:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_buffer(bytes)
	file.close()
	return OK


static func _sha256(bytes: PackedByteArray) -> String:
	var digest: HashingContext = HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(bytes)
	return digest.finish().hex_encode()


## 在 LOSSLESS_SKIP_PREFIXES 下的美术不换（前缀相对 content/art/）。
static func skipped(path: String) -> bool:
	var relative: String = path.trim_prefix(ART_ROOT)
	for prefix: String in LOSSLESS_SKIP_PREFIXES:
		if relative.begins_with(prefix):
			return true
	return false


## 直属于 LOSSY_DIRS 名单目录（且不在 LOSSLESS_SKIP_PREFIXES 里）的才考虑有损。
static func lossy(path: String) -> bool:
	if skipped(path):
		return false
	return LOSSY_DIRS.has(path.trim_prefix(ART_ROOT).get_base_dir())


## 一张不透明 PNG 的 q90 有损 WebP：原图是 RGB8（带透明通道的不走有损）、结果更小、解码后宽高与格式不变、
## 峰值信噪比不低于 LOSSY_MIN_PSNR 才返回，否则返回空数组（调用方退回无损）。
static func lossy_webp(png: PackedByteArray) -> PackedByteArray:
	var source: Image = Image.new()
	if png.is_empty() or source.load_png_from_buffer(png) != OK or source.is_empty():
		return PackedByteArray()
	if source.get_format() != Image.FORMAT_RGB8:
		return PackedByteArray()
	var webp: PackedByteArray = source.save_webp_to_buffer(true, LOSSY_QUALITY)
	if webp.is_empty() or webp.size() >= png.size():
		return PackedByteArray()
	var back: Image = Image.new()
	if back.load_webp_from_buffer(webp) != OK:
		return PackedByteArray()
	if back.get_format() != source.get_format() or back.get_size() != source.get_size():
		return PackedByteArray()
	if psnr(source, back) < LOSSY_MIN_PSNR:
		return PackedByteArray()
	return webp


## 两张同尺寸同格式图的峰值信噪比（dB，标准口径：只算颜色通道的均方误差）。
## 引擎 compute_image_metrics 的 peak_snr 把 RGB 图也按 RGBA 四个通道平均（透明通道误差为 0），
## 比标准口径高约 1.25 dB（12-09 实打 art.pck 用 PIL 核对发现）；这里取它的 mean_squared 按通道数换算回来。
static func psnr(a: Image, b: Image) -> float:
	var metrics: Dictionary = a.compute_image_metrics(b, false)
	var mse: float = metrics.get("mean_squared", 0.0)
	if a.get_format() == Image.FORMAT_RGB8:
		mse *= 4.0 / 3.0
	if mse <= 0.0:
		return 1000.0
	return 10.0 * log(255.0 * 255.0 / mse) / log(10.0)
