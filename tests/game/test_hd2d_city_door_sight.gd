# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：主导转用户 2026-10-27：北欧屋顶陡高，游玩镜头里门前的屋顶挡住门和挂牌（29 港 b4、b8，33 港 b4、b6、b7、b10），
# 合入前先修。Hd2dCityDoorSight：门南边挡住门与挂牌的户，屋面不高过 44° 镜头从挂牌板顶拉出的视线。
extends GutTest


func _map(id: int) -> CityMapDef:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	var path: String = directory.path_join("maps/city/%03d.json" % id)
	if directory.is_empty() or not PackFiles.exists(path):
		pending("真实城市地图须设置 NEWKOUKAI2_DATA；缺数据不计为通过")
		return null
	var parsed: Variant = JSON.parse_string(PackFiles.read_text(path))
	var row: Dictionary = parsed if parsed is Dictionary else {}
	return CityMapDef.from_dict(row)


func _built(map: CityMapDef, rules: Dictionary) -> Hd2dCityGeometry:
	var art: ArtResolver = ArtResolver.new("user://missing-data")
	var reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
	var geometry: Hd2dCityGeometry = Hd2dCityGeometry.new(
		map, reader.tileset(map.tileset_id), 1.0, art, &"north_europe"
	)
	geometry.door_decals = Hd2dCityView.door_decals(
		map, Hd2dCitySigns.new(reader.city_signs(), art)
	)
	geometry.prop_rules = rules
	add_child_autofree(geometry.build())
	return geometry


func _sight(rules: Dictionary) -> Dictionary:
	var houses: Dictionary = Hd2dCityHouseStyle.house_rules(
		Hd2dSceneDesc.section(rules, "houses"), &"north_europe", 0
	)
	return Hd2dSceneDesc.section(houses, "door_sight")


func test_north_doors_are_not_hidden_by_roofs() -> void:
	var rules: Dictionary = Hd2dSceneDesc.new().city_props()
	var sight: Dictionary = _sight(rules)
	assert_true(Hd2dSceneDesc.flag(sight, "enabled", false), "北欧启用门前视线")
	for id: int in range(27, 42):
		var map: CityMapDef = _map(id)
		if map == null:
			return
		var geometry: Hd2dCityGeometry = _built(map, rules)
		assert_gt(geometry.houses.houses.size(), 0, "港 %d 搭了户" % id)
		for raw: Variant in geometry._door_faces:
			var face: Vector2i = raw
			var over: float = Hd2dCityDoorSight.worst(
				geometry.houses.houses, face, geometry.cell_size, sight
			)
			if over > 0.01:
				gut.p("港 %d 门 %s 屋脊超出视线 %.2f 米" % [id, face, over])
			assert_lte(over, 0.01, "港 %d 门 %s 前的屋顶不挡门和挂牌" % [id, face])


func test_without_rule_some_doors_were_hidden() -> void:
	var rules: Dictionary = Hd2dSceneDesc.new().city_props().duplicate(true)
	var sight: Dictionary = _sight(rules)
	var map: CityMapDef = _map(33)
	if map == null:
		return
	var regions: Dictionary = Hd2dSceneDesc.section(
		Hd2dSceneDesc.section(rules, "houses"), "regions"
	)
	var north: Dictionary = Hd2dSceneDesc.section(regions, "north_europe")
	var off: Dictionary = Hd2dSceneDesc.section(north, "door_sight")
	off["enabled"] = false
	var geometry: Hd2dCityGeometry = _built(map, rules)
	var hidden: int = 0
	for raw: Variant in geometry._door_faces:
		var face: Vector2i = raw
		if Hd2dCityDoorSight.worst(geometry.houses.houses, face, geometry.cell_size, sight) > 0.5:
			hidden += 1
	gut.p("关掉门前视线时港 33 被屋顶挡住的门：%d" % hidden)
	assert_gt(hidden, 0, "原规则下确有门被屋顶挡住（这条规则有作用）")
