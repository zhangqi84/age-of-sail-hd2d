# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：docs/art/prop-models.md（主导 2026-10-26 转用户要求：城市道具公告板全部改低模 3D）。
# 里斯本的道具在 Props 下只留定位节点，网格按分块与材质合批进 PropModels；低档段数少、三角面少；
# 还没有低模的地域道具照旧是公告板。
extends GutTest


func _lisbon() -> CityMapDef:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	var path: String = directory.path_join("maps/city/000.json")
	if directory.is_empty() or not PackFiles.exists(path):
		pending("真实城市地图须设置 NEWKOUKAI2_DATA；缺数据不计为通过")
		return null
	var parsed: Variant = JSON.parse_string(PackFiles.read_text(path))
	var row: Dictionary = parsed if parsed is Dictionary else {}
	return CityMapDef.from_dict(row)


func _build(map: CityMapDef, detail: int) -> Hd2dCityGeometry:
	var reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
	var geometry: Hd2dCityGeometry = Hd2dCityGeometry.new(
		map, reader.tileset(0), 1.0, ArtResolver.new(), &"south_europe"
	)
	geometry.prop_rules = reader.city_props()
	geometry.detail = detail
	return geometry


## 合批里的三角面；trees 为真时只算树的部件（树皮、叶），否则只算道具。
func _triangles(models: Node, trees: bool = false) -> int:
	var total: int = 0
	for node: Node in models.get_children():
		# 树的部件材质键带 TREE_PREFIX（PropModels_{分块}_tree_{部件}）。
		var part: String = String(node.name).get_slice("_", 3) + "_"
		if (part == Hd2dCityPropModels.TREE_PREFIX) != trees:
			continue
		var instance: MeshInstance3D = node as MeshInstance3D
		var mesh: ArrayMesh = instance.mesh as ArrayMesh
		var indices: PackedInt32Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
		total += indices.size() / 3
	return total


func test_lisbon_props_are_models() -> void:
	var map: CityMapDef = _lisbon()
	if map == null:
		return
	var geometry: Hd2dCityGeometry = _build(map, 2)
	var root: Node3D = geometry.build()
	add_child_autofree(root)
	var props: Node = root.get_node("Props")
	var markers: int = 0
	for prop: Node in props.get_children():
		assert_false(prop is MeshInstance3D, "%s 不再是公告板" % prop.name)
		markers += 1
	assert_gt(markers, 40, "里斯本的道具都有低模（树干八邻不放，约 50 件）")
	var models: Node = root.get_node("PropModels")
	assert_gt(models.get_child_count(), 5)
	var parts: Dictionary = {}
	for node: Node in models.get_children():
		var instance: MeshInstance3D = node as MeshInstance3D
		assert_not_null(instance.mesh, "%s 有网格" % node.name)
		var faded: Array[ShaderMaterial] = geometry.fade_materials + geometry.tree_fade_materials
		assert_true(faded.has(instance.material_override), "%s 随主角半透明" % node.name)
		parts[String(node.name).get_slice("_", 3)] = true
	for part: String in ["wood", "iron", "stone", "rope"]:
		assert_true(parts.has(part), "有 %s 材质的合批" % part)
	var high: int = _triangles(models)
	var low_geometry: Hd2dCityGeometry = _build(map, 0)
	var low_root: Node3D = low_geometry.build()
	add_child_autofree(low_root)
	var low: int = _triangles(low_root.get_node("PropModels"))
	var trees: int = _triangles(low_root.get_node("PropModels"), true)
	var planted: int = low_geometry.tree_spots.size()
	gut.p(
		(
			"NK2_PROPS triangles high=%d low=%d markers=%d trees=%d/%d"
			% [high, low, markers, trees, planted]
		)
	)
	assert_lt(low, high, "低档段数少")
	assert_lt(low, 8000, "全城道具低档三角面（里斯本约 50 件，不含树）")
	assert_lt(trees, planted * 300, "树低档每棵不超过 300 个三角面")


func test_models_by_region() -> void:
	var map: CityMapDef = _lisbon()
	if map == null:
		return
	var reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
	var north: Hd2dCityGeometry = Hd2dCityGeometry.new(
		map, reader.tileset(0), 1.0, ArtResolver.new(), &"north_europe"
	)
	var maker: Hd2dCityPropModels = Hd2dCityPropModels.new(north)
	assert_true(maker.has("barrel"), "共用道具各区都有低模")
	assert_false(maker.has("local_1"), "北欧地域道具还没有低模，照旧公告板")
	var south: Hd2dCityPropModels = Hd2dCityPropModels.new(_build(map, 2))
	for key: String in ["local_1", "local_2", "local_3", "local_4"]:
		assert_true(south.has(key), "南欧 %s 有低模" % key)
