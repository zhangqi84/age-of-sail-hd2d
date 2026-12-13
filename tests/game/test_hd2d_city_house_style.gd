# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：主导转用户 2026-10-27，北欧按史料修正（local/ref-north-europe/README.md）：不用黑白半木构，
# 石灰木构配赭黄或粉白墙、混入红砖户（一部分阶梯山墙）与深色木板户；民居只用红褐黏土瓦，石板留给教堂、宫殿。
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
		map, reader.tileset(map.tileset_id), 1.0, art, &"north_europe"
	)
	geometry.door_decals = Hd2dCityView.door_decals(
		map, Hd2dCitySigns.new(reader.city_signs(), art)
	)
	geometry.prop_rules = reader.city_props()
	add_child_autofree(geometry.build())
	return geometry


func test_north_walls_roofs_and_stepped_gables() -> void:
	var walls: Dictionary[String, int] = {}
	var stepped: int = 0
	for id: int in range(27, 42):
		var geometry: Hd2dCityGeometry = _city(id)
		if geometry == null:
			return
		for house: Hd2dCityHouses.House in geometry.houses.houses:
			if house.kind != &"house":
				if house.kind == &"church":
					assert_eq(house.roof_key, "roof_slope_b", "教堂用石板顶")
				continue
			walls[house.wall_key] = walls.get(house.wall_key, 0) + 1
			assert_eq(house.roof_key, "roof_slope_a", "民居用红褐黏土瓦")
			if house.wall_key == "timber":
				assert_true(house.notches.is_empty(), "开设施门的户不用深色木板墙")
			if house.stepped:
				stepped += 1
				assert_eq(house.wall_key, "wall_b", "阶梯山墙只做红砖户")
				assert_false(house.ridge_x, "阶梯山墙只做山墙朝街的户")
	gut.p("北欧 15 港墙体 %s 阶梯山墙 %d" % [walls, stepped])
	for key: String in ["wall_a", "wall_b", "timber"]:
		var count: int = walls.get(key, 0)
		assert_gt(count, 0, "北欧有 %s 户" % key)
	assert_gt(stepped, 0, "有阶梯山墙")


func test_step_tops_rise_above_roof() -> void:
	var house: Hd2dCityHouses.House = Hd2dCityHouses.House.new()
	house.eave = 6.0
	house.slope = 1.0
	var length: float = 5.0
	var stops: Array[float] = Hd2dCityHouseStyle.step_stops(length)
	assert_gt(stops.size(), 0, "分成几级")
	var edge: float = Hd2dCityHouseStyle.step_top(house, length, 0.1)
	var middle: float = Hd2dCityHouseStyle.step_top(house, length, length * 0.5)
	assert_gt(middle, edge, "中间最高")
	assert_gt(middle, house.eave + house.slope * length * 0.5, "顶级高出屋脊")


func test_north_door_notches_repainted_with_street_ground() -> void:
	var geometry: Hd2dCityGeometry = _city(33)
	if geometry == null:
		return
	var repainted: Dictionary = Hd2dCityPaving.zones(geometry)
	assert_true(
		repainted.has(Vector2i(63, 44)) and repainted.has(Vector2i(64, 44)),
		"阿姆斯特丹府邸门洞凹口改铺街面砖，不露出 wall_a 墙面材质"
	)
