# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：RC-111（伊斯坦布尔复看，主导 2026-10-29）；docs/art/hd2d-city.md §1.3“港内停泊的船只复用 H3 的船只”、第 9 节分户。
# 1. 港内水面上原版画的帆船（sail、hull 格簇）换成海上船模，不再立素白帆盒；竖在岸上船台的 3 格宽船也换成
#    船头朝北的船模（RC-252，布里斯托尔码头边原来留着两块素白帆盒）。
# 1 补：被船模替换的格不铺船体木材地面贴图（船底露出木纹）。
# 2. 平顶屋把屋面俯视画在立面北边几行：按进深切排时切线挪到南沿有墙处，屋面行归户，不再压成 0.6 米的浅灰平台。
extends GutTest


func _istanbul() -> CityMapDef:
	return _city("002")


func _city(map_id: String) -> CityMapDef:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	var path: String = directory.path_join("maps/city/%s.json" % map_id)
	if directory.is_empty() or not PackFiles.exists(path):
		pending("真实城市地图须设置 NEWKOUKAI2_DATA；缺数据不计为通过")
		return null
	var parsed: Variant = JSON.parse_string(PackFiles.read_text(path))
	var row: Dictionary = parsed if parsed is Dictionary else {}
	return CityMapDef.from_dict(row)


func _geometry(map: CityMapDef, art: ArtResolver) -> Hd2dCityGeometry:
	var reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
	var geometry: Hd2dCityGeometry = Hd2dCityGeometry.new(
		map, reader.tileset(map.tileset_id), 1.0, art, &"ottoman"
	)
	geometry.door_decals = Hd2dCityView.door_decals(
		map, Hd2dCitySigns.new(reader.city_signs(), art)
	)
	geometry.prop_rules = reader.city_props()
	return geometry


func test_harbor_ships_become_sea_models() -> void:
	var map: CityMapDef = _istanbul()
	if map == null:
		return
	var art: ArtResolver = ArtResolver.new()
	if art.resolve_model(Hd2dSeaShip.model_id(15), &"hd2d") == null:
		pending("缺海上船模：港内船保留盒体")
		return
	var geometry: Hd2dCityGeometry = _geometry(map, art)
	var root: Node3D = geometry.build()
	add_child_autofree(root)
	assert_eq(geometry.category(Vector2i(45, 82)), "sail", "旅馆南边水里是原版画的帆")
	assert_eq(geometry.height(Vector2i(45, 82)), 0.0, "帆格不再立盒体")
	assert_eq(geometry.height(Vector2i(45, 85)), 0.0, "船体格不再立盒体")
	assert_gt(geometry.height(Vector2i(68, 71)), 0.0, "岸上 3 格宽的船不换，照旧立盒体")
	var ships: Array[Node] = root.find_children("MooredShip_*", "Node3D", true, false)
	assert_eq(ships.size(), 3, "伊斯坦布尔港内三艘船")
	for node: Node in ships:
		var ship: Node3D = node as Node3D
		assert_almost_eq(ship.scale.x, 6.0, 0.001, "船长取簇宽 6 格")
		assert_almost_eq(ship.rotation.y, Hd2dSeaShip.yaw_for(2), 0.001, "船头朝东")
	var south: Node3D = root.find_child("MooredShip_43_81_0", true, false) as Node3D
	assert_not_null(south, "旅馆南边那艘")
	if south != null:
		assert_almost_eq(south.position, Vector3(46.0, 0.0, 85.5), Vector3.ONE * 0.001, "船身在最南一行")
	for node: Node in root.find_children("Boxes_sail*", "MultiMeshInstance3D", true, false):
		var boxes: MultiMeshInstance3D = node as MultiMeshInstance3D
		for item: int in boxes.multimesh.instance_count:
			var at: Vector3 = boxes.multimesh.get_instance_transform(item).origin
			assert_false(Rect2(43.0, 81.0, 6.0, 5.0).has_point(Vector2(at.x, at.z)), "那艘船的帆盒已去掉")
	var ground: MeshInstance3D = root.find_child("*Ground*", true, false) as MeshInstance3D
	assert_not_null(ground, "城市地面")
	if ground == null:
		return
	var material: ShaderMaterial = ground.material_override as ShaderMaterial
	if material == null:
		material = ground.get_active_material(0) as ShaderMaterial
	var layers: Texture2D = material.get_shader_parameter(&"cell_layers")
	var hull: Color = layers.get_image().get_pixelv(Vector2i(45, 85))
	assert_eq(hull.r, 0.0, "船底的格不再铺船体木材贴图，露出水色")


func test_harbor_ships_keep_boxes_without_models() -> void:
	var map: CityMapDef = _istanbul()
	if map == null:
		return
	var geometry: Hd2dCityGeometry = _geometry(map, ArtResolver.new())
	# 登记一个没有船模的船型，模拟缺图。
	var rules: Dictionary = geometry.prop_rules.duplicate(true)
	var spec: Dictionary = Hd2dSceneDesc.section(rules, "moored_ships")
	spec["ship_type"] = 250
	rules["moored_ships"] = spec
	geometry.prop_rules = rules
	var root: Node3D = geometry.build()
	add_child_autofree(root)
	assert_gt(geometry.height(Vector2i(45, 82)), 0.0, "取不到船模时帆格保留盒体作占位")
	assert_eq(root.find_children("MooredShip_*", "Node3D", true, false).size(), 0, "不立船模")


func test_flat_roof_rows_join_the_facade_house() -> void:
	var map: CityMapDef = _istanbul()
	if map == null:
		return
	var geometry: Hd2dCityGeometry = _geometry(map, ArtResolver.new("user://missing-data"))
	add_child_autofree(geometry.build())
	for cell: Vector2i in [Vector2i(41, 53), Vector2i(45, 54), Vector2i(48, 55)]:
		assert_eq(geometry.category(cell), "roof", "%s 是原版俯视画的平屋面" % cell)
		assert_true(geometry.houses.covers(cell), "%s 归户" % cell)
	var memo: Hd2dCityCellMemo = Hd2dCityCellMemo.new()
	memo.begin(map.width, map.height)
	geometry.houses.lower_leftovers(memo)
	assert_true(is_nan(memo.height(Vector2i(45, 54))), "不再压成 0.6 米的平台")


func test_depth_cut_moves_below_roof_rows() -> void:
	var map: CityMapDef = _istanbul()
	if map == null:
		return
	var geometry: Hd2dCityGeometry = _geometry(map, ArtResolver.new("user://missing-data"))
	var rect: Rect2i = Rect2i(40, 53, 10, 7)
	var inside: Dictionary = {}
	for y: int in range(rect.position.y, rect.end.y):
		for x: int in range(rect.position.x, rect.end.x):
			inside[Vector2i(x, y)] = true
	var parts: Array[Rect2i] = Hd2dCityHouseDepth.parts(geometry, rect, &"house", inside, 6)
	var expected: Array[Rect2i] = [Rect2i(40, 57, 10, 3), Rect2i(40, 53, 10, 4)]
	assert_eq(parts, expected, "切线挪到立面顶那条墙下：后排南沿有墙，两排都不超过 6 格")
	var deep: Rect2i = Rect2i(40, 50, 10, 10)
	for y: int in range(50, 53):
		for x: int in range(40, 50):
			inside[Vector2i(x, y)] = true
	assert_false(Hd2dCityHouseDepth.walled_front(geometry, Rect2i(40, 53, 10, 3), inside), "屋面排")
	assert_true(Hd2dCityHouseDepth.walled_front(geometry, Rect2i(40, 56, 10, 4), inside), "立面排")
	assert_eq(
		Hd2dCityHouseDepth.parts(geometry, deep, &"church", inside, 6),
		[deep] as Array[Rect2i],
		"教堂不切"
	)


## 本机实拍卡死回归（主导 2026-10-29）：后台搭城线程里首次加载船模 glb 把搭城卡住。视图在主线程 warm 过后，
## 工作线程里建港内船只取缓存、不再调解析器；整个任务限时 10 秒，卡住时测试超时失败而不是挂死。
func test_worker_thread_uses_warmed_ship_model() -> void:
	var map: CityMapDef = _istanbul()
	if map == null:
		return
	var art: ThreadProbeResolver = ThreadProbeResolver.new()
	if art.resolve_model(Hd2dSeaShip.model_id(15), &"hd2d") == null:
		pending("缺海上船模：港内船保留盒体")
		return
	var geometry: Hd2dCityGeometry = _geometry(map, art)
	Hd2dCityMooredShips.warm(art, geometry.prop_rules)
	art.off_main = 0
	var result: Array = []
	var task: int = WorkerThreadPool.add_task(
		func() -> void: result.append(Hd2dCityMooredShips.new(geometry).clusters.size())
	)
	var deadline: int = Time.get_ticks_msec() + 10000
	while not WorkerThreadPool.is_task_completed(task) and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	assert_true(WorkerThreadPool.is_task_completed(task), "工作线程里建港内船在 10 秒内结束")
	if not WorkerThreadPool.is_task_completed(task):
		return
	WorkerThreadPool.wait_for_task_completion(task)
	assert_eq(result, [3], "线程里同样认出三艘船")
	assert_eq(art.off_main, 0, "工作线程里没有再调解析器加载船模")


## 记下在主线程以外被调用的 resolve_model 次数。
class ThreadProbeResolver:
	extends ArtResolver
	var off_main: int = 0

	func resolve_model(id: StringName, art_set: StringName = &"hd2d") -> PackedScene:
		if OS.get_thread_caller_id() != OS.get_main_thread_id():
			off_main += 1
		return super(id, art_set)


## RC-252：布里斯托尔（30）船坞里竖着的两条船（帆格 59–61、63–65 列 40–41 行）原来立成 3 米高的素白盒子。
## RC-282（用户 2026-11-12 定方向 B）：图块组 1 的造船厂改整片船台贴图（台上画着船壳），不立带帆船模；
## 帆格并进船台，6 行、5 行的两条都用北欧长船台，帆格、船体格不再立盒体。
func test_berth_ships_become_slipways() -> void:
	var map: CityMapDef = _city("030")
	if map == null:
		return
	var reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
	var geometry: Hd2dCityGeometry = Hd2dCityGeometry.new(
		map, reader.tileset(map.tileset_id), 1.0, ArtResolver.new(), &"north_europe"
	)
	geometry.prop_rules = reader.city_props()
	if geometry.tile_prop_texture("slipway_long") == null:
		pending("缺北欧长船台贴图：船台保留盒体")
		return
	var root: Node3D = geometry.build()
	add_child_autofree(root)
	assert_eq(root.find_children("BerthShip_*", "Node3D", true, false).size(), 0, "不再立带帆船模")
	var blocks: Dictionary = {}
	for entry: Dictionary in geometry._footprint_clusters().values():
		blocks[entry["low"]] = entry
	assert_eq(blocks.size(), 2, "两条船台")
	for low: Vector2i in [Vector2i(59, 40), Vector2i(63, 41)]:
		var entry: Dictionary = blocks.get(low, {})
		var key: String = str(entry.get("key", ""))
		assert_eq(key, "slipway_long", "%s 起的船台用长船台" % low)
	for cell: Vector2i in [Vector2i(60, 40), Vector2i(64, 41), Vector2i(60, 44)]:
		assert_eq(geometry.height(cell), 0.0, "%s 不再立帆盒、船体盒" % cell)
