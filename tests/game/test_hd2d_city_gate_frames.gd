# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：主导 2026-11-21 A2 城市帧 3 重核：悬停描边写死 2.7×3.3 米，比石拱门贴花窄、拱形对不上；搭城时记下
# 设施石拱门贴花的实际外框（Hd2dCityHouses.gate_frames），描边按它画。
extends GutTest


func test_lisbon_gate_frames_recorded() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	var path: String = directory.path_join("maps/city/000.json")
	if directory.is_empty() or not PackFiles.exists(path):
		pending("真实城市地图须设置 NEWKOUKAI2_DATA；缺数据不计为通过")
		return
	var parsed: Variant = JSON.parse_string(PackFiles.read_text(path))
	var row: Dictionary = parsed if parsed is Dictionary else {}
	var map: CityMapDef = CityMapDef.from_dict(row)
	var reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
	var art: ArtResolver = ArtResolver.new()
	var geometry: Hd2dCityGeometry = Hd2dCityGeometry.new(
		map, reader.tileset(map.tileset_id), 1.0, art, &"south_europe"
	)
	# 同城市视图：设施门贴石拱门 door_gate（Hd2dCityView.door_decals）。
	var sign_maker: Hd2dCitySigns = Hd2dCitySigns.new(reader.city_signs(), art)
	geometry.door_decals = Hd2dCityView.door_decals(map, sign_maker)
	Hd2dCitySigns.bind_to(sign_maker, geometry)
	geometry.prop_rules = reader.city_props()
	add_child_autofree(geometry.build())
	var frames: Dictionary[Vector2i, Vector2] = geometry.houses.gate_frames
	assert_gt(frames.size(), 0, "里斯本搭城后记下石拱门外框")
	for door: Vector2i in frames:
		var size: Vector2 = frames[door]
		assert_between(size.x, 1.5, 4.5, "门 %s 外框宽（米）" % door)
		assert_between(size.y, 2.0, 6.0, "门 %s 外框高（米）" % door)
		assert_eq(CityMapRules.door_at(map, door) >= 0, true, "门 %s 是地图上的门" % door)
