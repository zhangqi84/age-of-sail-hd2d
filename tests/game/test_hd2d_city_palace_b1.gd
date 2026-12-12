# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：docs/art/hd2d-city-palace-castle.md 第 8 节（RC-457 后四港第一批，主导 2026-12-06 开工）。里斯本王宫按河岸宫、
# 塞维利亚王宫按阿尔卡萨搭（Hd2dCityCastle 加 Hd2dCityPalaceParts）：碰撞与门位照原版不动，几何只落在原版实心格上；
# 里斯本前庭占格改河面，塞维利亚前庭占格改橙树花园，塞维利亚东端建筑 7 的门照旧由民居出。
extends GutTest

const LISBON: int = 0
const SEVILLE: int = 1

## 最近一次 _port 搭出的城市几何根节点。
var _root: Node3D


func _port(map_id: int) -> Hd2dCityGeometry:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	var path: String = directory.path_join("maps/city/%03d.json" % map_id)
	if directory.is_empty() or not PackFiles.exists(path):
		pending("真实城市地图须设置 NEWKOUKAI2_DATA；缺数据不计为通过")
		return null
	var parsed: Variant = JSON.parse_string(PackFiles.read_text(path))
	var row: Dictionary = parsed if parsed is Dictionary else {}
	var map: CityMapDef = CityMapDef.from_dict(row)
	var art: ArtResolver = ArtResolver.new()
	var reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
	var region: StringName = reader.culture_region("original:port:%d" % map_id)
	var geometry: Hd2dCityGeometry = Hd2dCityGeometry.new(
		map, reader.tileset(map.tileset_id), 1.0, art, region
	)
	var signs: Hd2dCitySigns = Hd2dCitySigns.new(reader.city_signs(), art)
	geometry.door_decals = Hd2dCityView.door_decals(map, signs)
	Hd2dCitySigns.bind_to(signs, geometry)
	geometry.prop_rules = reader.city_props()
	_root = geometry.build()
	add_child_autofree(_root)
	return geometry


func _nodes(part: String) -> int:
	return _root.find_children(part, "MeshInstance3D", true, false).size()


func test_palace_replaces_houses() -> void:
	for map_id: int in [LISBON, SEVILLE]:
		var geometry: Hd2dCityGeometry = _port(map_id)
		if geometry == null:
			return
		var castle: Dictionary = Hd2dCityCastle.rules(geometry.houses.spec)
		assert_false(castle.is_empty(), "港 %d 有王宫段" % map_id)
		for house: Hd2dCityHouses.House in geometry.houses.houses:
			assert_ne(house.kind, &"palace", "港 %d 不再有宫殿长房" % map_id)
		assert_gt(geometry.houses.castle.size(), 900, "港 %d 王宫占格" % map_id)
		for cell: Variant in geometry.houses.castle.keys():
			var at: Vector2i = cell
			assert_false(geometry.houses._covered.has(at), "王宫格不归任何户")
		for part: String in ["Castle_cap", "Castle_flag", "Castle_roof", "Castle_gate_leaves"]:
			assert_eq(_nodes(part), 1, "港 %d 有 %s" % [map_id, part])


## 走格对照（主导 12-06：碰撞与走格照原版一格不改）：用核心碰撞 CityMapRules.is_blocked 从门前大道出发
## 四向连通，求出主角走得到的全部站位，站位两脚所在的格就是“踩得到的格”。立起来的形体（方块、花园）与河面只能
## 压在踩不到的格上；门楼只许压门位那几格（门洞）。
func _trodden(geometry: Hd2dCityGeometry) -> Dictionary:
	var map: CityMapDef = geometry.map
	var start: Vector2i = Vector2i(48, 12)
	var seen: Dictionary = {start: true}
	var queue: Array[Vector2i] = [start]
	var feet: Dictionary = {}
	while not queue.is_empty():
		var at: Vector2i = queue.pop_back()
		feet[at + Vector2i(0, 1)] = true
		feet[at + Vector2i(1, 1)] = true
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next: Vector2i = at + step
			if not seen.has(next) and not CityMapRules.is_blocked(map, next):
				seen[next] = true
				queue.append(next)
	return feet


func test_shapes_stay_off_trodden_cells() -> void:
	for map_id: int in [LISBON, SEVILLE]:
		var geometry: Hd2dCityGeometry = _port(map_id)
		if geometry == null:
			return
		var trodden: Dictionary = _trodden(geometry)
		assert_gt(trodden.size(), 1000, "港 %d 从大道走得到全城" % map_id)
		var castle: Dictionary = Hd2dCityCastle.rules(geometry.houses.spec)
		var gate_spec: Dictionary = castle.get("gate", {})
		var gate: Rect2i = Hd2dCityCastle._rect(gate_spec, "rect")
		var shapes: Array[Rect2i] = []
		for key: String in ["blocks", "gardens"]:
			for item: Variant in castle.get(key, []):
				var piece: Dictionary = item
				shapes.append(Hd2dCityCastle._rect(piece, "rect"))
		for rect: Rect2i in shapes:
			for z: int in range(rect.position.y, rect.end.y):
				for x: int in range(rect.position.x, rect.end.x):
					var at: Vector2i = Vector2i(x, z)
					assert_false(trodden.has(at), "港 %d 形体格 %s 踩不到" % [map_id, at])
		for cell: Variant in geometry.houses.moat.keys():
			assert_false(trodden.has(cell), "港 %d 水格 %s 踩不到" % [map_id, cell])
		for cell: Variant in trodden.keys():
			var at: Vector2i = cell
			if gate.has_point(at):
				continue
			assert_false(geometry.houses.castle.has(at), "港 %d 踩得到的格 %s 不归王宫" % [map_id, at])
		for z: int in range(11, 27):
			assert_true(trodden.has(Vector2i(49, z)), "港 %d 门前大道 (49,%d) 走得通" % [map_id, z])


## 里斯本：临水长条宫殿，底层拱廊、白灰泥墙、陶瓦四坡顶、穹顶塔楼；前庭占格改河面，大道是石堤道。
func test_lisbon_riverside_palace() -> void:
	var geometry: Hd2dCityGeometry = _port(LISBON)
	if geometry == null:
		return
	var castle: Dictionary = Hd2dCityCastle.rules(geometry.houses.spec)
	assert_eq(Hd2dSceneDesc.text(castle, "flag", ""), "ui:hd2d.flag.portugal", "葡萄牙旗")
	assert_eq(_nodes("Castle_paint_lime"), 1, "白灰泥墙")
	assert_eq(_nodes("Castle_slate"), 1, "穹顶铅灰")
	var domes: int = 0
	var arcades: int = 0
	for item: Variant in castle.get("blocks", []):
		var block: Dictionary = item
		domes += 1 if block.has("dome") else 0
		arcades += 1 if block.has("arcade") else 0
	assert_eq(domes, 1, "一座穹顶塔楼")
	assert_gt(arcades, 3, "底层拱廊")
	var moat: Dictionary = geometry.houses.moat
	assert_gt(moat.size(), 600, "前庭两段河面")
	var water: PackedByteArray = Hd2dCityHarbor.water_cells(geometry)
	for cell: Variant in moat.keys():
		var at: Vector2i = cell
		assert_eq(water[at.y * geometry.map.width + at.x], 0, "静水单独一张网格")
	for z: int in range(17, 27):
		assert_false(moat.has(Vector2i(49, z)), "大道 (49,%d) 不是水" % z)
		assert_false(geometry.is_solid(Vector2i(49, z)), "大道走得通")
	assert_eq(_nodes("Castle_moat"), 1, "河面一张网格")


## 塞维利亚：赭石高墙、尖顶雉堞、方塔，红灰泥狮子门，墙后佩德罗一世宫；前庭占格改橙树花园；建筑 7 的门照旧。
func test_seville_alcazar() -> void:
	var geometry: Hd2dCityGeometry = _port(SEVILLE)
	if geometry == null:
		return
	var castle: Dictionary = Hd2dCityCastle.rules(geometry.houses.spec)
	assert_eq(Hd2dSceneDesc.text(castle, "flag", ""), "ui:hd2d.flag.spain", "西班牙旗")
	assert_eq(Hd2dSceneDesc.text(castle, "merlon_style", ""), "pointed", "尖顶雉堞")
	var gate: Dictionary = castle.get("gate", {})
	assert_eq(Hd2dSceneDesc.text(gate, "paint", ""), "red", "红灰泥门墙")
	for part: String in ["Castle_paint_red", "Castle_leaf", "Castle_fruit", "Castle_wood"]:
		assert_eq(_nodes(part), 1, "有 %s" % part)
	assert_true(geometry.houses.moat.is_empty(), "塞维利亚不做水面")
	for cell: Vector2i in [Vector2i(10, 20), Vector2i(80, 22)]:
		assert_true(geometry.houses.castle.has(cell), "花园格 %s 在王宫占格里" % cell)
		assert_true(geometry.is_solid(cell), "花园格碰撞照原版")
	assert_false(geometry.is_solid(Vector2i(83, 9)), "建筑 7 门前走得通")
	var scholar: bool = false
	for house: Hd2dCityHouses.House in geometry.houses.houses:
		scholar = scholar or (house.wx0 <= 83.5 and house.wx1 >= 83.5 and house.wz1 >= 8.0)
	assert_true(scholar, "建筑 7 那一户仍由民居出")
	assert_false(geometry.houses.castle.has(Vector2i(83, 5)), "建筑 7 那一户不并进王宫")


## 四坡顶：方形时是一个四棱锥，长方形时是一段双坡加两端各一个四棱锥（批次里多了一个双坡体）。
func test_hip_roof_shapes() -> void:
	var square: Dictionary = {"roof": Hd2dMeshBatch.new()}
	Hd2dCityPalaceParts.hip(square, Rect2(0.0, 0.0, 6.0, 6.0), 8.0, 3.0)
	var long: Dictionary = {"roof": Hd2dMeshBatch.new()}
	Hd2dCityPalaceParts.hip(long, Rect2(0.0, 0.0, 20.0, 6.0), 8.0, 3.0)
	var square_batch: Hd2dMeshBatch = square["roof"]
	var long_batch: Hd2dMeshBatch = long["roof"]
	var square_mesh: ArrayMesh = square_batch.commit()
	var long_mesh: ArrayMesh = long_batch.commit()
	var square_box: AABB = square_mesh.get_aabb()
	var long_box: AABB = long_mesh.get_aabb()
	assert_almost_eq(square_box.size.x, 6.0 + Hd2dCityPalaceParts.EAVE * 2.0, 0.05, "方形四棱锥宽")
	assert_almost_eq(square_box.end.y, 11.0, 0.01, "脊顶高")
	assert_almost_eq(long_box.size.x, 20.0 + Hd2dCityPalaceParts.EAVE * 2.0, 0.05, "长向含两端锥")
	assert_almost_eq(long_box.size.z, 6.0 + Hd2dCityPalaceParts.EAVE * 2.0, 0.05, "短向")
	assert_gt(
		long_mesh.surface_get_array_len(0), square_mesh.surface_get_array_len(0) * 2, "长方形多一段双坡"
	)


## 拱廊只排在没被前排方块挡住的区段（主导 12-06 r8：门楼两侧拱洞只有半边）：里斯本长条宫体被两座翼楼、
## Torreão 挡住的部分不排拱；每段墩距相等、两端墩贴段端，拱在两墩正中、左右对称。
func test_arcade_spans_skip_covered_fronts() -> void:
	var long: Rect2 = Rect2(0.0, 1.0, 46.0, 9.0)
	var kit: Dictionary = {
		"fronts":
		[
			long,
			Rect2(7.0, 1.0, 16.0, 10.0),
			Rect2(32.0, 0.0, 12.0, 11.0),
			Rect2(46.0, 1.0, 7.0, 7.0),
			Rect2(46.0, 8.0, 7.0, 2.0)
		]
	}
	var spans: Array[Vector2] = Hd2dCityPalaceParts.spans(kit, long)
	var expected: Array[Vector2] = [Vector2(0.0, 7.0), Vector2(23.0, 32.0), Vector2(44.0, 46.0)]
	assert_eq(str(spans), str(expected), "翼楼与塔楼前的段不排")
	assert_true(Hd2dCityPalaceParts.piers(spans[2], 3.0).is_empty(), "2 米窄段封实墙")
	var row: PackedFloat64Array = Hd2dCityPalaceParts.piers(spans[1], 3.0)
	assert_eq(row.size(), 4, "9 米三跨")
	assert_almost_eq(row[0], 23.0 + Hd2dCityPalaceParts.PIER * 0.5, 0.001, "首墩贴段端")
	assert_almost_eq(row[3], 32.0 - Hd2dCityPalaceParts.PIER * 0.5, 0.001, "末墩贴段端")
	for index: int in range(1, row.size() - 1):
		assert_almost_eq(row[index + 1] - row[index], row[1] - row[0], 0.001, "墩距相等")
	var pavilion: Rect2 = Rect2(7.0, 1.0, 16.0, 10.0)
	var whole: Array[Vector2] = [Vector2(7.0, 23.0)]
	assert_eq(str(Hd2dCityPalaceParts.spans(kit, pavilion)), str(whole), "翼楼自己整段排拱")
