# 把引擎基本几何体（BoxMesh、SphereMesh 等）按变换拼成一个网格（烟囱、图块道具低模按材质合批）。
# 城市几何在后台线程搭（hd2d_city_view.gd）：PrimitiveMesh.get_mesh_arrays 与 SurfaceTool.append_from
# 都要向渲染服务器读回网格，线程里每次要等主线程处理一帧命令，一座城的烟囱就要一两秒。
# 这里按形状参数缓存顶点数组（全进程共用，加锁；同一种零件只读回一次），拼接只在本地数组上做，
# 最后一次 add_surface_from_arrays 交给渲染服务器（不用等）。
# RC-409（RC26 果阿靠港卡死）：读回要等主线程，主线程被挡住时两边互等。改为主线程派出搭建任务前按形状清单
# （content/hd2d/city_prewarm.json，tools/hd2d/city_prewarm.gd 生成）把没缓存的形状先读好（warm_listed），线程里只读缓存。
# 清单没跟上时（内容包新增了形状）：线程里不读回，这一块记进“待主线程补做”（WorkerSyncGuard 记 ERROR），
# 拼好的网格交回主线程后由 finish_on_main 补读、补拼进同一个网格——画面仍对，只是慢一点。
class_name Hd2dMeshBatch
extends RefCounted

## 各类基本几何体决定顶点的字段（顺序即键里的顺序）。新用到别的 PrimitiveMesh 子类要在这里登记。
const KEY_FIELDS: Dictionary = {
	"BoxMesh": [&"size", &"subdivide_width", &"subdivide_height", &"subdivide_depth"],
	"PrismMesh":
	[&"left_to_right", &"size", &"subdivide_width", &"subdivide_height", &"subdivide_depth"],
	"PlaneMesh":
	[&"size", &"subdivide_width", &"subdivide_depth", &"center_offset", &"orientation"],
	"QuadMesh": [&"size", &"subdivide_width", &"subdivide_depth", &"center_offset", &"orientation"],
	"CylinderMesh":
	[
		&"top_radius",
		&"bottom_radius",
		&"height",
		&"radial_segments",
		&"rings",
		&"cap_top",
		&"cap_bottom"
	],
	"SphereMesh": [&"radius", &"height", &"radial_segments", &"rings", &"is_hemisphere"],
	"CapsuleMesh": [&"radius", &"height", &"radial_segments", &"rings"],
	"TorusMesh": [&"inner_radius", &"outer_radius", &"rings", &"ring_segments"],
}

## 形状键 → 顶点数组（Mesh.ARRAY_MAX 长的数组）。
static var _shapes: Dictionary = {}
static var _lock: Mutex = Mutex.new()
## 线程里没缓存的形状：形状键 → 该形状（主线程 finish_on_main 补读）。
static var _wanted: Dictionary = {}
## 待主线程补拼的合批：[Hd2dMeshBatch, ArrayMesh]。
static var _fixups: Array[Array] = []
## 已记过诊断的不认识的几何体类名。
static var _unkeyed_kinds: Dictionary = {}
## 不认识的几何体在线程里待补读时的临时键序号（不进形状缓存）。
static var _unkeyed_serial: int = 0
## 线程里缺形状、没拼进去的块：[形状, 变换]。
var _deferred: Array[Array] = []
var _vertices: PackedVector3Array = PackedVector3Array()
var _normals: PackedVector3Array = PackedVector3Array()
var _uvs: PackedVector2Array = PackedVector2Array()
var _indices: PackedInt32Array = PackedInt32Array()


## 基本几何体的顶点数组（缓存）。
static func arrays_of(mesh: PrimitiveMesh) -> Array:
	var key: String = _shape_key(mesh)
	if not key.is_empty():
		_lock.lock()
		var known: Array = _shapes.get(key, [])
		_lock.unlock()
		if not known.is_empty():
			return known
	if not WorkerSyncGuard.allow("mesh_batch.arrays"):
		_lock.lock()
		if key.is_empty():  # 不认识的类：临时键只用于主线程补读，不进形状缓存
			_unkeyed_serial += 1
			key = "unkeyed:%d" % _unkeyed_serial
		_wanted[key] = mesh
		_lock.unlock()
		return []
	var fresh: Array = mesh.get_mesh_arrays()
	if not key.is_empty():
		_lock.lock()
		_shapes[key] = fresh
		_lock.unlock()
	return fresh


## 按实际顶点取的包围盒（半球 is_hemisphere 的 get_aabb() 仍是整球）。
static func bounds_of(mesh: PrimitiveMesh) -> AABB:
	var arrays: Array = arrays_of(mesh)
	if arrays.is_empty():
		return mesh.get_aabb()  # RC-409 兜底：线程里没缓存，先用引擎包围盒（只有半球偏大）。
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var box: AABB = AABB(points[0], Vector3.ZERO)
	for point: Vector3 in points:
		box = box.expand(point)
	return box


func is_empty() -> bool:
	return _vertices.is_empty() and _deferred.is_empty()


func append(mesh: PrimitiveMesh, place: Transform3D) -> void:
	var arrays: Array = arrays_of(mesh)
	if arrays.is_empty():
		_deferred.append([mesh, place])
		return
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = (
		arrays[Mesh.ARRAY_TEX_UV] if arrays[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
	)
	var base: int = _vertices.size()
	for index: int in points.size():
		_vertices.append(place * points[index])
		_normals.append((place.basis * normals[index]).normalized())
		_uvs.append(uvs[index] if index < uvs.size() else Vector2.ZERO)
	var raw: Variant = arrays[Mesh.ARRAY_INDEX]
	if raw is PackedInt32Array:
		var indices: PackedInt32Array = raw
		for index: int in indices:
			_indices.append(base + index)
	else:
		for index: int in points.size():
			_indices.append(base + index)


## 调试构建里查拼好的数组（Hd2dMeshCheck.arrays_ok）；不通过时调用方应丢掉这块网格。
func check(label: String) -> bool:
	return Hd2dMeshCheck.arrays_ok(_vertices, _normals, _uvs, _indices, label)


func commit() -> ArrayMesh:
	var mesh: ArrayMesh = ArrayMesh.new()
	if not _vertices.is_empty():
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _arrays())
	if not _deferred.is_empty():
		_lock.lock()
		_fixups.append([self, mesh])
		_lock.unlock()
	return mesh


## 主线程上把形状清单里还没缓存的形状读好（派出城市搭建任务前调；读过的全进程共用）。返回新读的个数。
static func warm_listed(keys: Array[String]) -> int:
	var made: int = 0
	for key: String in keys:
		_lock.lock()
		var known: bool = _shapes.has(key)
		_lock.unlock()
		if known:
			continue
		var mesh: PrimitiveMesh = shape_from_key(key)
		if mesh != null and _shape_key(mesh) == key:
			arrays_of(mesh)
			made += 1
			LoadingPulse.beat()  # 首次进港约 0.45 秒：载入底板的罗盘照转（隔够间隔才画）
	return made


## 收下烤好的形状顶点数组（Hd2dPrewarmBake 包，RC-480）：已缓存的不覆盖。返回新收下的个数。
static func adopt_shapes(shapes: Dictionary) -> int:
	var adopted: int = 0
	_lock.lock()
	for key: Variant in shapes:
		if not _shapes.has(key):
			_shapes[key] = shapes[key]
			adopted += 1
	_lock.unlock()
	return adopted


## 主线程补做（城市搭建任务交回后调）：补读线程里缺的形状，把没拼进去的块补拼进原来的网格。返回补拼的合批数。
static func finish_on_main() -> int:
	_lock.lock()
	var wanted: Array = _wanted.values()
	_wanted.clear()
	var fixups: Array[Array] = _fixups.duplicate()
	_fixups.clear()
	_lock.unlock()
	for mesh: Variant in wanted:
		var shape: PrimitiveMesh = mesh
		arrays_of(shape)
	for fixup: Array in fixups:
		var batch: Hd2dMeshBatch = fixup[0]
		var target: ArrayMesh = fixup[1]
		var pending: Array[Array] = batch._deferred.duplicate()
		batch._deferred.clear()
		for piece: Array in pending:
			var shape: PrimitiveMesh = piece[0]
			var place: Transform3D = piece[1]
			batch.append(shape, place)
		target.clear_surfaces()
		if not batch._vertices.is_empty():
			target.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, batch._arrays())
	return fixups.size()


func _arrays() -> Array:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vertices
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_TEX_UV] = _uvs
	arrays[Mesh.ARRAY_INDEX] = _indices
	return arrays


## 形状键还原成几何体（类名加字段，见 _shape_key）；类名不是 PrimitiveMesh 或属性读不出时为 null。
static func shape_from_key(key: String) -> PrimitiveMesh:
	var parts: PackedStringArray = key.split("|")
	if parts.is_empty() or not ClassDB.is_parent_class(parts[0], "PrimitiveMesh"):
		return null
	var made: Variant = ClassDB.instantiate(parts[0])
	if not made is PrimitiveMesh:
		return null
	var mesh: PrimitiveMesh = made
	for index: int in range(1, parts.size()):
		var split: int = parts[index].find("=")
		if split <= 0:
			return null
		mesh.set(parts[index].substr(0, split), str_to_var(parts[index].substr(split + 1)))
	return mesh


## 清空形状缓存（用例核对清单是否齐全时用：从空缓存起只按清单预读）。
static func forget_shapes() -> void:
	_lock.lock()
	_shapes.clear()
	_wanted.clear()
	_fixups.clear()
	_lock.unlock()


## 已缓存的形状键（清单工具用）。
static func cached_keys() -> Array[String]:
	_lock.lock()
	var keys: Array[String] = []
	for key: Variant in _shapes.keys():
		keys.append(str(key))
	_lock.unlock()
	keys.sort()
	return keys


## 形状键：类名加该类决定顶点的字段（尺寸、段数、半球等，见 KEY_FIELDS）。
## 共有字段（翻面、第二套 UV）只在不是默认值时追加。不认识的类、挂了脚本的几何体返回空串（不进缓存，记诊断）。
## 只读已知字段，不枚举属性列表、不用 var_to_str（页堆实测：旧版逐属性 get_property_list + var_to_str 的那段调用里
## 命中过一次堆损坏）；也不碰渲染服务器。
static func _shape_key(mesh: PrimitiveMesh) -> String:
	var kind: String = mesh.get_class()
	if not KEY_FIELDS.has(kind) or mesh.get_script() != null:
		_note_unkeyed(kind)
		return ""
	var parts: PackedStringArray = [kind]
	for field: StringName in KEY_FIELDS[kind]:
		parts.append("%s=%s" % [field, _text(mesh.get(field))])
	if mesh.flip_faces:
		parts.append("flip_faces=true")
	if mesh.add_uv2:
		parts.append("add_uv2=true")
		parts.append("uv2_padding=%s" % _text(mesh.uv2_padding))
	return "|".join(parts)


## 键里的值：与 str_to_var 互通（shape_from_key 还原用）。浮点按精确的最短表示写（无损，不同值不会撞键）。
static func _text(value: Variant) -> String:
	if value is Vector3:
		var v3: Vector3 = value
		return "Vector3(%s, %s, %s)" % [_number(v3.x), _number(v3.y), _number(v3.z)]
	if value is Vector2:
		var v2: Vector2 = value
		return "Vector2(%s, %s)" % [_number(v2.x), _number(v2.y)]
	if value is float:
		var number: float = value
		return _number(number)
	return str(value)


static func _number(value: float) -> String:
	var text: String = String.num_scientific(value)
	if text.contains(".") or text.contains("e") or text.contains("n"):
		return text
	return text + ".0"


static func _note_unkeyed(kind: String) -> void:
	_lock.lock()
	var first: bool = not _unkeyed_kinds.has(kind)
	_unkeyed_kinds[kind] = true
	_lock.unlock()
	if first:
		Diagnostics.warn(&"mesh_batch.unkeyed_shape", {"class": kind})
