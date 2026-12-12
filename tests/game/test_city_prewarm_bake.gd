# 验收：无（缺陷修复：RC-480 启动预热改读离线烤制的形状顶点包，不再逐个向显卡读回）
# 出处：RC27 控制台启动 20 次 2 次连续 20～29 秒无响应，两份转储主线程都停在 get_mesh_arrays 的显卡读回等待里。
# 本文件核对：入库的烤制包与当前预热清单的 shapes 部分一致（新增或改了形状、换了引擎版本时这里红，提醒重跑
# tools/hd2d/city_prewarm.gd 或 tools/hd2d/city_prewarm_bake.gd；只改 models 列表不红——包里只有形状，
# #1832 补 98、99 两港 models 列表曾让按整份清单核的旧口径误判过期）；包里的顶点与现场生成的一致；
# 形状键、包本身任一不符时整包不用；收包后预热不再读回。
extends GutTest

## 包里顶点与现场生成的允许的最大分量偏差（米或单位法线分量）。
const TOLERANCE: float = 1e-5


func after_each() -> void:
	Hd2dMeshBatch.forget_shapes()


func _reason(data: PackedByteArray, keys: Array[String]) -> String:
	return str(Hd2dPrewarmBake.unpack(data, keys).get("reason", ""))


func _list() -> String:
	return FileAccess.get_file_as_string(Hd2dPrewarmBake.LIST)


func test_committed_pack_matches_current_prewarm_list() -> void:
	var loaded: Dictionary = Hd2dPrewarmBake.load_current()
	assert_true(
		loaded.has("shapes"),
		"烤制包与预热清单不符（%s），请重跑 tools/hd2d/city_prewarm_bake.gd" % loaded.get("reason", "")
	)
	var keys: Array[String] = Hd2dPrewarmBake.listed_keys(_list())
	assert_gt(keys.size(), 800, "清单有全部形状")
	if loaded.has("shapes"):
		var shapes: Dictionary = loaded["shapes"]
		assert_eq(shapes.size(), keys.size(), "包里形状数与清单一致")


## 包在一台机器上烤（入库的这份是 macOS 无头烤的，以它为准）；别的平台现场生成的圆柱、球等含三角函数的顶点
## 可能差几个末位：服务器 Windows 实测 157 个形状不逐位相等，最大分量偏差 4.6e-20，远小于一个像素，画面无差别。
## 所以结构（数组种类、长度、索引）须完全一致，浮点分量偏差不超过 TOLERANCE。
func test_baked_arrays_match_freshly_generated_ones() -> void:
	var loaded: Dictionary = Hd2dPrewarmBake.load_current()
	if not loaded.has("shapes"):
		fail_test("烤制包不可用：" + str(loaded.get("reason", "")))
		return
	var shapes: Dictionary = loaded["shapes"]
	var differing: Array[String] = []
	var worst: float = 0.0
	var inexact: int = 0
	for key: Variant in shapes:
		var mesh: PrimitiveMesh = Hd2dMeshBatch.shape_from_key(str(key))
		var baked: Array = shapes[key]
		var live: Array = mesh.get_mesh_arrays() if mesh != null else []
		if live == baked:
			continue
		inexact += 1
		var gap: float = _gap(baked, live)
		worst = maxf(worst, gap)
		if gap > TOLERANCE:
			differing.append(str(key))
	gut.p("不逐位相等的形状 %d 个，最大分量偏差 %s" % [inexact, String.num_scientific(worst)])
	assert_eq(differing, [] as Array[String], "包里顶点与现场生成的在容差内一致")


## 两份顶点数组的最大分量偏差；结构不同（种类、长度、整数数组）时为无穷大。
func _gap(baked: Array, live: Array) -> float:
	if baked.size() != live.size():
		return INF
	var worst: float = 0.0
	for index: int in baked.size():
		if baked[index] == live[index]:
			continue
		var a: PackedFloat32Array = _floats(baked[index])
		var b: PackedFloat32Array = _floats(live[index])
		if typeof(baked[index]) != typeof(live[index]) or a.is_empty() or a.size() != b.size():
			return INF
		for i: int in a.size():
			worst = maxf(worst, absf(a[i] - b[i]))
	return worst


## 浮点类顶点数组摊平成浮点序列；其他（整数索引等）为空。
func _floats(value: Variant) -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array()
	if value is PackedVector3Array:
		var points: PackedVector3Array = value
		for point: Vector3 in points:
			out.append(point.x)
			out.append(point.y)
			out.append(point.z)
	elif value is PackedVector2Array:
		var uvs: PackedVector2Array = value
		for uv: Vector2 in uvs:
			out.append(uv.x)
			out.append(uv.y)
	elif value is PackedFloat32Array:
		out = value
	return out


func test_pack_is_rejected_when_shapes_or_bytes_differ() -> void:
	var keys: Array[String] = Hd2dPrewarmBake.listed_keys(_list())
	var data: PackedByteArray = PackFiles.read_bytes(Hd2dPrewarmBake.PATH)
	assert_true(Hd2dPrewarmBake.unpack(data, keys).has("shapes"), "原样可用")
	assert_eq(_reason(PackedByteArray(), keys), "missing")
	var more: Array[String] = keys.duplicate()
	more.append(
		"BoxMesh|size=Vector3(9.0, 9.0, 9.0)|subdivide_width=0|subdivide_height=0|subdivide_depth=0"
	)
	assert_eq(_reason(data, more), "shapes_sha256", "多一个形状")
	assert_eq(_reason(data, keys.slice(1)), "shapes_sha256", "少一个形状")
	var broken: PackedByteArray = data.duplicate()
	broken[0] = 0
	assert_eq(_reason(broken, keys), "magic")


## 只改 models 列表（各港预解析的模型）：形状没变，包照用。
func test_models_list_change_keeps_pack() -> void:
	var parsed: Variant = JSON.parse_string(_list())
	var document: Dictionary = parsed if parsed is Dictionary else {}
	var models: Dictionary = document.get("models", {})
	models["999"] = ["hd2d:city:test:model:extra"]
	document["models"] = models
	var changed: String = JSON.stringify(document, "  ", false)
	assert_ne(changed.sha256_text(), _list().sha256_text(), "清单原文确实变了")
	var data: PackedByteArray = PackFiles.read_bytes(Hd2dPrewarmBake.PATH)
	var keys: Array[String] = Hd2dPrewarmBake.listed_keys(changed)
	assert_true(Hd2dPrewarmBake.unpack(data, keys).has("shapes"), "models 列表变了包仍可用")


## 改一个形状参数：形状键变了，包判过期。
func test_shape_parameter_change_rejects_pack() -> void:
	var keys: Array[String] = Hd2dPrewarmBake.listed_keys(_list())
	var index: int = -1
	for at: int in keys.size():
		if keys[at].begins_with("BoxMesh|"):
			index = at
			break
	assert_gt(index, -1, "清单里有方块")
	var mesh: PrimitiveMesh = Hd2dMeshBatch.shape_from_key(keys[index])
	var box: BoxMesh = mesh as BoxMesh
	box.size = box.size * 2.0
	var changed: Array[String] = keys.duplicate()
	changed[index] = Hd2dMeshBatch._shape_key(box)
	var data: PackedByteArray = PackFiles.read_bytes(Hd2dPrewarmBake.PATH)
	assert_eq(_reason(data, changed), "shapes_sha256", "形状参数变了判过期")


func test_adopted_pack_leaves_nothing_to_read_back() -> void:
	var loaded: Dictionary = Hd2dPrewarmBake.load_current()
	if not loaded.has("shapes"):
		fail_test("烤制包不可用：" + str(loaded.get("reason", "")))
		return
	Hd2dMeshBatch.forget_shapes()
	var shapes: Dictionary = loaded["shapes"]
	assert_eq(Hd2dMeshBatch.adopt_shapes(shapes), shapes.size(), "全部收下")
	var keys: Array[String] = Hd2dPrewarmBake.listed_keys(_list())
	assert_eq(Hd2dMeshBatch.warm_listed(keys), 0, "收包后预热不再读回")
