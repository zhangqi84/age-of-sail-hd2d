# RC-409 延伸（进港主线程回读，RC-480 同类）：城市房屋模型进港预热时要拆面（surface_get_arrays）和调色（get_image），
# 两者在 GLB 生成的 ArrayMesh、ImageTexture 上都会把数据从显卡读回，读回前要等全部在途帧做完（RC-480 的卡点）。
# 模型是 ArtResolver 运行时用 GLTFDocument 从 .glb 原字节生成的，生成时手里本来就有 CPU 侧的原始数据：
# 每个 ImporterMesh 的各面顶点数组、每张图在 GLB 里的位置。这里在生成场景后把它们挂到网格与贴图的元数据上，
# 拆面、调色先取元数据，不再向显卡要；没挂的（不是从 GLB 生成的资源）才退回原来的读回，并计数（用例核对为 0）。
# 不离线烤、不入库新文件：数据就在 GLB 里，随模型走，模型换了自然跟着换，没有过期问题。
# 内存：面数组常驻（全港约 8 MB，随进程级模型缓存）；贴图只记 GLB 路径与这张图在文件里的偏移、长度，
# 调色时按偏移只读这一张再解码（全挂压缩字节实测全港约 110 MB，不常驻）。
# 切线不补：GLB 原始数组没有切线，显卡读回的切线是引擎存顶点时（法线与切线按八面体编码打包）由法线合成的占位值；
# 原始数组原样 add_surface，引擎同样合成，读回与原网格的切线只差量化误差（实测最大 0.0025；另算 MikkTSpace 则差 2.0）。
# 城市房屋模型拆出的单面网格只配城市淡出与遮挡幽灵两套着色器，都不用切线与法线贴图。
# 顶点位置用原始值（读回的是引擎压缩量化后的，最大差约 2.4 毫米，画面无差别）。
class_name ModelCpuData
extends RefCounted

## ArrayMesh 元数据：各面 [Mesh.PrimitiveType, 顶点数组]（多面网格与单面街屋模型均挂，避免搭城读回显卡）。
const SURFACES: StringName = &"rc480_surfaces"
## Texture2D 元数据：[GLB 路径, MIME 类型, 文件内偏移, 长度]（调色时按偏移读这一张再解码，不常驻字节与像素）。
const ENCODED: StringName = &"rc480_encoded"

## 退回读回的次数（主线程；用例核对进港预热路径上为 0）。
static var readbacks: int = 0


## 单面城市街屋模型（含 harbor16、lisbon、precincts、各区及扩展包街坊目录，排除整城 districts 整块模型）
## 在搭城时要按门位重算顶点（Hd2dCityFrontage.fit），保留导入数组以免后台线程向显卡读回。
static func _keep_single_surface(path: String) -> bool:
	return path.contains("/city/") and not path.contains("/districts/")


## GLTFDocument.generate_scene 之后调：多面网格与单面街屋挂各面 CPU 数组，贴图记下在 GLB 文件里的位置。
## path 为 GLB 资源路径，data 为它的原字节（只读文件头与块长度定位二进制块）。
static func attach(state: GLTFState, path: String, data: PackedByteArray) -> void:
	for gltf_mesh: GLTFMesh in state.get_meshes():
		var source: ImporterMesh = gltf_mesh.mesh
		if source == null or (source.get_surface_count() < 2 and not _keep_single_surface(path)):
			continue
		var mesh: ArrayMesh = source.get_mesh()
		var surfaces: Array = []
		for surface: int in source.get_surface_count():
			surfaces.append(
				[source.get_surface_primitive_type(surface), source.get_surface_arrays(surface)]
			)
		mesh.set_meta(SURFACES, surfaces)
	var bin_start: int = _bin_start(data)
	if bin_start < 0:
		return
	var images: Array[Texture2D] = state.get_images()
	var raw: Variant = state.json.get("images", [])
	var entries: Array = raw if raw is Array else []
	var views: Array[GLTFBufferView] = state.get_buffer_views()
	for index: int in mini(images.size(), entries.size()):
		var entry: Dictionary = entries[index] if entries[index] is Dictionary else {}
		var found: float = entry.get("bufferView", -1.0)
		var view_index: int = int(found)
		if images[index] == null or view_index < 0 or view_index >= views.size():
			continue
		var view: GLTFBufferView = views[view_index]
		if view.buffer != 0:  # GLB 只有 0 号缓冲在文件里
			continue
		images[index].set_meta(
			ENCODED,
			[path, str(entry.get("mimeType", "")), bin_start + view.byte_offset, view.byte_length]
		)


## 网格第 surface 面的顶点数组：先取挂上的 CPU 数组；没有时主线程才向渲染服务器读回（计数），
## 后台搭建线程撞上缺项经 WorkerSyncGuard 拦截并返回空数组，由主线程重搭兜底。
static func surface_arrays(mesh: Mesh, surface: int) -> Array:
	if mesh.has_meta(SURFACES):
		var surfaces: Array = mesh.get_meta(SURFACES)
		if surface < surfaces.size():
			var row: Array = surfaces[surface]
			return row[1]
	if not WorkerSyncGuard.allow("Mesh.surface_get_arrays"):
		return []
	readbacks += 1
	return mesh.surface_get_arrays(surface)


## 贴图像素：先取解析器留的解码图（WorkerSyncGuard.PIXELS），再解码挂上的 GLB 原始字节；
## 都没有时主线程才读回（计数），后台搭建线程经 WorkerSyncGuard 拦截并返回 null。
## 返回的 Image 可能是共用的，要改先 duplicate。
static func image_of(texture: Texture2D) -> Image:
	var kept: Image = WorkerSyncGuard.kept_pixels(texture)
	if kept != null:
		return kept
	if texture.has_meta(ENCODED):
		var where: Array = texture.get_meta(ENCODED)
		var offset: int = where[2]
		var length: int = where[3]
		var decoded: Image = _decode(str(where[1]), _read_range(str(where[0]), offset, length))
		if decoded != null:
			return decoded
	if not WorkerSyncGuard.allow("Texture2D.get_image"):
		return null
	readbacks += 1
	return texture.get_image()


static func _decode(mime: String, bytes: PackedByteArray) -> Image:
	var image: Image = Image.new()
	var result: Error = ERR_FILE_UNRECOGNIZED
	match mime:
		"image/png":
			result = image.load_png_from_buffer(bytes)
		"image/jpeg":
			result = image.load_jpg_from_buffer(bytes)
		"image/webp":
			result = image.load_webp_from_buffer(bytes)
	return image if result == OK else null


## GLB 二进制块数据在文件里的起点：12 字节文件头 + JSON 块（8 字节块头 + 长度）+ 8 字节块头；不是 GLB 时为 -1。
static func _bin_start(data: PackedByteArray) -> int:
	if data.size() < 28 or data.slice(0, 4).get_string_from_ascii() != "glTF":
		return -1
	var json_length: int = data.decode_u32(12)
	var start: int = 20 + json_length + 8
	return start if start <= data.size() else -1


## 文件里的一段字节：包里的文件整读再截，散放文件按偏移只读这一段。
static func _read_range(path: String, offset: int, length: int) -> PackedByteArray:
	if PackFiles.is_packed(path):
		return PackFiles.read_bytes(path).slice(offset, offset + length)
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return PackedByteArray()
	file.seek(offset)
	return file.get_buffer(length)
