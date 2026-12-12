# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：docs/architecture/hd2d.md §11.4 V2-B（CitySideFraming：剧情直接单挑用当前港口的一段侧视取景；
# 里斯本严格模式不缺图；不在港内时返回空，由单挑视图退回甲板）。
extends GutTest


func _data() -> GameData:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty() or not DirAccess.dir_exists_absolute(directory):
		pending("真实内容须设置 NEWKOUKAI2_DATA；缺数据不计为通过")
		return null
	return GameData.load_from(directory)


func _state(data: GameData, port_id: int) -> GameState:
	var state: GameState = GameState.new_game(data, 0)
	state.world.current_port_id = port_id
	return state


func test_lisbon_side_framing_builds_street_without_missing_art() -> void:
	var data: GameData = _data()
	if data == null:
		return
	var art: ArtResolver = ArtResolver.new("user://missing-data")
	art.strict = true
	var root: Node3D = Hd2dCitySideFraming.build(data, _state(data, 0), Hd2dSceneDesc.new(), art)
	assert_not_null(root, "在里斯本时搭出侧视取景")
	if root == null:
		return
	add_child_autofree(root)
	var region: StringName = root.get_meta(&"region")
	assert_eq(region, &"south_europe")
	var missing: Array = art.strict_report()
	assert_eq(missing, [], "里斯本侧视取景严格模式不缺图")
	var street: Node3D = root.get_node("Street")
	assert_true(street.has_node("CityGeometry"), "背景建筑")
	assert_false(street.has_node("Signs"), "RC-359：单挑街景不建设施挂牌（牌面会被顶栏挡住，只露金色下沿）")


func test_fight_cell_is_harbor_entry_feet_row_and_front_rows_are_flat() -> void:
	var data: GameData = _data()
	if data == null:
		return
	var map: CityMapDef = data.city_map(0)
	var spot: Vector2i = Hd2dCitySideFraming.fight_cell(map)
	var walk: CityWalkState = CityWalkRules.enter(map, 0)
	assert_eq(spot, walk.camera + walk.relative + Vector2i(0, 1), "进港站位人物的左脚格")
	var origin: Vector2i = (
		spot - Vector2i(Hd2dCitySideFraming.HALF_WIDTH, Hd2dCitySideFraming.ROWS_BEHIND)
	)
	var part: CityMapDef = Hd2dCitySideFraming.crop(map, spot, origin)
	assert_eq(part.height, Hd2dCitySideFraming.ROWS_BEHIND + Hd2dCitySideFraming.ROWS_FRONT + 1)
	var geometry: Hd2dCityGeometry = Hd2dCityGeometry.new(
		part, Hd2dSceneDesc.new().tileset(0), 1.0, null
	)
	var local: Vector2i = spot - origin
	for y: int in range(local.y, part.height):
		for x: int in part.width:
			assert_false(geometry.is_solid(Vector2i(x, y)), "单挑行及以南不立盒体 (%d,%d)" % [x, y])
	assert_false(geometry.is_solid(local), "左脚格")
	assert_false(geometry.is_solid(local + Vector2i(1, 0)), "右脚格")
	var harbor: bool = false
	for door: Dictionary in part.doors:
		harbor = harbor or door["building_id"] == Hd2dCitySideFraming.HARBOR_BUILDING
	assert_true(harbor, "港务所门在取景段内")


func test_returns_null_outside_port() -> void:
	var data: GameData = _data()
	if data == null:
		return
	var art: ArtResolver = ArtResolver.new("user://missing-data")
	var at_sea: GameState = _state(data, -1)
	assert_null(Hd2dCitySideFraming.build(data, at_sea, Hd2dSceneDesc.new(), art), "不在港内")
	assert_null(Hd2dCitySideFraming.build(null, at_sea, Hd2dSceneDesc.new(), art))


func test_every_port_with_city_map_builds_side_framing() -> void:
	var data: GameData = _data()
	if data == null:
		return
	var art: ArtResolver = ArtResolver.new("user://missing-data")
	var reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
	var built: int = 0
	for port_id: int in 130:
		if data.city_map(port_id) == null:
			continue
		var root: Node3D = Hd2dCitySideFraming.build(data, _state(data, port_id), reader, art)
		assert_not_null(root, "港 %d" % port_id)
		if root != null:
			built += 1
			root.free()
	assert_eq(built, 130, "130 港都能搭出侧视取景")
