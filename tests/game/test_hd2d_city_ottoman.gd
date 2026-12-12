# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：RC-051（RCW-0003）伊斯坦布尔是平顶白盒、路房水难分；用户 2026-10-27 选方向 B，伊斯坦布尔、特拉布宗
# 按 16 世纪奥斯曼样式（local/ref-islamic/README.md）：红褐筒瓦低坡四坡顶、大出檐、木格栅窗，
# 清真寺（铅皮圆顶、宣礼塔）取代教堂，城里多柏树（hd2d-city.md 9.19）。
extends GutTest


func _city(id: int, palace_domes: Variant = null) -> Hd2dCityGeometry:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	var path: String = directory.path_join("maps/city/%03d.json" % id)
	if directory.is_empty() or not PackFiles.exists(path):
		pending("真实城市地图须设置 NEWKOUKAI2_DATA；缺数据不计为通过")
		return null
	var parsed: Variant = JSON.parse_string(PackFiles.read_text(path))
	var row: Dictionary = parsed if parsed is Dictionary else {}
	var map: CityMapDef = CityMapDef.from_dict(row)
	var art: ArtResolver = ArtResolver.new("user://missing-data")
	var reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
	var geometry: Hd2dCityGeometry = Hd2dCityGeometry.new(
		map,
		reader.tileset(map.tileset_id),
		1.0,
		art,
		reader.culture_region("original:port:%d" % id)
	)
	geometry.door_decals = Hd2dCityView.door_decals(
		map, Hd2dCitySigns.new(reader.city_signs(), art)
	)
	var rules: Dictionary = reader.city_props()
	if palace_domes is Dictionary:
		rules = rules.duplicate(true)
		rules["houses"]["regions"]["ottoman"]["landmarks"]["palace"]["domes"] = palace_domes
	geometry.prop_rules = rules
	var root: Node3D = geometry.build()
	add_child_autofree(root)
	geometry.set_meta(&"root", root)
	return geometry


func test_style_by_port() -> void:
	var rules: Dictionary = Hd2dSceneDesc.new().city_props()
	assert_eq(Hd2dCityHouseStyle.style_of(rules, 2, &"islamic"), &"ottoman", "伊斯坦布尔取奥斯曼样式")
	assert_eq(Hd2dCityHouseStyle.style_of(rules, 25, &"islamic"), &"ottoman", "特拉布宗取奥斯曼样式")
	assert_eq(Hd2dCityHouseStyle.style_of(rules, 4, &"islamic"), &"islamic", "其余伊斯兰港照旧")


func test_istanbul_hip_roofs_and_mosque() -> void:
	for id: int in [2, 25]:
		var geometry: Hd2dCityGeometry = _city(id)
		if geometry == null:
			return
		var houses: Hd2dCityHouses = geometry.houses
		assert_true(houses.mosque, "港 %d 教堂按清真寺搭" % id)
		var hips: int = 0
		var plain: int = 0
		var mosques: int = 0
		for house: Hd2dCityHouses.House in houses.houses:
			if house.kind == &"church":
				mosques += 1
				gut.p(
					(
						"港 %d 清真寺 x %.1f–%.1f z %.1f–%.1f 檐口 %.1f 宣礼塔 %s"
						% [id, house.wx0, house.wx1, house.wz0, house.wz1, house.eave, house.tower]
					)
				)
				assert_eq(house.roof_key, "roof_slope_b", "清真寺用铅皮")
				assert_true(house.hip, "清真寺墙顶取平")
				assert_almost_eq(
					house.tower.x, house.wx1 - houses.tower_size() * 0.5 - 0.2, 0.001, "宣礼塔在东北角"
				)
				assert_almost_eq(
					house.tower.y, house.wz0 + houses.tower_size() * 0.5 + 0.2, 0.001, "宣礼塔在东北角"
				)
				continue
			if house.kind != &"house":
				continue
			assert_eq(house.roof_key, "roof_slope_a", "民居用红褐筒瓦")
			if not house.hip:
				plain += 1
				continue
			hips += 1
			for corner: Vector2 in [
				Vector2(house.wx0, house.wz0),
				Vector2(house.wx1, house.wz0),
				Vector2(house.wx1, house.wz1),
				Vector2(house.wx0, (house.wz0 + house.wz1) * 0.5)
			]:
				assert_almost_eq(houses.under(house, corner), house.eave, 0.001, "四坡顶墙顶齐檐口")
		gut.p("港 %d 四坡顶 %d 户，双坡 %d 户，清真寺 %d 座" % [id, hips, plain, mosques])
		assert_gt(hips, 0, "港 %d 有四坡顶民居" % id)
		assert_gt(hips, plain * 4, "港 %d 民居绝大多数是四坡顶" % id)
		if id == 2:
			assert_gt(mosques, 0, "伊斯坦布尔有清真寺")


func test_istanbul_cypress() -> void:
	var geometry: Hd2dCityGeometry = _city(2)
	if geometry == null:
		return
	var counts: Dictionary[String, int] = {}
	for tree: Array in geometry.tree_spots:
		var species: String = tree[3]
		counts[species] = counts.get(species, 0) + 1
	gut.p("伊斯坦布尔树种 %s" % counts)
	var cypress: int = counts.get("cypress_tall", 0)
	var broad: int = counts.get("linden", 0)
	assert_gt(cypress, broad, "柏树多于阔叶树")
	for tree: Array in geometry.tree_spots:
		if tree[3] == "cypress_tall":
			var radius: float = tree[2]
			assert_gte(radius, 0.5 * 0.9 - 0.001, "细高柏树按成年乔木栽，不缩成小树")


func test_hip_clip_keeps_convex_faces() -> void:
	var square: PackedVector2Array = [Vector2(0, 0), Vector2(4, 0), Vector2(4, 2), Vector2(0, 2)]
	# 西面：x ≤ z 的部分（到西墙比到北墙近）。
	var face: PackedVector2Array = Hd2dCityHouseRoof._clip(square, Vector3(1, -1, 0))
	assert_eq(face.size(), 3, "裁出三角形")
	for point: Vector2 in face:
		assert_lte(point.x - point.y, 0.001, "都在半平面内")


func test_istanbul_doors_clear_and_landmarks() -> void:
	var geometry: Hd2dCityGeometry = _city(2)
	if geometry == null:
		return
	var sight: Dictionary = Hd2dSceneDesc.section(geometry.houses.spec, "door_sight")
	assert_true(Hd2dSceneDesc.flag(sight, "enabled", false), "伊斯坦布尔启用门前视线")
	for raw: Variant in geometry._door_faces:
		var face: Vector2i = raw
		var over: float = Hd2dCityDoorSight.worst(
			geometry.houses.houses, face, geometry.cell_size, sight
		)
		assert_lte(over, 0.01, "门 %s 前的屋顶不挡门和挂牌" % face)
	var widths: Array[float] = []
	for house: Hd2dCityHouses.House in geometry.houses.houses:
		if house.kind != &"house":
			continue
		widths.append(house.wx1 - house.wx0)
		assert_lte(house.wx1 - house.wx0, 6.01, "窄户：宽 3–5 米，不足 3 米的零头并入邻户后不超过 6 米")
		assert_lte(house.wz1 - house.wz0, 6.01, "进深不超过 6 米")
		if house.balcony and house.storeys > 1:
			gut.p("凸窗户 x %.0f–%.0f z %.0f–%.0f" % [house.wx0, house.wx1, house.wz0, house.wz1])
	gut.p("民居 %d 户" % widths.size())
	for tree: Array in geometry.tree_spots:
		gut.p("树 %s" % [tree])


## 宣礼塔真的搭出网格：塔位附近有高出 15 米的顶点（主导 2026-10-27 远景里看不到宣礼塔）。
func test_minaret_mesh_rises() -> void:
	var geometry: Hd2dCityGeometry = _city(2)
	if geometry == null:
		return
	var tower: Vector2 = Vector2(NAN, NAN)
	for house: Hd2dCityHouses.House in geometry.houses.houses:
		if house.kind == &"church":
			tower = house.tower
	var tall: int = 0
	var highest: Vector3 = Vector3.ZERO
	var stack: Array[Node] = []
	for root: Node in get_children():
		stack.append(root)
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for child: Node in node.get_children():
			stack.append(child)
		if not node is MeshInstance3D:
			continue
		var instance: MeshInstance3D = node
		if instance.mesh == null:
			continue
		for surface: int in instance.mesh.get_surface_count():
			var arrays: Array = instance.mesh.surface_get_arrays(surface)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			for point: Vector3 in points:
				var world: Vector3 = instance.global_transform * point
				if world.y > highest.y:
					highest = world
				if world.y > 15.0 and Vector2(world.x, world.z).distance_to(tower) < 2.0:
					tall += 1
	gut.p("宣礼塔 %s，塔位附近高于 15 米的顶点 %d，全城最高点 %s" % [tower, tall, highest])
	assert_gt(tall, 0, "宣礼塔搭出了网格")


## 城市第二轮（2026-10-30）定过“伊斯坦布尔北沿宫殿整块一户、不立 4 米柱脚”。RC-457 第二批（2026-12-06）起宫殿改由
## 王宫段（托普卡帕宫，Hd2dCityCastle）整体搭：不再有宫殿户，原宫殿格都归王宫段，仍不立 4 米柱脚。
func test_istanbul_palace_is_one_body() -> void:
	var geometry: Hd2dCityGeometry = _city(2)
	if geometry == null:
		return
	for house: Hd2dCityHouses.House in geometry.houses.houses:
		assert_ne(house.kind, &"palace", "宫殿不再分户")
	assert_false(Hd2dCityCastle.rules(geometry.houses.spec).is_empty(), "伊斯坦布尔有王宫段")
	for cell: Vector2i in [Vector2i(20, 5), Vector2i(20, 9), Vector2i(40, 12)]:
		assert_true(geometry.houses.covers(cell), "%s 归王宫段，不再是平顶盒体" % cell)
	var memo: Hd2dCityCellMemo = Hd2dCityCellMemo.new()
	memo.begin(geometry.map.width, geometry.map.height)
	geometry.houses.lower_leftovers(memo)
	var tall: Array[Vector2i] = []
	for z: int in range(0, 18):
		for x: int in range(0, 64):
			var cell: Vector2i = Vector2i(x, z)
			var known: float = memo.height(cell)
			var height: float = geometry.height(cell) if is_nan(known) else known
			if geometry.is_solid(cell) and not geometry.houses.covers(cell) and height > 1.01:
				tall.append(cell)
	assert_eq(tall, [] as Array[Vector2i], "宫殿区不立 4 米柱脚")


## 宫殿铅皮小圆顶（用户 2026-10-30 选 C）：RC-457 第二批起由王宫段墙内厅堂的 dome 搭（铅灰），不再走宫殿户的
## landmarks.palace.domes。
func test_palace_domes_only_when_configured() -> void:
	var geometry: Hd2dCityGeometry = _city(2)
	if geometry == null:
		return
	var domes: int = 0
	for item: Variant in Hd2dCityCastle.rules(geometry.houses.spec).get("blocks", []):
		var block: Dictionary = item
		domes += 1 if block.has("dome") else 0
	assert_gt(domes, 2, "墙内几座铅皮圆顶厅堂")
	var root: Node3D = geometry.get_meta(&"root")
	assert_eq(root.find_children("Castle_slate", "MeshInstance3D", true, false).size(), 1, "铅灰顶")


func _vertices(geometry: Hd2dCityGeometry) -> int:
	var total: int = 0
	var root: Node3D = geometry.get_meta(&"root")
	for item: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh: ArrayMesh = (item as MeshInstance3D).mesh as ArrayMesh
		if mesh != null:
			for surface: int in mesh.get_surface_count():
				total += mesh.surface_get_array_len(surface)
	return total
