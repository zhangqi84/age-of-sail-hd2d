# 验收：无（缺陷修复：程序几何体形状键改为按类只读已知字段，不再逐属性 get_property_list + var_to_str）
# 出处：线 8 页堆作业 l8-heap-ph2（84 次崩 3 次）。页堆在 test_props_keep_clear_of_trunks 里拦到一次释放时堆块已坏，
# GDScript 现场在 Hd2dMeshBatch._shape_key 的逐属性取值拼键。新键只读 KEY_FIELDS 里的字段。
# 本文件核对：预热清单的键都能还原且与旧版逐属性键一一对应、无碰撞；字段表与引擎存储属性对得上；
# 共有字段非默认时键会变；不认识的类不进缓存、记诊断。
extends GutTest

## 旧键里与顶点无关、恒为默认值而从新键里去掉的共有属性。
const DROPPED: Array[String] = [
	"resource_local_to_scene",
	"resource_name",
	"lightmap_size_hint",
	"material",
	"custom_aabb",
	"flip_faces",
	"add_uv2",
	"uv2_padding",
	"script",
]


func after_each() -> void:
	Diagnostics.clear()


## 旧版形状键（逐属性取存储属性拼键），只在用例里留作对照。
func _legacy_key(mesh: PrimitiveMesh) -> String:
	var parts: PackedStringArray = [mesh.get_class()]
	for property: Dictionary in mesh.get_property_list():
		var usage: int = property["usage"]
		var name: String = property["name"]
		if usage & PROPERTY_USAGE_STORAGE and name != "resource_name":
			parts.append("%s=%s" % [name, var_to_str(mesh.get(name))])
	return "|".join(parts)


func _prewarm_shapes() -> Array:
	var text: String = FileAccess.get_file_as_string("res://content/hd2d/city_prewarm.json")
	var parsed: Variant = JSON.parse_string(text)
	assert_true(parsed is Dictionary, "预热清单可读")
	if not parsed is Dictionary:
		return []
	var document: Dictionary = parsed
	var shapes: Array = document["shapes"]
	return shapes


## 预热清单的每个键：能还原成几何体、再算键不变；新键、旧键在这组形状上都无重复（新旧一一对应）。
func test_prewarm_keys_round_trip_and_map_one_to_one_to_legacy() -> void:
	var shapes: Array = _prewarm_shapes()
	assert_gt(shapes.size(), 800, "清单有全部形状")
	var fresh: Dictionary = {}
	var legacy: Dictionary = {}
	for value: Variant in shapes:
		var key: String = value
		var mesh: PrimitiveMesh = Hd2dMeshBatch.shape_from_key(key)
		assert_not_null(mesh, "能还原：" + key)
		if mesh == null:
			continue
		assert_eq(Hd2dMeshBatch._shape_key(mesh), key, "还原后键不变")
		fresh[Hd2dMeshBatch._shape_key(mesh)] = true
		legacy[_legacy_key(mesh)] = true
	assert_eq(fresh.size(), shapes.size(), "新键无重复")
	assert_eq(legacy.size(), shapes.size(), "对应的旧键也无重复（旧键不同的形状新键也不同）")


## 字段表覆盖引擎每个类的全部存储属性（去掉与顶点无关、单独处理的共有属性）；引擎升级加了字段会在这里报。
func test_key_fields_match_engine_storage_properties() -> void:
	for kind: String in Hd2dMeshBatch.KEY_FIELDS:
		var mesh: PrimitiveMesh = ClassDB.instantiate(kind)
		var stored: Array[String] = []
		for property: Dictionary in mesh.get_property_list():
			var usage: int = property["usage"]
			var name: String = property["name"]
			if usage & PROPERTY_USAGE_STORAGE and not DROPPED.has(name):
				stored.append(name)
		var listed: Array[String] = []
		for field: StringName in Hd2dMeshBatch.KEY_FIELDS[kind]:
			listed.append(String(field))
		assert_eq(listed, stored, kind + " 的字段表与存储属性一致（含顺序）")


## 共有字段不是默认值时键要变（这些字段会改顶点：翻面、第二套 UV），不许和默认的撞键。
func test_non_default_common_fields_change_key() -> void:
	var plain: BoxMesh = BoxMesh.new()
	var flipped: BoxMesh = BoxMesh.new()
	flipped.flip_faces = true
	var uv2: BoxMesh = BoxMesh.new()
	uv2.add_uv2 = true
	var padded: BoxMesh = BoxMesh.new()
	padded.add_uv2 = true
	padded.uv2_padding = 4.0
	var keys: Dictionary = {}
	for mesh: BoxMesh in [plain, flipped, uv2, padded]:
		keys[Hd2dMeshBatch._shape_key(mesh)] = true
	assert_eq(keys.size(), 4, "四种各自成键")
	var back: PrimitiveMesh = Hd2dMeshBatch.shape_from_key(Hd2dMeshBatch._shape_key(padded))
	assert_true(back.add_uv2 and is_equal_approx(back.uv2_padding, 4.0), "非默认共有字段能还原")


## 不认识的类（字段表外）：键为空、不进形状缓存、记一次诊断；顶点照常读出。
func test_unknown_class_is_not_cached_and_noted() -> void:
	Hd2dMeshBatch._unkeyed_kinds.erase("TubeTrailMesh")
	var trail: TubeTrailMesh = TubeTrailMesh.new()
	assert_eq(Hd2dMeshBatch._shape_key(trail), "", "不认识的类不给键")
	var before: Array[String] = Hd2dMeshBatch.cached_keys()
	var arrays: Array = Hd2dMeshBatch.arrays_of(trail)
	assert_false(arrays.is_empty(), "顶点照常读出")
	assert_eq(Hd2dMeshBatch.cached_keys(), before, "不进形状缓存")
	var noted: bool = false
	for entry: Dictionary in Diagnostics.history():
		if entry["code"] == &"mesh_batch.unkeyed_shape":
			noted = true
	assert_true(noted, "记了诊断")
