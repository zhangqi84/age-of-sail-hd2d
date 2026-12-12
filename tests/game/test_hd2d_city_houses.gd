# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：docs/art/hd2d-city.md 第 9 节（建筑形体：分户、坡顶、窗洞）B1 试样与 9.8 验收 1–4，第二轮按 9.11 节。
# 里斯本门 0 所在的簇（3 户）与街对面门 4 所在的簇（3 户）改为分户建筑：可走格与门格上方 2.2 米以下没有几何
# （窗扇等小部件可挑到 2.2 米以上，屋檐只在 2.8 米以上伸到街上）、门与挂牌位置不变、两次搭建逐顶点相同、
# 新网格随主角半透明；窄户约三分之一山墙朝街；两层户门顶 2.6 米。
extends GutTest

## B1 试样两簇（门 0、门 4）：B2 起里斯本默认全城接管，按簇的断言仍只看这两簇。
const TRIAL: Dictionary = {"maps": {"0": [0, 4]}}


func _lisbon() -> CityMapDef:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	var path: String = directory.path_join("maps/city/000.json")
	if directory.is_empty() or not PackFiles.exists(path):
		pending("真实城市地图须设置 NEWKOUKAI2_DATA；缺数据不计为通过")
		return null
	var parsed: Variant = JSON.parse_string(PackFiles.read_text(path))
	var row: Dictionary = parsed if parsed is Dictionary else {}
	return CityMapDef.from_dict(row)


## 按正式规则搭里斯本；changes 覆盖 houses 段的字段（变体）。
func _geometry(map: CityMapDef, changes: Dictionary = {}) -> Hd2dCityGeometry:
	var art: ArtResolver = ArtResolver.new("user://missing-data")
	var reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
	var geometry: Hd2dCityGeometry = Hd2dCityGeometry.new(
		map, reader.tileset(0), 1.0, art, &"south_europe"
	)
	geometry.door_decals = Hd2dCityView.door_decals(
		map, Hd2dCitySigns.new(reader.city_signs(), art)
	)
	var rules: Dictionary = reader.city_props().duplicate(true)
	var houses: Dictionary = Hd2dSceneDesc.section(rules, "houses")
	houses.merge(changes, true)
	rules["houses"] = houses
	geometry.prop_rules = rules
	return geometry


func _house_nodes(root: Node3D) -> Array[MeshInstance3D]:
	var found: Array[MeshInstance3D] = []
	for node: Node in root.find_children("Houses_*", "MeshInstance3D", true, false):
		found.append(node as MeshInstance3D)
	return found


func test_trial_clusters_split_by_doors() -> void:
	var map: CityMapDef = _lisbon()
	if map == null:
		return
	var geometry: Hd2dCityGeometry = _geometry(map, TRIAL)
	add_child_autofree(geometry.build())
	var spans: Array[Vector3i] = []
	for house: Hd2dCityHouses.House in geometry.houses.houses:
		spans.append(Vector3i(house.x0, house.x1, house.z0))
		assert_between(house.x1 - house.x0, 4, 8, "户宽 4–8 米")
		var low: float = 3.2 + (house.storeys - 1) * 2.4
		assert_between(house.eave, low, low + 0.41, "檐口从墙高 3.2 米起交错 0.4，每层加 2.4 米")
	spans.sort()
	var expected: Array[Vector3i] = (
		[
			Vector3i(28, 34, 52),
			Vector3i(34, 39, 52),
			Vector3i(39, 46, 52),
			Vector3i(30, 34, 40),
			Vector3i(34, 40, 40),
			Vector3i(40, 44, 40)
		]
		as Array[Vector3i]
	)
	expected.sort()
	assert_eq(spans, expected, "门 0 簇三扇门三户；门 4 簇 14 米长段：门所在一户 6 米，两侧各 4 米")
	var houses: Array[Hd2dCityHouses.House] = geometry.houses.houses
	for index: int in range(1, houses.size()):
		if houses[index].z0 == houses[index - 1].z0:
			assert_ne(houses[index].eave, houses[index - 1].eave, "同排相邻户檐口错开")
	var storeys: Dictionary = {}
	for house: Hd2dCityHouses.House in houses:
		if house.x1 - house.x0 > 5:
			assert_true(house.ridge_x, "户宽大于 5 米檐口朝街 %d" % house.x0)
		var pitch: float = rad_to_deg(atan(house.slope))
		assert_almost_eq(pitch, 20.5 if house.ridge_x else 26.6, 0.01, "坡度（9.40 按 tan 乘 0.8）")
		storeys[house.storeys] = true
		assert_eq(house.wx1, house.x1 * 1.0, "墙面齐占地边线")
	assert_eq(storeys.keys().size(), 2, "正式规则一、两层混排（Q6-B）")
	var gables: int = 0
	for house: Hd2dCityHouses.House in houses:
		if house.z0 == 40 and not house.ridge_x:
			gables += 1
	assert_gt(gables, 0, "门 4 簇两户 4 米窄户里至少一户山墙朝街")
	assert_true(geometry.houses.covers(Vector2i(41, 59)), "门 0 上半格归户")
	assert_false(geometry.houses.covers(Vector2i(41, 60)), "门格不归户")
	assert_false(geometry.houses.covers(Vector2i(13, 53)), "试样以外的簇照旧")


## B2：里斯本全城接管。L 形、拐角、阶梯形与内有天台的簇都切块分户，可接管的格覆盖九成以上；
## 原版的水池围栏（南沿全是屋面类图块）与单行的墙不当成房子。
func test_lisbon_whole_city() -> void:
	var map: CityMapDef = _lisbon()
	if map == null:
		return
	var geometry: Hd2dCityGeometry = _geometry(map)
	add_child_autofree(geometry.build())
	var members: int = 0
	var covered: int = 0
	for y: int in map.height:
		for x: int in map.width:
			var cell: Vector2i = Vector2i(x, y)
			if geometry.houses._member(cell):
				members += 1
				covered += 1 if geometry.houses.covers(cell) else 0
	# RC-457：王宫与前庭厚墙改由王宫段搭（不再分户），全城户数从 40 户以上降到 25 户左右。
	assert_gt(geometry.houses.houses.size(), 20, "全城 20 户以上")
	assert_gt(covered * 100, members * 90, "可接管的格覆盖九成以上（%d / %d）" % [covered, members])
	assert_false(geometry.houses.covers(Vector2i(86, 47)), "水池围栏不接管")
	# RC-457：前庭单行墙那一格并进王宫河面占格，不归任何户。
	assert_true(geometry.houses.castle.has(Vector2i(20, 17)), "前庭单行墙格归王宫段")
	assert_false(geometry.houses._covered.has(Vector2i(20, 17)), "单行的墙不归户")
	assert_true(geometry.houses.covers(Vector2i(30, 33)), "左侧带一列窄条的 L 形簇整列并进")
	assert_true(geometry.houses.covers(Vector2i(70, 45)), "阶梯形塔楼")
	assert_true(geometry.houses.covers(Vector2i(35, 30)), "屋顶天台补平")
	assert_false(geometry.houses.covers(Vector2i(38, 36)), "门 6 凹口不归户")
	for x: int in range(82, 88):
		assert_false(geometry.houses.covers(Vector2i(x, 64)), "造船厂院子（挨着船台）不补平 %d" % x)
	for house: Hd2dCityHouses.House in geometry.houses.houses:
		assert_gt(house.eave, 2.6, "檐口高于门楣下限 %d,%d" % [house.x0, house.z0])


## 9.12：公共建筑与立面点缀。教堂（门 10）正殿山墙朝街、带钟楼，原版钟楼格归正殿，铁十字移到尖顶；
## 宫殿（门 5 所在的簇）每块一户、两层、统一墙色；进深超过 10 格的块切成前后几排（回廊）；
## 设施门（有挂牌）门楣抬到石砌拱门顶以上；民居按户散列出彩色百叶、蓝瓷砖、阳台、店面雨棚。
func test_landmarks_and_ornaments() -> void:
	var map: CityMapDef = _lisbon()
	if map == null:
		return
	var geometry: Hd2dCityGeometry = _geometry(map)
	var root: Node3D = geometry.build()
	add_child_autofree(root)
	var kinds: Dictionary = {}
	var church: Hd2dCityHouses.House = null
	var flags: Vector4i = Vector4i.ZERO
	for house: Hd2dCityHouses.House in geometry.houses.houses:
		kinds[house.kind] = kinds.get(house.kind, 0) + 1
		if house.kind == &"church":
			church = house
		else:
			assert_lte(house.z1 - house.z0, 10, "进深不超过 10 格 %d,%d" % [house.x0, house.z0])
		if house.kind == &"palace":
			assert_eq(house.storeys, 2, "宫殿两层")
			assert_eq(house.wall_tint, Color("efdcbc"), "宫殿统一墙色")
		flags += Vector4i(
			1 if house.painted else 0,
			1 if house.azulejo else 0,
			1 if house.balcony else 0,
			1 if house.shop else 0
		)
	var churches: int = kinds.get(&"church", 0)
	var palaces: int = kinds.get(&"palace", 0)
	assert_eq(churches, 1, "里斯本一座教堂")
	# RC-457：里斯本王宫改由王宫段（河岸宫）搭，不再分户成宫殿长房。
	assert_eq(palaces, 0, "宫殿不再分户")
	assert_false(Hd2dCityCastle.rules(geometry.houses.spec).is_empty(), "里斯本有王宫段")
	assert_not_null(church)
	if church != null:
		assert_false(church.ridge_x, "教堂山墙朝街")
		assert_false(is_nan(church.tower.x), "教堂有钟楼")
		assert_true(church.cross, "原版钟楼铁十字")
		assert_true(geometry.houses.covers(Vector2i(13, 53)), "钟楼十字格归教堂")
		assert_true(geometry.houses.landmark(Vector2i(13, 58)), "教堂屋顶不放烟囱")
	assert_gt(flags.x, 0, "有彩色百叶的户")
	assert_gt(flags.y, 0, "有蓝瓷砖的户")
	assert_gt(flags.z, 0, "有阳台的户")
	assert_gt(flags.w, 0, "有店面的户")
	var names: Dictionary = {}
	for node: MeshInstance3D in _house_nodes(root):
		names[String(node.name)] = true
	for key: String in ["Houses_decal_ornament", "Houses_decal_balcony", "Houses_decal_awning"]:
		assert_true(names.has(key), key)


## 9.8 验收 1（9.11 Q7 放宽）：可走格（人物会站上的格）与门格上方 2.2 米以下没有任何顶点与三角形中心；
## 屋面（屋顶、脊瓦、檐口立边）只在 2.8 米以上伸到街上（9.40 由 3.5 压低），且确实挑出。
func test_no_geometry_over_walkable_cells() -> void:
	var map: CityMapDef = _lisbon()
	if map == null:
		return
	var geometry: Hd2dCityGeometry = _geometry(map)
	var root: Node3D = geometry.build()
	add_child_autofree(root)
	var nodes: Array[MeshInstance3D] = _house_nodes(root)
	assert_gt(nodes.size(), 5, "墙、线脚、屋顶、窗、贴花")
	assert_eq(_over_walkable(geometry, nodes, 2.2), [] as Array[String], "2.2 米以下没有几何")
	var roofs: Array[MeshInstance3D] = []
	for node: MeshInstance3D in nodes:
		if (
			String(node.name).begins_with("Houses_roof")
			or String(node.name).begins_with("Houses_ridge")
		):
			roofs.append(node)
	assert_eq(_over_walkable(geometry, roofs, 2.8), [] as Array[String], "屋檐只在 2.8 米以上")
	assert_gt(_over_walkable(geometry, roofs, INF).size(), 0, "屋檐确实伸到了街上")
	# 归户的可站格只能是被围住的空地：四邻没有不归户的可站格（从街上走不进去）。
	for house: Hd2dCityHouses.House in geometry.houses.houses:
		for x: int in range(house.x0, house.x1):
			for z: int in range(house.z0, house.z1):
				var cell: Vector2i = Vector2i(x, z)
				if not geometry.houses.covers(cell) or not geometry.stands_on(cell):
					continue
				for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
					var next: Vector2i = cell + step
					assert_false(
						geometry.stands_on(next) and not geometry.houses.covers(next),
						"归户的可站格 %s 与街相通" % cell
					)


## 挑檐（9.11.4）：檐口朝街的户正面挑出 0.5 米，山墙朝街的户收瓦边 0.1 米；门位凹口上方的屋檐也盖上。
func test_overhang_defaults() -> void:
	var map: CityMapDef = _lisbon()
	if map == null:
		return
	var geometry: Hd2dCityGeometry = _geometry(map, TRIAL)
	add_child_autofree(geometry.build())
	for house: Hd2dCityHouses.House in geometry.houses.houses:
		assert_almost_eq(house.overhang.w, 0.5 if house.ridge_x else 0.1, 0.001, "正面挑出")
		assert_eq(house.bites, [] as Array[int], "门位凹口上方的屋檐也盖上")


## 层数变体（Q6）：全两层时檐口 5.6–6 米（9.40）、门顶 2.6 米；一层两层混排时相邻户最多差一层。
func test_storey_variants() -> void:
	var map: CityMapDef = _lisbon()
	if map == null:
		return
	var geometry: Hd2dCityGeometry = _geometry(
		map, {"storey_weights": [0, 1], "maps": TRIAL["maps"]}
	)
	var root: Node3D = geometry.build()
	add_child_autofree(root)
	for house: Hd2dCityHouses.House in geometry.houses.houses:
		assert_eq(house.storeys, 2)
		assert_between(house.eave, 5.6, 6.01, "两层檐口 3.2 + 2.4 起交错 0.4（9.40）")
		assert_eq(geometry.houses.door_top_of(house), 2.6, "两层户门顶 2.6 米")
	assert_eq(
		_over_walkable(geometry, _house_nodes(root), 2.2), [] as Array[String], "两层户 2.2 米以下没有几何"
	)
	var mixed: Hd2dCityGeometry = _geometry(
		map, {"storey_weights": [1, 1, 1], "maps": TRIAL["maps"]}
	)
	add_child_autofree(mixed.build())
	var houses: Array[Hd2dCityHouses.House] = mixed.houses.houses
	for index: int in range(1, houses.size()):
		if houses[index].z0 == houses[index - 1].z0:
			assert_lte(absi(houses[index].storeys - houses[index - 1].storeys), 1, "相邻户最多差一层")


## 9.8 验收 3：同一港口两次搭建逐顶点相同。
func test_build_is_deterministic() -> void:
	var map: CityMapDef = _lisbon()
	if map == null:
		return
	var first: Dictionary = _vertices(map)
	var second: Dictionary = _vertices(map)
	assert_gt(first.size(), 0)
	assert_eq(first.keys(), second.keys())
	for key: String in first:
		var before: PackedVector3Array = first[key]
		var after: PackedVector3Array = second[key]
		assert_eq(before, after, "%s 逐顶点相同" % key)


## 9.8 验收 2、4：门贴花由户接管、挂牌挂在墙面上（墙面齐占地边线，不再退进），户的材质随主角半透明；被接管的格不再立盒体。
func test_doors_signs_and_fade() -> void:
	var map: CityMapDef = _lisbon()
	if map == null:
		return
	var geometry: Hd2dCityGeometry = _geometry(map)
	var root: Node3D = geometry.build()
	add_child_autofree(root)
	var names: Dictionary = {}
	for node: MeshInstance3D in _house_nodes(root):
		names[String(node.name)] = true
		assert_true(geometry.fade_materials.has(node.material_override), "%s 半透明" % node.name)
	for key: String in [
		"Houses_decal_door_gate",
		"Houses_decal_door_house",
		"Houses_flat",
		"Houses_decal_eave_row",
		"Houses_wall_plaster_a",
	]:
		assert_true(names.has(key), key)
	assert_almost_eq(geometry.sign_wall_front(Vector2i(41, 59)), 61.0, 0.001, "门 0 挂牌在格南沿")
	assert_almost_eq(geometry.sign_wall_front(Vector2i(36, 46)), 48.0, 0.001, "门 4 挂牌")
	# 无头运行时多实例变换读回为零，只核对总数：盒体实例数等于实心且未归户的格数。
	var instances: int = 0
	for boxes: Node in root.find_children("Boxes_*", "MultiMeshInstance3D", true, false):
		instances += (boxes as MultiMeshInstance3D).multimesh.instance_count
	var expected: int = 0
	for y: int in map.height:
		for x: int in map.width:
			var cell: Vector2i = Vector2i(x, y)
			expected += 1 if geometry.is_solid(cell) and not geometry.houses.covers(cell) else 0
	assert_eq(instances, expected, "接管的格不立盒体")
	for house: Hd2dCityHouses.House in geometry.houses.houses:
		assert_true(house.roof_key.begins_with("roof_slope_"), "B2 坡面瓦 %s" % house.roof_key)
	assert_true(
		names.has("Houses_decal_window_plank") or names.has("Houses_decal_window_lattice"),
		"关着的窗贴木板窗或格子窗"
	)
	var top: float = geometry.houses.roof_top(Vector2i(36, 54))
	assert_gt(top, 4.0, "坡屋顶在檐口以上")
	assert_true(is_nan(geometry.houses.roof_top(Vector2i(20, 17))), "未接管的格没有屋面高")


func _vertices(map: CityMapDef) -> Dictionary:
	var geometry: Hd2dCityGeometry = _geometry(map)
	var root: Node3D = geometry.build()
	var found: Dictionary = {}
	for node: MeshInstance3D in _house_nodes(root):
		var arrays: Array = node.mesh.surface_get_arrays(0)
		found["%s/%s" % [node.get_parent().name, node.name]] = arrays[Mesh.ARRAY_VERTEX]
	root.free()
	return found


## 低于 below 米、水平落在人物会站上的格内部的顶点或三角形中心。离格边 12 厘米内的不算：
## 贴花离墙面 2 厘米、窗框凸出 3 厘米、窗台挑出 10 厘米（9.11.5）。
func _over_walkable(
	geometry: Hd2dCityGeometry, nodes: Array[MeshInstance3D], below: float
) -> Array[String]:
	var bad: Array[String] = []
	for node: MeshInstance3D in nodes:
		var points: PackedVector3Array = node.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var probes: PackedVector3Array = points.duplicate()
		for index: int in range(0, points.size(), 3):
			probes.append((points[index] + points[index + 1] + points[index + 2]) / 3.0)
		for point: Vector3 in probes:
			if point.y >= below:
				continue
			var cell: Vector2i = Vector2i(floori(point.x), floori(point.z))
			var fx: float = point.x - cell.x
			var fz: float = point.z - cell.y
			if fx < 0.12 or fx > 0.88 or fz < 0.12 or fz > 0.88:
				continue
			# 归户的可站格是被簇围住、走不进去的空地（原版的屋顶天台），算在户里。
			if geometry.stands_on(cell) and not geometry.houses.covers(cell):
				bad.append("%s %s" % [node.name, point])
				if bad.size() > 5:
					return bad
	return bad


## 9.13：铺石区边沿（组 0 图块 77、78、90、108 等）与在建船桅杆（110–132）只做 0.4 米石沿或地面，
## 码头后与造船厂周围不再立高墙；船台格不算港内水面，船台下铺一条往南入水的木滑道。
func test_lisbon_quay_and_slipway() -> void:
	var map: CityMapDef = _lisbon()
	if map == null:
		return
	var geometry: Hd2dCityGeometry = _geometry(map)
	geometry.art = ArtResolver.new()
	var root: Node3D = geometry.build()
	add_child_autofree(root)
	for cell: Vector2i in [
		Vector2i(30, 66),
		Vector2i(25, 66),
		Vector2i(25, 71),
		Vector2i(93, 71),
		Vector2i(85, 66),
		Vector2i(90, 63),
		Vector2i(88, 65)
	]:
		assert_lte(geometry.height(cell), 0.4, "铺石区边沿不高于 0.4 米 %s" % cell)
	assert_eq(geometry.height(Vector2i(89, 64)), 0.0, "桅杆格是地面")
	var water: PackedByteArray = Hd2dCityHarbor.water_cells(geometry)
	assert_eq(water[72 * map.width + 84], 1, "船台前方是水")
	if geometry.tile_prop_texture("slipway") == null:
		pending("缺南欧船台贴图：船台保留盒体，不铺滑道")
		return
	assert_true(Hd2dCitySlipways.covers(geometry, Vector2i(84, 68)), "船台格")
	assert_eq(water[68 * map.width + 84], 0, "船台格不算水")
	var ramps: int = 0
	for node: Node in root.find_children("Slipway_*", "MeshInstance3D", true, false):
		ramps += 1
	assert_eq(ramps, 2, "里斯本两座船台各一条滑道")


func test_slipway_ramp_slope() -> void:
	var slipway: Hd2dCitySlipways = Hd2dCitySlipways.new()
	slipway.z0 = 67.0
	slipway.z1 = 73.0
	slipway.shore = 72.0
	slipway.x0 = 82.7
	slipway.x1 = 86.3
	assert_almost_eq(slipway.top_at(67.0), 0.35, 0.001, "北端高出地面")
	assert_almost_eq(slipway.top_at(73.0), -0.35, 0.001, "尽头没入水下")
	assert_gt(slipway.top_at(71.5), 0.0, "到水边之前一直高出地面")
	assert_almost_eq(slipway.top_at(72.0), 0.0, 0.001, "水边与地面齐平")
	var mesh: ArrayMesh = slipway.mesh()
	assert_eq(mesh.get_surface_count(), 1, "一个面组")


## 9.13.4：分户屋顶上的烟囱在所在户的屋脊上、离一端山墙 CHIMNEY_INSET 米，不立在墙头或檐口边。
func test_chimneys_sit_on_ridges() -> void:
	var map: CityMapDef = _lisbon()
	if map == null:
		return
	var geometry: Hd2dCityGeometry = _geometry(map)
	add_child_autofree(geometry.build())
	var checked: int = 0
	for house: Hd2dCityHouses.House in geometry.houses.houses:
		var cell: Vector2i = Vector2i(house.x0, house.z0)
		var spot: Vector3 = geometry.houses.chimney_spot(cell)
		var owner: Variant = geometry.houses._covered.get(cell)
		if owner == house:
			checked += 1
			var inset: float = Hd2dCityHouses.CHIMNEY_INSET
			if house.ridge_x:
				assert_almost_eq(spot.z, (house.wz0 + house.wz1) * 0.5, 0.001, "在屋脊上")
				assert_almost_eq(spot.x, house.wx0 + inset, 0.001, "贴西端山墙")
			else:
				assert_almost_eq(spot.x, (house.wx0 + house.wx1) * 0.5, 0.001, "在屋脊上")
				assert_almost_eq(spot.z, house.wz0 + inset, 0.001, "贴北端")
	assert_gt(checked, 20, "核对了大多数户")
	assert_true(is_nan(geometry.houses.chimney_spot(Vector2i(20, 17)).x), "未接管的格照旧")


## 9.13.5：分户之后剩下的屋面类高盒体（水池平台围框、穹顶）压成矮台沿；宫殿门洞的拱不动。
## 9.13.7：开窗的洞底有一部分用 glow 材质，夜里按光照预设点亮，白天熄灭。
func test_leftovers_and_night_windows() -> void:
	var map: CityMapDef = _lisbon()
	if map == null:
		return
	var geometry: Hd2dCityGeometry = _geometry(map)
	add_child_autofree(geometry.build())
	var memo: Hd2dCityCellMemo = Hd2dCityCellMemo.new()
	memo.begin(map.width, map.height)
	geometry.houses.lower_leftovers(memo)
	assert_almost_eq(memo.height(Vector2i(86, 47)), 0.6, 0.001, "水池平台围框压低")
	assert_almost_eq(memo.height(Vector2i(70, 33)), 0.6, 0.001, "穹顶轮廓压低")
	assert_true(is_nan(memo.height(Vector2i(48, 6))), "宫殿门洞的拱不动")
	assert_true(is_nan(memo.height(Vector2i(30, 53))), "归户的格不动")
	assert_gt(geometry.houses.glow_materials.size(), 0, "有亮烛光的窗")
	geometry.houses.set_glow(&"night")
	var material: ShaderMaterial = geometry.houses.glow_materials[0]
	var night: Color = material.get_shader_parameter(&"emission_color")
	assert_gt(night.r, 0.5, "夜里亮")
	geometry.houses.set_glow(&"day")
	var day: Color = material.get_shader_parameter(&"emission_color")
	assert_eq(day, Color.BLACK, "白天熄灭")


## 引用环回归（线 6 2026-10-26）：网格生成器与屋顶、点缀生成器互相强引用时，每次搭城整组户对象释放不掉。
## 建完再释放几何后，分户对象与每一户都应归零。
func test_houses_are_released_after_build() -> void:
	var map: CityMapDef = _lisbon()
	if map == null:
		return
	var geometry: Hd2dCityGeometry = _geometry(map)
	var root: Node3D = geometry.build()
	assert_gt(geometry.houses.houses.size(), 0)
	var owner: WeakRef = weakref(geometry.houses)
	var refs: Array[WeakRef] = []
	for house: Hd2dCityHouses.House in geometry.houses.houses:
		refs.append(weakref(house))
	root.free()
	geometry = null
	var still: Object = owner.get_ref()
	assert_null(still, "Hd2dCityHouses 已释放")
	var alive: int = 0
	for ref: WeakRef in refs:
		alive += 0 if ref.get_ref() == null else 1
	assert_eq(alive, 0, "户对象计数归零")


## 9.13.15：设施门凹口口沿是拱形——立面上门扇框两肩（方角内侧）有石面盖住，拱心下方留空。
func test_gate_opening_is_arched() -> void:
	var map: CityMapDef = _lisbon()
	if map == null:
		return
	var geometry: Hd2dCityGeometry = _geometry(map)
	var root: Node3D = geometry.build()
	add_child_autofree(root)
	var points: PackedVector3Array = PackedVector3Array()
	for node: MeshInstance3D in _house_nodes(root):
		if String(node.name) == "Houses_decal_door_gate":
			var vertices: PackedVector3Array = node.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			points.append_array(vertices)
	var checked: int = 0
	for house: Hd2dCityHouses.House in geometry.houses.houses:
		for notch: int in house.notches:
			if house.door_keys.get(notch, "") != "door_gate":
				continue
			var face: float = house.wz1 + Hd2dCityHouseMesh.GAP
			var middle: float = notch + 1.0
			var apex: float = INF
			for point: Vector3 in points:
				if (
					absf(point.z - face) < 0.001
					and absf(point.x - middle) < 0.001
					and point.y > 1.0
				):
					apex = minf(apex, point.y)
			assert_lt(apex, INF, "门 %d 拱心" % notch)
			var corner: Vector2 = Vector2(notch + 0.05, apex - 0.05)
			assert_true(_covered(points, face, corner), "门 %d 左肩有石面" % notch)
			corner.x = notch + 1.95
			assert_true(_covered(points, face, corner), "门 %d 右肩有石面" % notch)
			assert_false(_covered(points, face, Vector2(middle, apex - 0.1)), "门 %d 拱心下留空" % notch)
			checked += 1
	assert_gt(checked, 0, "里斯本有设施拱门")


## 立面 z = face 上的三角形是否盖住 (x, y)。
func _covered(points: PackedVector3Array, face: float, probe: Vector2) -> bool:
	for index: int in range(0, points.size(), 3):
		var a: Vector3 = points[index]
		var b: Vector3 = points[index + 1]
		var c: Vector3 = points[index + 2]
		if absf(a.z - face) > 0.001 or absf(b.z - face) > 0.001 or absf(c.z - face) > 0.001:
			continue
		var triangle: PackedVector2Array = [Vector2(a.x, a.y), Vector2(b.x, b.y), Vector2(c.x, c.y)]
		if Geometry2D.is_point_in_polygon(probe, triangle):
			return true
	return false


## 掀顶复看（主导 2026-10-28）：每户在檐口下沿占地一圈有朝上的压顶线（宽约一道墙厚，顶点色 alpha 记墙的朝向），
## 中间不铺面；
## 占地内的地面沿用最近街面的材质并压暗，不再是素色占位色。
func test_wall_cap_and_indoor_floor() -> void:
	var map: CityMapDef = _lisbon()
	if map == null:
		return
	var geometry: Hd2dCityGeometry = _geometry(map, TRIAL)
	var root: Node3D = geometry.build()
	add_child_autofree(root)
	var house: Hd2dCityHouses.House = geometry.houses.houses[0]
	var cap_y: float = house.eave - Hd2dCityWallCap.BELOW_CUT
	var caps: int = 0
	for node: MeshInstance3D in _house_nodes(root):
		if not String(node.name).begins_with("Houses_wall"):
			continue
		var arrays: Array = node.mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		for index: int in vertices.size():
			var point: Vector3 = node.global_transform * vertices[index]
			if normals[index].y < 0.9 or absf(point.y - cap_y) > 0.001:
				continue
			if point.x < house.wx0 - 0.001 or point.x > house.wx1 + 0.001:
				continue
			if point.z < house.wz0 - 0.001 or point.z > house.wz1 + 0.001:
				continue
			caps += 1
			var alpha: float = colors[index].a
			# 顶点色按 8 位存：比较时留一点余量。
			var marked: bool = false
			for value: float in Hd2dCityWallCap.FACING_ALPHA.values():
				marked = marked or absf(alpha - value) < 0.01
			assert_true(marked, "压顶线记了所在墙的朝向")
			var edge: float = minf(
				minf(point.x - house.wx0, house.wx1 - point.x),
				minf(point.z - house.wz0, house.wz1 - point.z)
			)
			assert_lte(edge, Hd2dCityWallCap.WIDTH + 0.001, "压顶线只沿墙一圈，中间不铺面")
	assert_eq(caps, 24, "四条压顶线")
	var floor_cell: Vector2i = Vector2i(house.x0, house.z0)
	assert_true(geometry.houses.covers(floor_cell))
	var ground: MeshInstance3D = root.find_child("*Ground*", true, false) as MeshInstance3D
	assert_not_null(ground)
	var material: ShaderMaterial = ground.material_override as ShaderMaterial
	if material == null:
		material = ground.get_active_material(0) as ShaderMaterial
	var layers: Texture2D = material.get_shader_parameter(&"cell_layers")
	var mark: Color = layers.get_image().get_pixelv(floor_cell)
	assert_gt(mark.r, 0.0, "占地内沿用最近街面的材质，不再是素色占位色")
	assert_eq(mark.b, 1.0, "占地内的格标成室内，着色器压暗")
