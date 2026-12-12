# get是Object原生单参数方法；用resolve避免非法覆盖，在PR申请契约更名。
class_name ArtResolver
extends RefCounted
## #229 DEC-ART-RELEASE：发布导出由导出插件加此特性；运行时据此默认打开严格模式。
const RELEASE_FEATURE := "art_release"

## 导出特性查询；测试可替换以模拟 art_release，不在正式代码里改（同 ViewSet.feature_probe）。
static var feature_probe: Callable = OS.has_feature
## 读盘解析 JSON 文档的累计次数（RC-411 守门用例核对热路径不再解析清单）。
static var parsed_documents: int = 0
static var _stats_lock: Mutex = Mutex.new()

var data_directory: String
var art_directory: String
## 严格模式：不读任何 classic（原版）图像，缺失的现代素材逐项报错并记入 strict_report()。
## 开发、测试与调试导出默认关闭；只有发布导出（带 art_release 特性）默认打开。
var strict: bool = feature_probe.call(RELEASE_FEATURE)
var _sets: Dictionary = {}
var _cache: Dictionary = {}
## 路径 → _cache 的键（路径加内容哈希）；_cache 里的条目被移出后自动失效，下次从文件重载。
var _path_keys: Dictionary = {}
## _path_keys 所依据的挂载表版本；资源包挂载或清空后整张作废。
var _path_generation: int = PackFiles.generation
var _warned: Dictionary = {}
var _manifest: Dictionary = {}
var _classic_rows: Dictionary = {}
var _strict_missing: Dictionary = {}
## RC-411：按完整路径缓存的 JSON 文档与按 id 建的行索引（界面切图清单 461 KB，每取一张切图都重解析要 4～5 ms）。
## 只缓存解析结果、只读共用；资源包挂载表变了（PackFiles.generation）整体作废，美术目录换了路径不同、自然不串。
var _documents: Dictionary = {}
var _document_rows: Dictionary = {}
var _document_generation: int = PackFiles.generation
## 城市几何在后台线程搭建时也会解析贴图（hd2d_city_view.gd），缓存与缺图记录要加锁。Godot 的 Mutex 可重入。
var _lock: Mutex = Mutex.new()
## RC-409：载入日志里本解析器锁的名字（art<实例号>），STALL 行据此写主线程是否在等它、谁持着它。
var _trace_name: String = ""
## 取锁层数（锁可重入；只在持锁时读写）。
var _depth: int = 0
## RC-409：持锁期间不画帧——读图、读模型时欠下的载入底板一拍，最外层放锁后再补（LoadingPulse.beat）。
var _pulse_owed: bool = false
## 本次解析要把解码后的 Image 挂到贴图上（resolve_keeping_pixels；只在持锁时读写）。
var _keep_pixels: bool = false


## 取锁；载入日志开着时记下谁在等、谁拿到（RC-409 定位主线程挡点）。
## RC-485 审计：仅在日志开启时经 _stats_lock 懒初始化 _trace_name，既无锁前并发写竞态，又保持日志没开时不起名。
func _hold() -> void:
	if not LoadTrace.running():
		_lock.lock()
		_depth += 1
		return
	var trace_name: String = _ensure_trace_name()
	LoadTrace.lock_wait(trace_name)
	_lock.lock()
	_depth += 1
	LoadTrace.lock_got(trace_name)


func _ensure_trace_name() -> String:
	_stats_lock.lock()
	if _trace_name.is_empty():
		_trace_name = "art%d" % get_instance_id()
	var trace_name: String = _trace_name
	_stats_lock.unlock()
	return trace_name


func _release() -> void:
	if LoadTrace.running():
		_stats_lock.lock()
		var trace_name: String = _trace_name
		_stats_lock.unlock()
		if not trace_name.is_empty():
			LoadTrace.lock_free(trace_name)
	_depth -= 1
	var owed: bool = _depth == 0 and _pulse_owed
	if owed:
		_pulse_owed = false
	_lock.unlock()
	if owed:
		LoadingPulse.beat()


func _init(data_root: String = "res://data", art_root: String = "res://content/art") -> void:
	data_directory = data_root
	art_directory = art_root
	# 资源包（.nkp，docs/architecture/nkp-format.md）：两处清单都挂上，下面读文件一律先查包再读散放文件。
	PackFiles.mount_catalog(art_root)
	PackFiles.mount_catalog(data_root)
	var manifest: Dictionary = _object(data_root.path_join("manifest.json"))
	for raw: Variant in manifest.get("files", []):
		if raw is Dictionary:
			var row: Dictionary = raw
			_manifest[row.get("path", "")] = row.get("sha256", "")
	var classic: Dictionary = {}
	var index_path: String = "images/index.json"
	if _verified(index_path):
		for raw: Variant in _object(data_root.path_join(index_path)).get("assets", []):
			if raw is Dictionary:
				var row: Dictionary = raw
				classic[row.get("id", "")] = row.get("file", "")
				_classic_rows[row.get("id", "")] = row
	_sets[&"classic"] = classic


## #122 runtime TileSet与索引纹理仍经过与普通资源相同的清单SHA校验。
func resolve_file(relative: String) -> Texture2D:
	_hold()
	var result: Texture2D = _resolve_file(relative)
	_release()
	return result


func _resolve_file(relative: String) -> Texture2D:
	if strict:
		_report_strict(StringName(relative), &"classic", &"classic_forbidden")
		return null
	if not _safe_path(relative) or not _manifest.has(relative):
		return null
	var expected: String = _manifest[relative]
	return _load_image(data_directory.path_join(relative), expected) as Texture2D


func resolve_indexed(id: StringName) -> Texture2D:
	_hold()
	var result: Texture2D = _resolve_indexed(id)
	_release()
	return result


func _resolve_indexed(id: StringName) -> Texture2D:
	if strict:
		_report_strict(id, &"classic", &"classic_forbidden")
		return null
	var row: Dictionary = _classic_rows.get(String(id), {})
	var relative: String = row.get("shader_indexed_file", "")
	return resolve_file(relative)


func read_verified_json(relative: String) -> Variant:
	if not _verified(relative):
		return null
	return JSON.parse_string(PackFiles.read_text(data_directory.path_join(relative)))


func resolve(id: StringName, art_set: StringName = &"classic") -> Resource:
	LoadTrace.art(id)
	_hold()
	var result: Resource = _resolve(id, art_set)
	_release()
	return result


## 同 resolve，另把解码后的 Image 挂在贴图元数据 WorkerSyncGuard.PIXELS 上（RC-409：城市搭建线程要读墙面、
## 地面、植被贴图的像素，不能在线程里 get_image）。已缓存而没挂的：主线程补挂；线程里不补（守卫兜底）。
## 挂的 Image 随贴图释放；离港时 evict_folder("city") 把城市贴图移出缓存（GameUiCoordinator）。
func resolve_keeping_pixels(id: StringName, art_set: StringName = &"hd2d") -> Resource:
	LoadTrace.art(id)
	_hold()
	_keep_pixels = true
	var result: Resource = _resolve(id, art_set)
	_keep_pixels = false
	_release()
	var texture: Texture2D = result as Texture2D
	if (
		texture != null
		and WorkerSyncGuard.kept_pixels(texture) == null
		and not WorkerSyncGuard.off_main()
	):
		WorkerSyncGuard.attach_pixels(texture, texture.get_image())
	return result


func _resolve(id: StringName, art_set: StringName = &"classic") -> Resource:
	var order: Array[StringName] = [art_set]
	for fallback: StringName in [&"shared", &"classic"]:
		if not order.has(fallback):
			order.append(fallback)
	if strict:
		# 发布包不含原版图像：classic 不参与查找，查到 classic 一律报错。
		if art_set == &"classic":
			_report_strict(id, art_set, &"classic_forbidden")
			return null
		order.erase(&"classic")
	for selected: StringName in order:
		if not _sets.has(selected):
			if not _safe_component(String(selected)):
				continue
			_sets[selected] = (
				_object(art_directory.path_join(selected).path_join("index.json")).get("assets", {})
			)
		var entries: Dictionary = _sets[selected]
		# 帧序列的映射值是字典（resolve_frames），单图查找跳过。
		var raw: Variant = entries.get(String(id), "")
		var relative: String = raw if raw is String else ""
		if not _safe_path(relative):
			continue
		if selected == &"classic" and not _manifest.has(relative):
			continue
		var root: String = (
			data_directory if selected == &"classic" else art_directory.path_join(selected)
		)
		var path: String = root.path_join(relative)
		var expected: String = _manifest[relative] if selected == &"classic" else ""
		var resource: Resource = _load_image(path, expected)
		if resource != null:
			if selected != art_set:
				_warn(&"art.fallback", id, {"requested": art_set, "selected": selected})
			return resource
	if strict:
		_report_strict(id, art_set, &"missing")
		return null
	_warn(&"art.missing", id, {})
	return null


## 只查不载：id 在 art_set（其次 shared）里有现代图文件时返回文件路径，否则空串。不回退 classic，不记缺图
## （调用方按变体顺序试探时，没出的变体不算缺失）。
func asset_path(id: StringName, art_set: StringName = &"hd2d") -> String:
	_hold()
	var result: String = _asset_path(id, art_set)
	_release()
	return result


func _asset_path(id: StringName, art_set: StringName) -> String:
	for selected: StringName in [art_set, &"shared"]:
		if selected == &"classic" or not _safe_component(String(selected)):
			continue
		if not _sets.has(selected):
			_sets[selected] = (
				_object(art_directory.path_join(selected).path_join("index.json")).get("assets", {})
			)
		var entries: Dictionary = _sets[selected]
		var raw: Variant = entries.get(String(id), "")
		var relative: String = raw if raw is String else ""
		if not _safe_path(relative):
			continue
		var path: String = art_directory.path_join(selected).path_join(relative)
		if PackFiles.exists(path):
			return path
	return ""


## 大图（海战海岸绘制图等）：解码成 Image 交给调用方压缩或缩小后自己建贴图，不建贴图、不进缓存，
## 显存随调用方的贴图释放。找不到时返回 null，不记缺图。
func load_image(id: StringName, art_set: StringName = &"hd2d") -> Image:
	var path: String = asset_path(id, art_set)
	if path.is_empty():
		return null
	var image: Image = Image.new()
	if decode_image(image, PackFiles.read_bytes(path)) != OK:
		return null
	return image


## 缓存快照（线 6 10-25 显存）：视图休眠时用 evict_since 把快照之后载入的贴图、模型移出缓存。
func cache_mark() -> Dictionary:
	_hold()
	var mark: Dictionary = {}
	for key: String in _cache:
		mark[key] = true
	_release()
	return mark


## 把 folder 目录下载入的图移出缓存，返回移出条数（RC-376：离港放掉设施背景）。别处仍在用的照常可用。
func evict_folder(folder: String) -> int:
	var part: String = "/" + folder + "/"
	_hold()
	var dropped: int = 0
	for key: String in _cache.keys():
		if key.contains(part):
			_cache.erase(key)
			dropped += 1
	for path: String in _path_keys.keys():
		if not _cache.has(_path_keys[path]):
			_path_keys.erase(path)
	_release()
	return dropped


## 换舞台时放掉上一港用过的大件缓存（GameUiCoordinator.attach_view）：设施背景（RC-376，每张约 8 MB）与
## 城市贴图（RC-409：城市材质、植被贴图挂着解码 Image，不随走过的港一直攒；下次进港重新读、重新挂）。返回移出条数。
func evict_stage_leftovers() -> int:
	return evict_folder("facilities") + evict_folder("city")


## 缓存里挂着的解码 Image 合计字节（RC-409 内存核对）。
func kept_pixel_bytes() -> int:
	_hold()
	var total: int = 0
	var seen: Dictionary = {}
	for value: Variant in _cache.values():
		if not value is Texture2D:
			continue
		var texture: Texture2D = value
		if seen.has(texture.get_instance_id()):
			continue
		seen[texture.get_instance_id()] = true
		var kept: Image = WorkerSyncGuard.kept_pixels(texture)
		if kept != null:
			total += kept.get_data_size()
	_release()
	return total


## 把 mark 之后载入的条目移出缓存，返回移出条数。只是解析器不再持有：别处仍在用的照常可用，
## 没有别处引用的随即释放显存；下次解析从文件重载。
func evict_since(mark: Dictionary) -> int:
	_hold()
	var dropped: int = 0
	for key: String in _cache.keys():
		if not mark.has(key):
			_cache.erase(key)
			dropped += 1
	for path: String in _path_keys.keys():
		if not _cache.has(_path_keys[path]):
			_path_keys.erase(path)
	_release()
	return dropped


## 帧序列（hero_sprite 等“动作 × 方向”）：index.json 的映射值为
## {"dir": 目录, "frames": 帧数, ...}，帧文件为 dir/frame_000.png 起连续编号。
## 返回映射值的副本并加 "textures"（Array[Texture2D]，按帧号）；查找顺序 art_set → shared，
## 不回退 classic。缺任何一帧视为缺失，按 resolve 相同方式诊断，返回空字典。
## 本集或共用集的索引里有没有这条帧序列（不读图、不记缺图诊断；预热只读存在的条目）。
func has_frames(id: StringName, art_set: StringName = &"hd2d") -> bool:
	_hold()
	var found: bool = false
	for selected: StringName in [art_set, &"shared"]:
		if selected == &"classic" or not _safe_component(String(selected)):
			continue
		if not _sets.has(selected):
			_sets[selected] = (
				_object(art_directory.path_join(selected).path_join("index.json")).get("assets", {})
			)
		var entries: Dictionary = _sets[selected]
		if entries.get(String(id)) is Dictionary:
			found = true
			break
	_release()
	return found


func resolve_frames(id: StringName, art_set: StringName = &"hd2d") -> Dictionary:
	LoadTrace.art(id)
	_hold()
	var result: Dictionary = _resolve_frames(id, art_set)
	_release()
	return result


func _resolve_frames(id: StringName, art_set: StringName = &"hd2d") -> Dictionary:
	for selected: StringName in [art_set, &"shared"]:
		if selected == &"classic" or not _safe_component(String(selected)):
			continue
		if not _sets.has(selected):
			_sets[selected] = (
				_object(art_directory.path_join(selected).path_join("index.json")).get("assets", {})
			)
		var entries: Dictionary = _sets[selected]
		var raw: Variant = entries.get(String(id))
		if not raw is Dictionary:
			continue
		var entry: Dictionary = raw
		var folder: Variant = entry.get("dir", "")
		var count: Variant = entry.get("frames", 0)
		if not folder is String or not (count is int or count is float):
			continue
		var relative: String = folder
		var amount: float = count
		var total: int = int(amount)
		if not _safe_path(relative) or total <= 0:
			continue
		var textures: Array[Texture2D] = []
		for index: int in total:
			var path: String = art_directory.path_join(selected).path_join(relative).path_join(
				"frame_%03d.png" % index
			)
			var texture: Texture2D = _load_image(path) as Texture2D
			if texture == null:
				textures.clear()
				break
			textures.append(texture)
		if textures.is_empty():
			continue
		if selected != art_set:
			_warn(&"art.fallback", id, {"requested": art_set, "selected": selected})
		var result: Dictionary = entry.duplicate(true)
		result["textures"] = textures
		return result
	if strict:
		_report_strict(id, art_set, &"missing")
	else:
		_warn(&"art.missing", id, {})
	return {}


## 索引色帧序列（单挑人物，hd2d-battle.md §4.3）：index.json 的映射值为
## {"dir": 帧目录, "frames": 帧数, "manifest": 人物清单, "state": 动作键}。清单里该动作有 "pack" 时读 .nkp 动作包
## （_read_nkp_frames，帧为 deflate 压缩的 L8 像素，"encoding" 为 "deflate"），否则帧文件为 dir/000.png 起的 L8 PNG
## （"encoding" 为 "png"），像素值是色板序号。只读文件、按清单 sha256 校验，不建贴图（播放器自己用一张 L8 贴图逐帧刷新）。
## 返回映射值的副本并加 "frames"（Array[PackedByteArray]，各帧原文）、"offsets"、"sizes"（Array[Vector2i]，
## 裁剪框左上角相对锚点的位置与大小）、"palette"（RGBA8 Image）以及清单里的 fps、loop、hit_frame、
## return_frame、height_px、facing。缺文件或校验不符视为缺失，按 resolve 相同方式诊断，返回空字典。
func resolve_palette_frames(id: StringName, art_set: StringName = &"hd2d") -> Dictionary:
	_hold()
	var result: Dictionary = _resolve_palette_frames(id, art_set)
	_release()
	return result


func _resolve_palette_frames(id: StringName, art_set: StringName) -> Dictionary:
	for selected: StringName in [art_set, &"shared"]:
		if selected == &"classic" or not _safe_component(String(selected)):
			continue
		var result: Dictionary = _indexed_sequence(id, selected)
		if result.is_empty():
			continue
		if selected != art_set:
			_warn(&"art.fallback", id, {"requested": art_set, "selected": selected})
		return result
	if strict:
		_report_strict(id, art_set, &"missing")
	else:
		_warn(&"art.missing", id, {})
	return {}


func _indexed_sequence(id: StringName, selected: StringName) -> Dictionary:
	if not _sets.has(selected):
		_sets[selected] = (_object(art_directory.path_join(selected).path_join("index.json")).get(
			"assets", {}
		))
	var entries: Dictionary = _sets[selected]
	var raw: Variant = entries.get(String(id))
	if not raw is Dictionary:
		return {}
	var entry: Dictionary = raw
	var folder: String = str(entry.get("dir", ""))
	var listing: String = str(entry.get("manifest", ""))
	if not _safe_path(folder) or not _safe_path(listing):
		return {}
	var root: String = art_directory.path_join(selected)
	var manifest: Dictionary = _object(root.path_join(listing))
	var states: Dictionary = manifest.get("states", {})
	var spec: Dictionary = states.get(str(entry.get("state", "")), {})
	var loaded: Dictionary = _sequence_frames(
		manifest, spec, root.path_join(listing.get_base_dir()), root.path_join(folder)
	)
	if loaded.is_empty():
		return {}
	spec = loaded["spec"]
	var meta: Dictionary = loaded["meta"]
	var rows: Array = spec.get("frame_list", [])
	var frames: Array[PackedByteArray] = loaded["frames"]
	var offsets: Array[Vector2i] = []
	var sizes: Array[Vector2i] = []
	# 钉脚数据（缺省为不平移、着地、前沿 0）：pin 为整帧平移（精灵像素，朝前为正），planted 为本帧与上一帧
	# 有同一只脚着地，front 为身体前沿、reach 为刀尖、feet 为双脚中点（相对锚点，朝前为正；reach 缺省取 front）。
	var pins: Array[float] = []
	var planted: Array[bool] = []
	var fronts: Array[int] = []
	var reaches: Array[int] = []
	var feet: Array[float] = []
	# 剑身（攻击动作逐帧的刀根、刀尖，导出帧像素、相对锚点；量不准为 null，存为空数组）：单挑剑影用（hd2d-duel-trail.md）。
	var blades: Array[PackedVector2Array] = []
	for index: int in rows.size():
		var row: Dictionary = rows[index] if rows[index] is Dictionary else {}
		offsets.append(_pair(row.get("offset")))
		sizes.append(_pair(row.get("size")))
		pins.append(_number(row.get("pin"), 0.0))
		planted.append(row.get("planted", true) != false)
		fronts.append(int(_number(row.get("front"), 0.0)))
		reaches.append(int(_number(row.get("reach"), fronts[-1])))
		feet.append(_number(row.get("feet"), 0.0))
		blades.append(_blade(row.get("blade")))
	var result: Dictionary = entry.duplicate(true)
	result["frames"] = frames
	result["offsets"] = offsets
	result["sizes"] = sizes
	result["pins"] = pins
	result["planted"] = planted
	result["fronts"] = fronts
	result["reaches"] = reaches
	result["feet"] = feet
	result["blades"] = blades
	result["key_frame"] = _frame_number(spec.get("key_frame"))
	result["palette"] = loaded["palette"]
	result["encoding"] = loaded["encoding"]
	result["fps"] = _number(meta.get("fps"), 24.0)
	result["height_px"] = _number(meta.get("height_px"), 0.0)
	result["facing"] = str(meta.get("facing", "right"))
	result["loop"] = spec.get("loop", false) == true
	result["hit_frame"] = _frame_number(spec.get("hit_frame"))
	result["return_frame"] = _frame_number(spec.get("return_frame"))
	result["join_frame"] = _frame_number(spec.get("join_frame"))
	return result


## 一个动作的帧原文与色板：清单动作带 "pack" 时读动作包（帧时序与逐帧清单在包头里），否则读逐帧 PNG。
## 返回 {"spec"（动作清单，读包时为包头）, "meta"（fps 等所在字典）, "palette", "frames", "encoding"}；不符返回空。
func _sequence_frames(
	manifest: Dictionary, spec: Dictionary, base: String, folder: String
) -> Dictionary:
	if spec.has("pack"):
		return _pack_frames(spec, base)
	return _png_frames(manifest, spec, base, folder)


func _pack_frames(spec: Dictionary, base: String) -> Dictionary:
	var pack_file: String = str(spec.get("pack", ""))
	var pack: Dictionary = (
		_read_nkp_frames(base.path_join(pack_file), str(spec.get("sha256", "")))
		if _safe_path(pack_file) and pack_file.ends_with(".nkp")
		else {}
	)
	var header: Dictionary = pack.get("header", {})
	var rows: Array = header.get("frame_list", [])
	var frames: Array[PackedByteArray] = pack.get("frames", [] as Array[PackedByteArray])
	if pack.is_empty() or rows.is_empty() or frames.size() != rows.size():
		return {}
	return {
		"spec": header,
		"meta": header,
		"palette": pack["palette"],
		"frames": frames,
		"encoding": "deflate"
	}


func _png_frames(
	manifest: Dictionary, spec: Dictionary, base: String, folder: String
) -> Dictionary:
	var palette_row: Dictionary = manifest.get("palette", {})
	var palette_file: String = str(palette_row.get("file", ""))
	var palette_bytes: PackedByteArray = (
		_verified_bytes(base.path_join(palette_file), str(palette_row.get("sha256", "")))
		if _safe_path(palette_file)
		else PackedByteArray()
	)
	var palette: Image = Image.new()
	var rows: Array = spec.get("frame_list", [])
	if rows.is_empty() or palette_bytes.is_empty() or decode_image(palette, palette_bytes) != OK:
		return {}
	palette.convert(Image.FORMAT_RGBA8)
	var frames: Array[PackedByteArray] = []
	for index: int in rows.size():
		var row: Dictionary = rows[index] if rows[index] is Dictionary else {}
		var bytes: PackedByteArray = _verified_bytes(
			folder.path_join("%03d.png" % index), str(row.get("sha256", ""))
		)
		if bytes.is_empty():
			return {}
		frames.append(bytes)
	return {"spec": spec, "meta": manifest, "palette": palette, "frames": frames, "encoding": "png"}


## 文件原文；expected 为空或 sha256 不符时返回空（索引色帧必须带校验值）。
## 按文件头选解码器（12-09 方案二）：发布包里的 PNG 可能在打包时换成了逐像素一致的无损 WebP，
## 包内路径与扩展名不变；片头介绍卡本身就是 .webp。开头是 RIFF....WEBP 的按 WebP 解，其余按 PNG 解。
static func decode_image(image: Image, bytes: PackedByteArray) -> Error:
	if bytes.is_empty():
		return ERR_FILE_EOF
	if is_webp(bytes):
		return image.load_webp_from_buffer(bytes)
	return image.load_png_from_buffer(bytes)


static func is_webp(bytes: PackedByteArray) -> bool:
	return (
		bytes.size() >= 12
		and bytes.slice(0, 4).get_string_from_ascii() == "RIFF"
		and bytes.slice(8, 12).get_string_from_ascii() == "WEBP"
	)


static func _verified_bytes(path: String, expected: String) -> PackedByteArray:
	if expected.is_empty() or not PackFiles.exists(path):
		return PackedByteArray()
	var bytes: PackedByteArray = PackFiles.read_bytes(path)
	var digest: HashingContext = HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(bytes)
	return bytes if digest.finish().hex_encode() == expected else PackedByteArray()


## 读 .nkp 动作包（nkp-format.md 第 7 节，tools/hd2d/duel_pack.py）：整包按清单 sha256 校验；包元数据即动作头
## （fps、loop、frame_list 等），条目 palette.rgba 与 000.l8…。帧返回 deflate 存储字节，由播放器逐帧解压；
## 原样存放的帧在这里补压缩。返回 {"header", "palette"（RGBA8 Image，宽为色数、高 1）,
## "frames"（Array[PackedByteArray]）}；不符返回空。
static func _read_nkp_frames(path: String, expected: String) -> Dictionary:
	if expected.is_empty() or PackFiles.sha256(path) != expected:
		return {}
	var pack: NkpReader = NkpReader.new()
	if not pack.open(path):
		return {}
	var palette_bytes: PackedByteArray = pack.read("palette.rgba")
	var header: Dictionary = pack.meta()
	var rows: Array = header.get("frame_list", [])
	if palette_bytes.is_empty() or palette_bytes.size() % 4 != 0:
		return {}
	var palette: Image = Image.create_from_data(
		palette_bytes.size() / 4, 1, false, Image.FORMAT_RGBA8, palette_bytes
	)
	var frames: Array[PackedByteArray] = []
	for index: int in rows.size():
		var id: String = "%03d.l8" % index
		var stored: PackedByteArray = pack.read_stored(id)
		if stored.is_empty():
			return {}
		if pack.codec_of(id) == NkpReader.CODEC_STORE:
			stored = stored.compress(FileAccess.COMPRESSION_DEFLATE)
		frames.append(stored)
	return {"header": header, "palette": palette, "frames": frames}


static func _pair(raw: Variant) -> Vector2i:
	if not raw is Array:
		return Vector2i.ZERO
	var values: Array = raw
	if values.size() < 2:
		return Vector2i.ZERO
	return Vector2i(int(_number(values[0], 0.0)), int(_number(values[1], 0.0)))


static func _frame_number(raw: Variant) -> int:
	return int(_number(raw, -1.0))


## [[刀根 x, y], [刀尖 x, y]] → 两点；缺省或格式不符为空。
static func _blade(raw: Variant) -> PackedVector2Array:
	var result: PackedVector2Array = PackedVector2Array()
	if not raw is Array:
		return result
	var points: Array = raw
	if points.size() != 2:
		return result
	for point: Variant in points:
		if not point is Array:
			return PackedVector2Array()
		var pair: Array = point
		if pair.size() < 2:
			return PackedVector2Array()
		result.append(Vector2(_number(pair[0], 0.0), _number(pair[1], 0.0)))
	return result


static func _number(raw: Variant, fallback: float) -> float:
	if raw is int or raw is float:
		var value: float = raw
		return value
	return fallback


## 3D 模型（海上船模等）：index.json 的映射值为 .glb 相对路径。模型目录带 .gdignore，不经编辑器导入，
## 这里读原字节用 GLTFDocument 生成场景并打包成 PackedScene 缓存，调用方各自 instantiate()。
## 查找顺序 art_set → shared，不回退 classic；缺失时按 resolve 相同方式诊断并返回 null。
func resolve_model(id: StringName, art_set: StringName = &"hd2d") -> PackedScene:
	LoadTrace.art(id)
	_hold()
	var result: PackedScene = _resolve_model(id, art_set)
	_release()
	return result


func _resolve_model(id: StringName, art_set: StringName) -> PackedScene:
	for selected: StringName in [art_set, &"shared"]:
		if selected == &"classic" or not _safe_component(String(selected)):
			continue
		if not _sets.has(selected):
			_sets[selected] = (
				_object(art_directory.path_join(selected).path_join("index.json")).get("assets", {})
			)
		var entries: Dictionary = _sets[selected]
		var raw: Variant = entries.get(String(id), "")
		var relative: String = raw if raw is String else ""
		if not _safe_path(relative) or not relative.ends_with(".glb"):
			continue
		var scene: PackedScene = _load_model(art_directory.path_join(selected).path_join(relative))
		if scene == null:
			continue
		if selected != art_set:
			_warn(&"art.fallback", id, {"requested": art_set, "selected": selected})
		return scene
	if strict:
		_report_strict(id, art_set, &"missing")
	else:
		_warn(&"art.missing", id, {})
	return null


func _load_model(path: String) -> PackedScene:
	if _cache.has(path):
		return _cache[path]
	if not PackFiles.exists(path):
		return null
	_pulse_owed = true
	var doc: GLTFDocument = GLTFDocument.new()
	var state: GLTFState = GLTFState.new()
	var data: PackedByteArray = PackFiles.read_bytes(path)
	if doc.append_from_buffer(data, path.get_base_dir(), state) != OK:
		return null
	var root: Node = doc.generate_scene(state)
	if root == null:
		return null
	ModelCpuData.attach(state, path, data)  # 面数组与图片原始字节挂上，进港拆面、调色不读回显卡
	var scene: PackedScene = PackedScene.new()
	var packed: Error = scene.pack(root)
	root.free()
	if packed != OK:
		return null
	_cache[path] = scene
	return scene


## 严格模式下累计的缺失清单，按 ID 排序；每项含 id、requested（请求的集）与 reason。
## reason 为 classic_forbidden（请求原版图像）或 missing（现代集里没有该素材）。
func strict_report() -> Array[Dictionary]:
	_hold()
	var result: Array[Dictionary] = _strict_report()
	_release()
	return result


func _strict_report() -> Array[Dictionary]:
	var keys: Array = _strict_missing.keys()
	keys.sort()
	var result: Array[Dictionary] = []
	for key: Variant in keys:
		var row: Dictionary = _strict_missing[key]
		result.append(row.duplicate())
	return result


## RC-369：不验哈希的图（现代图全部如此）按路径命中，免得每次取用都重读整个文件、重算 SHA256。
func _load_image(path: String, expected: String = "") -> Resource:
	if _path_generation != PackFiles.generation:
		_path_generation = PackFiles.generation
		_path_keys.clear()
	if expected.is_empty() and _cache.has(_path_keys.get(path, "")):
		return _cache[_path_keys[path]]
	return _read_image(path, expected)


func _read_image(path: String, expected: String) -> Resource:
	# 内容包在resolver生命周期内不可变；新包必须新建resolver以重新验SHA。
	var verified_key: String = path + ":" + expected
	if not expected.is_empty() and _cache.has(verified_key):
		return _cache[verified_key]
	if not PackFiles.exists(path):
		return null
	var bytes: PackedByteArray = PackFiles.read_bytes(path)
	var digest: HashingContext = HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(bytes)
	var actual: String = digest.finish().hex_encode()
	if not expected.is_empty() and actual != expected:
		return null
	var key: String = path + ":" + actual
	if _cache.has(key):
		_path_keys[path] = key
		return _cache[key]
	_pulse_owed = true
	var image: Image = Image.new()
	if decode_image(image, bytes) != OK:
		return null
	var texture: ImageTexture = ImageTexture.create_from_image(image)
	if _keep_pixels:
		WorkerSyncGuard.attach_pixels(texture, image)
	_cache[key] = texture
	_path_keys[path] = key
	if not expected.is_empty():
		_cache[verified_key] = texture
	return texture


func _verified(path: String) -> bool:
	if not _safe_path(path) or not _manifest.has(path):
		return false
	var expected: String = _manifest[path]
	return PackFiles.sha256(data_directory.path_join(path)) == expected


static func _safe_component(value: String) -> bool:
	return not value.is_empty() and value.validate_filename() == value and value not in [".", ".."]


static func _safe_path(value: String) -> bool:
	return (
		not value.is_empty()
		and not value.is_absolute_path()
		and not ".." in value.split("/")
		and not "\\" in value
	)


## path 处 JSON 文档里 list_key 列表按 id_key 建的索引（同 id 取第一行，同逐行查找）；行与文档只读共用，调用方要改先复制。
func document_rows(path: String, list_key: String = "assets", id_key: String = "id") -> Dictionary:
	_hold()
	if _document_generation != PackFiles.generation:
		_document_generation = PackFiles.generation
		_documents.clear()
		_document_rows.clear()
	var key: String = "%s|%s|%s" % [path, list_key, id_key]
	if not _document_rows.has(key):
		if not _documents.has(path):
			_documents[path] = _object(path)
		var document: Dictionary = _documents[path]
		var rows: Dictionary = {}
		for raw: Variant in document.get(list_key, []):
			if not raw is Dictionary:
				continue
			var row: Dictionary = raw
			var id: String = str(row.get(id_key, ""))
			if not rows.has(id):
				rows[id] = row
		_document_rows[key] = rows
	var result: Dictionary = _document_rows[key]
	_release()
	return result


## path 处的 JSON 文档（按完整路径缓存，失效规则同 document_rows）；只读共用。
func document(path: String) -> Dictionary:
	_hold()
	if _document_generation != PackFiles.generation:
		_document_generation = PackFiles.generation
		_documents.clear()
		_document_rows.clear()
	if not _documents.has(path):
		_documents[path] = _object(path)
	var result: Dictionary = _documents[path]
	_release()
	return result


static func _object(path: String) -> Dictionary:
	if not PackFiles.exists(path):
		return {}
	_stats_lock.lock()
	parsed_documents += 1
	_stats_lock.unlock()
	var raw: Variant = JSON.parse_string(PackFiles.read_text(path))
	return raw if raw is Dictionary else {}


func _report_strict(id: StringName, requested: StringName, reason: StringName) -> void:
	var key: String = String(id)
	if _strict_missing.has(key):
		return
	var row: Dictionary = {"id": id, "requested": requested, "reason": reason}
	_strict_missing[key] = row
	# 诊断里另带美术根目录，供测试区分正式素材目录与故意缺图的夹具目录（C2）；strict_report 不变。
	var data: Dictionary = row.duplicate()
	data["art_root"] = art_directory
	Diagnostics.error(&"art.strict_missing", data)
	if OS.has_feature("template"):
		# 导出包里没有诊断面板：同时写引擎错误日志，便于发布冒烟逐项看到缺失素材。
		push_error("ART_STRICT_MISSING %s requested=%s reason=%s" % [id, requested, reason])


func _warn(code: StringName, id: StringName, data: Dictionary) -> void:
	var key: String = String(code) + String(id)
	if not _warned.has(key):
		_warned[key] = true
		data["id"] = id
		Diagnostics.warn(code, data)
