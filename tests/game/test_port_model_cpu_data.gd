# 验收：无（缺陷修复：RC-409 延伸／RC-480 同类，进港预热拆面、调色改用 GLB 生成时留下的 CPU 数据，不再向显卡读回）
# 出处：RC-480 盘点：进港主线程预热的模型拆面（surface_get_arrays）每港最多 26 次、调色（get_image）每港最多 16 次，
# 每次读回都要等全部在途帧做完。本文件核对：解析器从 GLB 生成的多面网格挂着各面数组、贴图记着原始编码在 GLB 文件里的位置，
# 与网格、贴图本身对得上；全部港口进港预热（拆面、调色）一次都不退回读回。
extends GutTest


func after_each() -> void:
	ModelCpuData.readbacks = 0
	Hd2dCityModelPrep.clear()


func _data() -> String:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty() or not PackFiles.dir_exists(directory.path_join("maps/city")):
		return ""
	return directory


## 预热清单里全部模型（各港用到的），去重。
func _listed_models() -> Array[String]:
	var models: Dictionary = Hd2dSceneDesc.section(
		Hd2dSceneDesc.new().read("city_prewarm.json"), "models"
	)
	var ids: Array[String] = []
	for key: Variant in models:
		var raw: Variant = models[key]
		for id: Variant in raw if raw is Array else []:
			if not ids.has(str(id)):
				ids.append(str(id))
	return ids


func _meshes(node: Node, out: Array[Mesh]) -> void:
	var instance: MeshInstance3D = node as MeshInstance3D
	if instance != null and instance.mesh != null and not out.has(instance.mesh):
		out.append(instance.mesh)
	for child: Node in node.get_children():
		_meshes(child, out)


func test_generated_models_carry_surface_arrays_and_encoded_images() -> void:
	var art: ArtResolver = ArtResolver.new("user://missing-data")
	var multi: int = 0
	var textures: int = 0
	for id: String in _listed_models():
		var scene: PackedScene = art.resolve_model(StringName(id), &"hd2d")
		if scene == null:
			continue
		var root: Node = scene.instantiate()
		var meshes: Array[Mesh] = []
		_meshes(root, meshes)
		for mesh: Mesh in meshes:
			for surface: int in mesh.get_surface_count():
				var material: BaseMaterial3D = mesh.surface_get_material(surface) as BaseMaterial3D
				if material != null and material.albedo_texture != null:
					var texture: Texture2D = material.albedo_texture
					assert_true(texture.has_meta(ModelCpuData.ENCODED), "%s 的贴图记着在 GLB 里的位置" % id)
					var image: Image = ModelCpuData.image_of(texture)
					assert_not_null(image, "%s 的贴图能从原始字节解码" % id)
					if image != null:
						assert_eq(image.get_size(), Vector2i(texture.get_size()), "解码尺寸与贴图一致")
					textures += 1
			if mesh.get_surface_count() < 2:
				continue
			multi += 1
			assert_true(mesh.has_meta(ModelCpuData.SURFACES), "%s 的多面网格挂着各面数组" % id)
			for surface: int in mesh.get_surface_count():
				var arrays: Array = ModelCpuData.surface_arrays(mesh, surface)
				var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				var length: int = (mesh as ArrayMesh).surface_get_array_len(surface)
				assert_eq(points.size(), length, "%s 第 %d 面顶点数一致" % [id, surface])
		root.free()
	assert_gt(multi, 0, "清单里有多面模型")
	assert_gt(textures, 0, "清单里有带贴图的模型")
	assert_eq(ModelCpuData.readbacks, 0, "取数一次都没退回读回")


func test_all_ports_warm_houses_without_read_back() -> void:
	var directory: String = _data()
	if directory.is_empty():
		pending("真实城市地图须设置 NEWKOUKAI2_DATA；缺数据不计为通过")
		return
	ModelCpuData.readbacks = 0
	var prepared: Vector2i = Vector2i.ZERO
	for file: String in PackFiles.files_at(directory.path_join("maps/city")):
		if not file.ends_with(".json") or not file.get_basename().is_valid_int():
			continue
		var id: int = file.get_basename().to_int()
		var art: ArtResolver = ArtResolver.new("user://missing-data")
		Hd2dCityModelPrep.clear()
		var geometry: Hd2dCityGeometry = CityPortBuild.geometry(directory, id, art)
		if geometry == null:
			continue
		prepared += Hd2dCityModelPrep.counts()
		assert_eq(ModelCpuData.readbacks, 0, "港 %d 进港预热不读回" % id)
		ModelCpuData.readbacks = 0
	gut.p("全港预热拆面 %d 次、调色 %d 次，均未读回" % [prepared.x, prepared.y])
	assert_gt(prepared.x, 0, "有拆面")
	assert_gt(prepared.y, 0, "有调色")
	Hd2dCityHouseModels.forget_primed()
