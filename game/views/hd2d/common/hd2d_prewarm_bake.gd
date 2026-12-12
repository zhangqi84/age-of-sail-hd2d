# RC-480（RC27 控制台启动 20 次 2 次连续 20～29 秒无响应）：启动时主线程按预热清单逐个
# PrimitiveMesh.get_mesh_arrays()，每次都要把顶点缓冲从显卡读回（buffer_get_data 先等全部在途帧做完）。
# 两份转储都停在这条读回的等待里；显卡为何偶尔迟迟不交帧尚无定论。
# 这里把清单里全部形状的顶点数组在构建时离线烤成一个包（content/hd2d/city_prewarm_shapes.bin），启动直接读包、
# 不再碰渲染服务器。包里记着预热清单 shapes 部分（形状键按行拼接）的 SHA-256、全部形状键与引擎版本，
# 加载时任一不符或包缺失就整包不用、退回原来的逐个读回，并打一行可见日志（NK2_PREWARM）。
# 只核 shapes 部分：包里只有形状数据，清单的 models 列表（各港预解析的模型）变了不影响包；起初核整份清单原文，
# #1832 给 98、99 两港补 models 列表就让包判了过期（形状一个没变），所以改口径（schema 2）。
# 烤制：tools/hd2d/city_prewarm.gd 写完清单后顺带重烤；只重烤用 tools/hd2d/city_prewarm_bake.gd。
# 格式：4 字节魔数 NKPW、8 字节解压后长度（小端）、zstd 压缩的 var_to_bytes(字典)；
# 字典 {schema, engine, shapes_sha256, shapes: {形状键: Mesh.ARRAY_MAX 长的顶点数组}}。
class_name Hd2dPrewarmBake
extends RefCounted

const PATH: String = "res://content/hd2d/city_prewarm_shapes.bin"
const LIST: String = "res://content/hd2d/city_prewarm.json"
const MAGIC: String = "NKPW"
const SCHEMA: int = 2


## 引擎版本（基本几何体的顶点由引擎生成，换版本要重烤）。
static func engine_tag() -> String:
	var info: Dictionary = Engine.get_version_info()
	return "%d.%d.%d.%s" % [info["major"], info["minor"], info["patch"], info["status"]]


## 预热清单里的形状键（读不出时为空）。
static func listed_keys(list_text: String) -> Array[String]:
	var keys: Array[String] = []
	var parsed: Variant = JSON.parse_string(list_text)
	if not parsed is Dictionary:
		return keys
	var document: Dictionary = parsed
	var raw: Variant = document.get("shapes", [])
	for key: Variant in raw if raw is Array else []:
		keys.append(str(key))
	return keys


## 把清单里的形状逐个生成顶点数组并打包（构建时调，读回走渲染服务器，无头即可）。
static func bake(list_text: String) -> PackedByteArray:
	var shapes: Dictionary = {}
	for key: String in listed_keys(list_text):
		var mesh: PrimitiveMesh = Hd2dMeshBatch.shape_from_key(key)
		if mesh == null or Hd2dMeshBatch._shape_key(mesh) != key:
			push_error("预热清单里的形状还原不了：" + key)
			continue
		shapes[key] = mesh.get_mesh_arrays()
	var document: Dictionary = {
		"schema": SCHEMA,
		"engine": engine_tag(),
		"shapes_sha256": shapes_sha256(listed_keys(list_text)),
		"shapes": shapes,
	}
	var raw: PackedByteArray = var_to_bytes(document)
	var out: PackedByteArray = MAGIC.to_ascii_buffer()
	var size: PackedByteArray = PackedByteArray()
	size.resize(8)
	size.encode_u64(0, raw.size())
	out.append_array(size)
	out.append_array(raw.compress(FileAccess.COMPRESSION_ZSTD))
	return out


## 解包并核对：{"shapes": {...}} 或 {"reason": "..."}（缺失、格式、版本、清单哈希、形状键任一不符）。
## keys 是当前清单的形状键（据此算 shapes 部分的哈希并逐个核对）。
static func unpack(data: PackedByteArray, keys: Array[String]) -> Dictionary:
	if data.size() < 12:
		return {"reason": "missing"}
	if data.slice(0, 4).get_string_from_ascii() != MAGIC:
		return {"reason": "magic"}
	var size: int = data.decode_u64(4)
	var raw: PackedByteArray = data.slice(12).decompress(size, FileAccess.COMPRESSION_ZSTD)
	if raw.size() != size:
		return {"reason": "corrupt"}
	var parsed: Variant = bytes_to_var(raw)
	if not parsed is Dictionary:
		return {"reason": "corrupt"}
	var document: Dictionary = parsed
	if document.get("schema", 0) != SCHEMA:
		return {"reason": "schema"}
	if str(document.get("engine", "")) != engine_tag():
		return {"reason": "engine %s" % document.get("engine", "")}
	if str(document.get("shapes_sha256", "")) != shapes_sha256(keys):
		return {"reason": "shapes_sha256"}
	var raw_shapes: Variant = document.get("shapes", {})
	if not raw_shapes is Dictionary:
		return {"reason": "corrupt"}
	var shapes: Dictionary = raw_shapes
	for key: String in keys:
		if not shapes.has(key):
			return {"reason": "keys"}
	if shapes.size() != keys.size():
		return {"reason": "keys"}
	return {"shapes": shapes}


## 启动用：读包、核对当前清单。
static func load_current() -> Dictionary:
	var list_text: String = PackFiles.read_text(LIST)
	var data: PackedByteArray = PackFiles.read_bytes(PATH)
	return unpack(data, listed_keys(list_text))


## 预热清单 shapes 部分的哈希：形状键按清单顺序逐行拼接后的 SHA-256（models 列表不参与）。
static func shapes_sha256(keys: Array[String]) -> String:
	return "\n".join(keys).sha256_text()
