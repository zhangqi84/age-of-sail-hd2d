# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：docs/art/hd2d-city.md 9.26、docs/art/americas-1520s.md。新大陆按 1520～1560 年的面貌分三类样式
# （用户 2026-11-03 认可）：A 成熟殖民城以瓦顶为主，B 早期殖民据点、C 原住民村落的民居全是茅草顶、不出烟囱。
extends GutTest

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
	var geometry: Hd2dCityGeometry = Hd2dCityGeometry.new(
		map, reader.tileset(map.tileset_id), 1.0, art, &"americas"
	)
	var signs: Hd2dCitySigns = Hd2dCitySigns.new(reader.city_signs(), art)
	geometry.door_decals = Hd2dCityView.door_decals(map, signs)
	Hd2dCitySigns.bind_to(signs, geometry)
	geometry.prop_rules = reader.city_props()
	_root = geometry.build()
	add_child_autofree(_root)
	return geometry


## 民居（不含教堂、官署）的屋面键计数。
func _roofs(geometry: Hd2dCityGeometry) -> Dictionary[String, int]:
	var counts: Dictionary[String, int] = {}
	for house: Hd2dCityHouses.House in geometry.houses.houses:
		if house.kind == &"house":
			counts[house.roof_key] = counts.get(house.roof_key, 0) + 1
	return counts


func _chimneys(geometry: Hd2dCityGeometry) -> int:
	var rules: Dictionary = Hd2dSceneDesc.section(geometry.prop_rules, "chimneys")
	return Hd2dCityChimneys.new(geometry, rules).cells().size()


func test_outpost_and_native_houses_are_thatched_without_chimneys() -> void:
	for map_id: int in [50, 53]:
		var geometry: Hd2dCityGeometry = _port(map_id)
		if geometry == null:
			return
		var roofs: Dictionary[String, int] = _roofs(geometry)
		gut.p("港 %d 民居屋面 %s" % [map_id, roofs])
		var key: String = "roof_palm" if map_id == 53 else "roof_b"
		var thatch: int = roofs.get(key, 0)
		assert_gt(thatch, 1, "港 %d 分了户" % map_id)
		assert_eq(roofs.keys(), [key], "港 %d 民居全是茅草顶" % map_id)
		assert_eq(_chimneys(geometry), 0, "港 %d 茅草屋不出烟囱" % map_id)


func test_colonial_city_is_mostly_tiled() -> void:
	var geometry: Hd2dCityGeometry = _port(48)
	if geometry == null:
		return
	var roofs: Dictionary[String, int] = _roofs(geometry)
	gut.p("圣多明各民居屋面 %s" % roofs)
	var tiled: int = roofs.get("roof_a", 0)
	var thatch: int = roofs.get("roof_b", 0)
	assert_gt(tiled, thatch, "瓦顶多于茅草顶")
	assert_gt(thatch, 0, "外围夹着茅草屋")
	assert_gt(_chimneys(geometry), 0, "瓦顶石屋照常有烟囱")


## 用户 2026-11-03 否决 #993：设施门不能夹在两户中间的一段门脸里。新大陆设施门凹口多为两行深，按实际深度归门所在的户，
## 门两侧是同一户的墙；同一块（同一排）相邻的户墙面、屋面一致。
func test_doors_belong_to_one_house_and_blocks_match() -> void:
	for map_id: int in [48, 50, 53]:
		var geometry: Hd2dCityGeometry = _port(map_id)
		if geometry == null:
			return
		for door: Variant in geometry.door_decals.keys():
			var cell: Vector2i = door
			var owner: Hd2dCityHouses.House = null
			for house: Hd2dCityHouses.House in geometry.houses.houses:
				if house.notches.has(cell.x) and cell.y == house.z1 - 1 - house.notch_depth:
					owner = house
			assert_not_null(owner, "港 %d 门 %s 归一户" % [map_id, cell])
			if owner != null:
				assert_gt(owner.notch_depth, 0, "港 %d 门 %s 开在凹口底面" % [map_id, cell])
				assert_true(owner.x0 < cell.x and owner.x1 > cell.x + 1, "门两侧是同一户的墙")
		var rows: Dictionary = {}
		for house: Hd2dCityHouses.House in geometry.houses.houses:
			if house.kind != &"house":
				continue
			var row: Vector2i = Vector2i(house.z0, house.z1)
			for other: Hd2dCityHouses.House in geometry.houses.houses:
				var touching: bool = other.x0 == house.x1 or other.x1 == house.x0
				if other == house or other.kind != &"house" or not touching:
					continue
				if Vector2i(other.z0, other.z1) == row and rows.get(house, false) == false:
					assert_eq(other.wall_key, house.wall_key, "港 %d 同排相邻户墙面一致" % map_id)
					assert_eq(other.roof_key, house.roof_key, "港 %d 同排相邻户屋面一致" % map_id)
			rows[house] = true


## 用户 2026-11-03：门旁原版墙格立成的留存方柱（白墙红瓦顶）和房子不是一种样式。新大陆开了 leftover_match，
## 紧贴某户的留存格改用那户的墙面、屋面材质；其他区不变。
func test_leftover_boxes_take_their_house_look() -> void:
	var geometry: Hd2dCityGeometry = _port(50)
	if geometry == null:
		return
	var owners: Dictionary = Hd2dCityBoxes.owners(geometry)
	assert_gt(owners.size(), 0, "牙买加有贴着户的留存格")
	var matched: int = 0
	for node: Node in _root.find_children("Boxes_*", "MultiMeshInstance3D", true, false):
		var boxes: MultiMeshInstance3D = node
		var material: ShaderMaterial = boxes.material_override as ShaderMaterial
		if material == null:
			continue
		var surface: Texture2D = material.get_shader_parameter(&"albedo_texture")
		for cell: Variant in owners.keys():
			var house: Hd2dCityHouses.House = owners[cell]
			if surface != null and surface == geometry.art_texture("mat", house.wall_key):
				matched += 1
				break
	assert_gt(matched, 0, "留存盒体用上了所贴户的墙面")
	var havana: Hd2dCityGeometry = _port(44)
	assert_gt(Hd2dCityBoxes.owners(havana).size(), 0, "早期据点同样换材质")


## 用户 2026-11-03 选档二：B、C 类不留无功能户，切下来的占地改成院子（围栏、摆件），院子格不立盒体、走不进去。
func test_tier_two_turns_idle_houses_into_fenced_yards() -> void:
	for map_id: int in [50, 53]:
		var geometry: Hd2dCityGeometry = _port(map_id)
		if geometry == null:
			return
		for house: Hd2dCityHouses.House in geometry.houses.houses:
			if house.kind == &"house":
				assert_false(
					house.notches.is_empty() and house.drawn.is_empty(), "港 %d 不留无功能户" % map_id
				)
		var yards: Dictionary = geometry.houses.yards
		assert_gt(yards.size(), 0, "港 %d 有院子" % map_id)
		for key: Variant in yards.keys():
			var cell: Vector2i = key
			assert_true(geometry.houses.covers(cell), "院子格算已接管")
			assert_false(geometry.stands_on(cell), "院子格走不进去")
		var yard: Node = _root.find_child("Yards", true, false)
		assert_not_null(yard, "港 %d 搭了院子节点" % map_id)
		if yard != null:
			assert_not_null(yard.find_child("YardPosts", false, false), "围栏立了桩")
			assert_gt(yard.find_children("Yard_*", "", false, false).size(), 0, "院子里有摆件")


## 主导 2026-11-04（巴拿马城 31,17 门洞东侧缺墙、挂牌落进院子）：新大陆 15 港每扇门都归一户，门两侧凹口外各一列
## 是本户的墙格（不是院子），挂牌的挂点贴在本户正面墙上，牌板不压本户的门窗洞。挂牌板子伸出户角的另记一笔（不判失败）。
func test_every_door_has_own_walls_and_sign_on_wall() -> void:
	var reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
	var art: ArtResolver = ArtResolver.new()
	var doors: int = 0
	var overhang: Array[String] = []
	var covering: Array[String] = []
	for map_id: int in range(42, 57):
		var geometry: Hd2dCityGeometry = _port(map_id)
		if geometry == null:
			return
		var signs: Hd2dCitySigns = Hd2dCitySigns.new(reader.city_signs(), art)
		Hd2dCitySigns.bind_to(signs, geometry)
		var board: float = Hd2dSceneDesc.number(
			Hd2dSceneDesc.section(Hd2dSceneDesc.section(signs.desc, "hang"), "board"),
			"width_m",
			1.2
		)
		for door: Dictionary in geometry.map.doors:
			var door_x: int = door["x"]
			var door_y: int = door["y"]
			var building: int = door["building_id"]
			var cell: Vector2i = Vector2i(door_x, door_y)
			if not Hd2dCitySigns.is_valid_door(geometry.map, cell, building):
				continue
			doors += 1
			if geometry.open_doors.has(cell):
				continue
			var owner: Hd2dCityHouses.House = null
			for house: Hd2dCityHouses.House in geometry.houses.houses:
				if house.notches.has(cell.x) and cell.y == house.z1 - 1 - house.notch_depth:
					owner = house
			assert_not_null(owner, "港 %d 门 %s 归一户" % [map_id, cell])
			if owner == null:
				continue
			for x: int in [cell.x - 1, cell.x + 2]:
				for z: int in range(cell.y, owner.z1):
					var side: Vector2i = Vector2i(x, z)
					assert_false(
						geometry.houses.yards.has(side),
						"港 %d 门 %s 旁 %s 不是院子" % [map_id, cell, side]
					)
					var mine: bool = x >= owner.x0 and x < owner.x1
					assert_true(mine, "港 %d 门 %s 旁 %s 是本户的墙" % [map_id, cell, side])
			if signs.key_for(building, geometry.map.tileset_id).is_empty():
				continue
			var at: Vector3 = signs.anchor(cell)
			var mount: float = at.x + signs._side_offset(cell)
			assert_almost_eq(at.z, owner.wz1, 0.01, "港 %d 门 %s 挂牌贴在本户正面墙上" % [map_id, cell])
			assert_true(
				mount > owner.wx0 and mount < owner.wx1, "港 %d 门 %s 挂点在本户墙面内" % [map_id, cell]
			)
			var holes: Array[Vector2] = Hd2dCitySigns.house_openings(cell, geometry)
			assert_gt(holes.size(), 0, "港 %d 门 %s 所在户登记了门窗洞" % [map_id, cell])
			if not Hd2dCitySigns._clear(mount, board, holes):
				covering.append("%d:%s" % [map_id, cell])
			if mount + board * 0.5 > owner.wx1 + 0.01 or mount - board * 0.5 < owner.wx0 - 0.01:
				overhang.append("%d:%s" % [map_id, cell])
	gut.p("新大陆 15 港门 %d 扇；挂牌板子伸出户角 %d 处 %s" % [doors, overhang.size(), overhang])
	assert_eq(covering, [] as Array[String], "挂牌不压门窗（主导转用户 2026-11-04）")


## docs/art/americas-structures.md ⑥–⑧，用户 2026-11-04 选 1A、2A：A 类双钟钟墙、B 类单钟钟墙替代方钟楼；B、C 类院子朝镇外的
## 边立木栅；A、B 类每港一座方塔堡，立在最大的院子方块上（4–6 米），44 港放不下。
func test_structures_follow_the_style_classes() -> void:
	var expected: Dictionary = {
		48: [true, false, true],
		50: [true, true, true],
		53: [false, true, false],
		44: [false, true, false]
	}
	for map_id: int in expected.keys():
		var geometry: Hd2dCityGeometry = _port(map_id)
		if geometry == null:
			return
		var row: Array = expected[map_id]
		var has_wall: bool = row[0]
		var has_logs: bool = row[1]
		var has_fort: bool = row[2]
		var wall: Node = _root.find_child("EspadanaWall", true, false)
		var logs: Node = _root.find_child("PalisadeLogs", true, false)
		var fort: Node = _root.find_child("KeepStone", true, false)
		assert_eq(wall != null, has_wall, "港 %d 钟墙" % map_id)
		assert_eq(logs != null, has_logs, "港 %d 木栅" % map_id)
		assert_eq(fort != null, has_fort, "港 %d 方塔堡" % map_id)
		var cells: Rect2i = Hd2dCityKeep.rect(geometry)
		gut.p("港 %d 方塔堡占地 %s" % [map_id, cells])
		for y: int in range(cells.position.y, cells.end.y):
			for x: int in range(cells.position.x, cells.end.x):
				assert_true(geometry.houses.yards.has(Vector2i(x, y)), "方塔堡立在院子格上")
		for house: Hd2dCityHouses.House in geometry.houses.houses:
			if house.kind == &"church" and has_wall:
				assert_true(is_nan(house.tower.x), "港 %d 有钟墙就不立方钟楼" % map_id)
		for key: Variant in Hd2dCityPalisade.edges(geometry).keys():
			var edge: Array = key
			var cell: Vector2i = edge[0]
			assert_false(geometry.stands_on(cell), "木栅在走不进去的院子格上")


## docs/art/americas-1520s.md 第 9 项：C 类长屋、圆茅屋换屋面，门、窗、挂牌不变；马拉开波是高脚屋，屋面照常。
func test_native_house_shapes() -> void:
	var rio: Hd2dCityGeometry = _port(53)
	if rio == null:
		return
	var longs: int = 0
	var rounds: int = 0
	for house: Hd2dCityHouses.House in rio.houses.houses:
		assert_true(Hd2dCityHouseNative.shaped(rio.houses, house), "里约的屋面都换")
		assert_false(rio.houses.yards.has(Vector2i(house.x0, house.z0)), "屋不在院子上")
		if Hd2dCityHouseNative.is_long(house):
			longs += 1
		else:
			rounds += 1
	gut.p("里约长屋 %d、圆茅屋 %d、露天棚 %d" % [longs, rounds, rio.open_doors.size()])
	assert_gt(rio.open_doors.size(), 0, "部分设施不占屋")
	assert_gt(rounds, 0, "有圆茅屋")
	for key: Variant in rio.open_doors.keys():
		var door: Vector2i = key
		assert_false(rio.door_decals.has(door), "露天棚的门不贴门贴花")
		assert_false(rio.stands_on(door + Vector2i(0, -1)), "露天棚占地走不进去")
	var maracaibo: Hd2dCityGeometry = _port(54)
	assert_true(Hd2dCityHouseNative.on_stilts(maracaibo.houses), "马拉开波是高脚屋")
	for house: Hd2dCityHouses.House in maracaibo.houses.houses:
		assert_false(Hd2dCityHouseNative.shaped(maracaibo.houses, house), "高脚屋屋面照常")
