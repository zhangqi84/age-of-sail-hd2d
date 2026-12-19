# 验收：无（缺陷修复：RC-409 延伸／RC-480 同类，进港预热拆面、调色改用 GLB 生成时留下的 CPU 数据，不再向显卡读回）
# 出处：RC-480 盘点：进港主线程预热的模型拆面（surface_get_arrays）每港最多 26 次、调色（get_image）每港最多 16 次，
# 每次读回都要等全部在途帧做完。本文件核对：解析器从 GLB 生成的多面网格挂着各面数组、贴图记着原始编码在 GLB 文件里的位置，
# 与网格、贴图本身对得上；全部港口进港预热（拆面、调色）一次都不退回读回。
extends GutTest


func before_each() -> void:
	ModelCpuData.readbacks = 0


func after_each() -> void:
	ModelCpuData.readbacks = 0
	WorkerSyncGuard.as_worker = false
	WorkerSyncGuard.assert_in_debug = true
	WorkerSyncGuard.reset()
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
	var street_single: int = 0
	var textures: int = 0
	var split_checked: bool = false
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
				if id.contains(":city:") and not id.contains(":districts:"):
					street_single += 1
					assert_true(mesh.has_meta(ModelCpuData.SURFACES), "%s 的单面街屋网格挂着 CPU 数组" % id)
					var single_arrays: Array = ModelCpuData.surface_arrays(mesh, 0)
					var single_points: PackedVector3Array = single_arrays[Mesh.ARRAY_VERTEX]
					assert_eq(
						single_points.size(),
						(mesh as ArrayMesh).surface_get_array_len(0),
						"%s 单面顶点数一致" % id
					)
				continue
			multi += 1
			assert_true(mesh.has_meta(ModelCpuData.SURFACES), "%s 的多面网格挂着各面数组" % id)
			for surface: int in mesh.get_surface_count():
				var arrays: Array = ModelCpuData.surface_arrays(mesh, surface)
				var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				var length: int = (mesh as ArrayMesh).surface_get_array_len(surface)
				assert_eq(points.size(), length, "%s 第 %d 面顶点数一致" % [id, surface])
		if not split_checked and multi > 0:
			Hd2dCityModelPrep.clear()
			Hd2dCityModelPrep.prepare(scene, Vector4(1.0, 1.0, 1.0, 0.0))
			assert_gt(Hd2dCityModelPrep.counts().x, 0, "多面底图样本预热会执行拆面且不读回")
			split_checked = true
		root.free()
	assert_gt(multi, 0, "清单里有多面模型")
	assert_gt(street_single, 0, "清单里有单面街屋模型且均带 CPU 数组")
	assert_true(split_checked, "已验证多面模型拆面路径")
	assert_gt(textures, 0, "清单里有带贴图的模型")
	assert_eq(ModelCpuData.readbacks, 0, "取数一次都没退回读回")


## 后台线程撞上未挂载 CPU 数据的裸网格/裸贴图时，经 WorkerSyncGuard 拦截且不向显卡读回或越界崩溃。
func test_worker_missing_cpu_data_is_blocked_by_sync_guard() -> void:
	WorkerSyncGuard.reset()
	WorkerSyncGuard.assert_in_debug = false
	WorkerSyncGuard.as_worker = true
	var bare_mesh: ArrayMesh = ArrayMesh.new()
	var img: Image = Image.create(2, 2, false, Image.FORMAT_RGBA8)
	var bare_tex: ImageTexture = ImageTexture.create_from_image(img)
	assert_eq(ModelCpuData.surface_arrays(bare_mesh, 0), [])
	assert_null(ModelCpuData.image_of(bare_tex))
	WorkerSyncGuard.as_worker = false
	assert_eq(ModelCpuData.readbacks, 0, "后台守卫拦截不计主线程读回")
	var hits: Dictionary = WorkerSyncGuard.hits()
	var mesh_hits: int = hits.get("Mesh.surface_get_arrays", 0)
	var image_hits: int = hits.get("Texture2D.get_image", 0)
	assert_eq(mesh_hits, 1)
	assert_eq(image_hits, 1)


func test_all_ports_warm_houses_without_read_back() -> void:
	var directory: String = _data()
	if directory.is_empty():
		pending("真实城市地图须设置 NEWKOUKAI2_DATA；缺数据不计为通过")
		return
	# 与 RC-409 的全港用例一样从空缓存预热，避免前序缺形状用例清空缓存后仍留着已预热标记。
	Hd2dMeshBatch.forget_shapes()
	Hd2dCityBuildJob._shapes_warmed = false
	ModelCpuData.readbacks = 0
	WorkerSyncGuard.assert_in_debug = false
	var prepared: Vector2i = Vector2i.ZERO
	var ports: int = 0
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
		WorkerSyncGuard.reset()
		WorkerSyncGuard.as_worker = true
		var root: Node3D = geometry.build()
		WorkerSyncGuard.as_worker = false
		assert_eq(ModelCpuData.readbacks, 0, "港 %d 整城搭建不读回" % id)
		assert_eq(WorkerSyncGuard.hits(), {}, "港 %d 整城搭建不触发同步守卫" % id)
		root.free()
		ModelCpuData.readbacks = 0
		ports += 1
	gut.p("全港 %d 座预热拆面 %d 次、调色 %d 次，预热与整城搭建均未读回" % [ports, prepared.x, prepared.y])
	assert_gt(ports, 90, "全部港口都核对")
	assert_gt(prepared.y, 0, "有调色")
	Hd2dCityHouseModels.forget_primed()
