# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：docs/art/hd2d-city.md 9.40（房屋整体压低，用户 2026-11-08 定）：所有房屋高度乘 0.8，
# 一层檐口从图块墙高 3.2 米起，每层加 2.4 米；门、窗台、挂牌按人的尺寸不变，门顶仍低于檐口。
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


func test_tileset_box_heights_lowered() -> void:
	var reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
	var expected: Dictionary = {
		"wall": 3.2, "door": 3.2, "window": 3.2, "sign": 3.2, "arch": 2.8, "roof": 4.4
	}
	for group: int in range(7):
		var table: Dictionary = reader.tileset(group)
		var tiles: Array = []
		var raw: Variant = table.get("tiles", [])
		if raw is Array:
			tiles = raw
		assert_gt(tiles.size(), 0, "组 %d 有图块表" % group)
		for tile: Variant in tiles:
			var row: Dictionary = {}
			if tile is Dictionary:
				row = tile
			var category: String = Hd2dSceneDesc.text(row, "category", "")
			if not expected.has(category):
				continue
			var height: float = Hd2dSceneDesc.number(row, "height", 0.0)
			if category == "wall" and height < 2.0:
				continue
			var want: float = expected[category]
			assert_almost_eq(height, want, 0.001, "组 %d %s 图块高" % [group, category])


func test_lisbon_houses_lowered() -> void:
	var map: CityMapDef = _lisbon()
	if map == null:
		return
	var art: ArtResolver = ArtResolver.new("user://missing-data")
	var reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
	var geometry: Hd2dCityGeometry = Hd2dCityGeometry.new(
		map, reader.tileset(0), 1.0, art, &"south_europe"
	)
	geometry.door_decals = Hd2dCityView.door_decals(
		map, Hd2dCitySigns.new(reader.city_signs(), art)
	)
	geometry.prop_rules = reader.city_props()
	add_child_autofree(geometry.build())
	var checked: int = 0
	for house: Hd2dCityHouses.House in geometry.houses.houses:
		if house.kind != &"house":
			continue
		checked += 1
		var low: float = 3.2 + (house.storeys - 1) * 2.4
		assert_between(house.eave, low, low + 0.41, "檐口从 3.2 米起交错 0.4，每层加 2.4 米")
		var door_top: float = geometry.houses.door_top_of(house)
		assert_lt(door_top + 0.5, house.eave, "门楣上留墙 %d,%d" % [house.x0, house.z0])
		var span: float = (house.wz1 - house.wz0) if house.ridge_x else (house.wx1 - house.wx0)
		var ridge_height: float = house.eave + house.slope * span * 0.5
		if house.storeys == 1:
			assert_lte(ridge_height, 5.5, "一层屋脊不超过 5.5 米 %d,%d" % [house.x0, house.z0])
	assert_gt(checked, 20, "里斯本全城分户民居")
