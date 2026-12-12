# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：RC-051 第二轮 c（用户 2026-11-22：伊斯坦布尔“再改一轮地面和空墙”；主导硬约束：补的窗不能像贴纸——窗台对齐
# 同户已有窗、大小一致、间隔均匀，拿不准的墙不补；只在奥斯曼、伊斯兰区生效，其他文化区窗数不变）：
# 成簇两端朝街的侧墙按同户正面各排补窗（Hd2dCitySideWindows）。
extends GutTest


func _city(id: int) -> Hd2dCityGeometry:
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
	geometry.prop_rules = reader.city_props()
	add_child_autofree(geometry.build())
	return geometry


## 本户两侧补的窗（侧墙局部坐标）与正面窗位。
func _sides(mesh: Hd2dCityHouseMesh, house: Hd2dCityHouses.House) -> Array:
	var front: Array[Dictionary] = Hd2dCityGatePorch.keep_windows(
		mesh, house, mesh._window_layout(house)
	)
	return [
		front,
		Hd2dCitySideWindows.layout(mesh, house, -1, front),
		Hd2dCitySideWindows.layout(mesh, house, 1, front)
	]


## 伊斯坦布尔、特拉布宗：有侧墙补了窗；补的窗窗台高与尺寸都取自同户正面某一排，离墙角不少于 0.6 米，
## 各排共用列位（每列的窗数等于正面的排数），只出现在朝街、簇外沿、民居的侧墙上。
func test_ottoman_side_windows_follow_front_rows() -> void:
	for id: int in [2, 25]:
		var geometry: Hd2dCityGeometry = _city(id)
		if geometry == null:
			return
		var mesh: Hd2dCityHouseMesh = Hd2dCityHouseMesh.new(geometry.houses)
		var walls: int = 0
		for house: Hd2dCityHouses.House in geometry.houses.houses:
			var found: Array = _sides(mesh, house)
			var front: Array[Dictionary] = found[0]
			var rows: Dictionary = {}
			for window: Dictionary in front:
				var hole: Rect2 = window["hole"]
				rows[snappedf(hole.position.y, 0.01)] = hole.size
			for index: int in [1, 2]:
				var side: int = -1 if index == 1 else 1
				var windows: Array[Dictionary] = found[index]
				if windows.is_empty():
					continue
				walls += 1
				var open: bool = house.west_open if side < 0 else house.east_open
				assert_true(open and house.kind == &"house", "只补簇外沿民居的侧墙")
				assert_true(Hd2dCitySideWindows.faces_street(mesh, house, side), "侧墙朝街")
				assert_eq(windows.size() % rows.size(), 0, "各排共用列位")
				for window: Dictionary in windows:
					var hole: Rect2 = window["hole"]
					var sill: float = snappedf(hole.position.y, 0.01)
					assert_true(rows.has(sill), "窗台对齐正面某一排")
					var size: Vector2 = rows.get(sill, Vector2.ZERO)
					assert_eq(hole.size, size, "窗洞与同排正面窗一样大")
					var along: Vector2 = Vector2(hole.position.x, hole.end.x) * float(side) * -1.0
					var low: float = minf(along.x, along.y)
					var high: float = maxf(along.x, along.y)
					assert_true(low >= house.wz0 + 0.6 - 0.001, "离北墙角不少于 0.6 米")
					assert_true(high <= house.wz1 - 0.6 + 0.001, "离南墙角不少于 0.6 米")
		gut.p("NK2_SIDE 港 %d 补窗侧墙 %d 面" % [id, walls])
		assert_gt(walls, 0, "港 %d 有侧墙补了窗" % id)


## 其他文化区（里斯本、阿尔及尔平顶伊斯兰样式）不补侧墙窗：窗数与改前一致。
func test_other_styles_unchanged() -> void:
	for id: int in [0, 4]:
		var geometry: Hd2dCityGeometry = _city(id)
		if geometry == null:
			return
		var mesh: Hd2dCityHouseMesh = Hd2dCityHouseMesh.new(geometry.houses)
		var added: int = 0
		for house: Hd2dCityHouses.House in geometry.houses.houses:
			var found: Array = _sides(mesh, house)
			var west: Array[Dictionary] = found[1]
			var east: Array[Dictionary] = found[2]
			added += west.size() + east.size()
		assert_eq(added, 0, "港 %d 不补侧墙窗" % id)
		assert_true(
			Hd2dSceneDesc.section(geometry.houses.spec, "side_windows").is_empty(),
			"港 %d 的分户规则没有 side_windows" % id
		)


## 侧墙坐标系：正面画法里墙面 z = wz1 上沿墙 u 处的点，西墙落在 x = wx0、z = u，东墙落在 x = wx1、z = -u；
## 往里（z 减小）是往屋里。
func test_frame_maps_front_plane_onto_side_walls() -> void:
	var house: Hd2dCityHouses.House = Hd2dCityHouses.House.new()
	house.wx0 = 10.0
	house.wx1 = 14.0
	house.wz0 = 20.0
	house.wz1 = 25.0
	var west: Transform3D = Hd2dCitySideWindows.frame(house, -1)
	assert_almost_eq(
		west * Vector3(22.0, 1.5, 25.0), Vector3(10.0, 1.5, 22.0), Vector3.ONE * 0.001, "西墙面上的点"
	)
	assert_almost_eq(
		west * Vector3(22.0, 1.5, 24.7), Vector3(10.3, 1.5, 22.0), Vector3.ONE * 0.001, "西墙往里"
	)
	var east: Transform3D = Hd2dCitySideWindows.frame(house, 1)
	assert_almost_eq(
		east * Vector3(-22.0, 1.5, 25.0), Vector3(14.0, 1.5, 22.0), Vector3.ONE * 0.001, "东墙面上的点"
	)
	assert_almost_eq(
		east * Vector3(-22.0, 1.5, 24.7), Vector3(13.7, 1.5, 22.0), Vector3.ONE * 0.001, "东墙往里"
	)
	var windows: Array[Dictionary] = [{"hole": Rect2(-23.0, 1.0, 0.8, 1.2)}]
	var holes: Array[Rect2] = Hd2dCitySideWindows.wall_holes(1, house, windows)
	assert_almost_eq(holes[0].position, Vector2(2.2, 1.0), Vector2.ONE * 0.001, "东墙窗洞从 wz0 量起")
	assert_eq(holes[0].size, Vector2(0.8, 1.2), "窗洞大小不变")
