# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：RC-131（奥托在北欧单挑，侧视取景取 hd2d:city:north_europe:mat:shutter_plank 记严格缺图；面板被盖住的根因另由线 4 修）。
# 城市按区取图只取已登记的图：本区没有就退回底色或不画，不记入严格报告；缺的 id 记在 geometry.art_gaps。
extends GutTest


func _data() -> GameData:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty() or not DirAccess.dir_exists_absolute(directory):
		pending("真实内容须设置 NEWKOUKAI2_DATA；缺数据不计为通过")
		return null
	return GameData.load_from(directory)


## 每个文化区挑第一个有城市地图、搭得出侧视取景的港口，严格模式下搭一遍，不能有城市美术的严格缺图。
func test_side_framing_in_every_region_reports_no_city_art_missing() -> void:
	var data: GameData = _data()
	if data == null:
		return
	var desc: Hd2dSceneDesc = Hd2dSceneDesc.new()
	var done: Dictionary = {}
	for port_id: int in data.ids(&"ports"):
		var port: PortDef = data.port(port_id)
		var region: StringName = desc.culture_region(port.key if port != null else "")
		if done.has(region) or data.city_map(port_id) == null:
			continue
		var state: GameState = GameState.new_game(data, 0)
		state.world.current_port_id = port_id
		var art: ArtResolver = ArtResolver.new("user://missing-data")
		art.strict = true
		var root: Node3D = Hd2dCitySideFraming.build(data, state, desc, art)
		if root == null:
			continue
		done[region] = port_id
		add_child_autofree(root)
		var city_missing: Array[String] = []
		for entry: Dictionary in art.strict_report():
			var raw: StringName = entry["id"]
			var id: String = String(raw)
			if id.begins_with("hd2d:city:"):
				city_missing.append(id)
		assert_eq(city_missing, [] as Array[String], "%s（港口 %d）城市美术不记严格缺图" % [region, port_id])
	assert_true(done.has(&"north_europe"), "北欧港口搭出了侧视取景（RC-131 现场）")
	assert_gt(done.size(), 3, "多个文化区都搭过")


func test_unregistered_texture_records_gap_without_strict_report() -> void:
	var art: ArtResolver = ArtResolver.new("user://missing-data")
	art.strict = true
	var geometry: Hd2dCityGeometry = Hd2dCityGeometry.new(
		CityMapDef.new(), {}, 1.0, art, &"north_europe"
	)
	assert_null(geometry.art_texture("mat", "no_such_material"))
	assert_true(
		geometry.art_gaps.has(&"hd2d:city:north_europe:mat:no_such_material"), "缺图记在 art_gaps"
	)
	assert_eq(art.strict_report(), [] as Array[Dictionary], "不记严格缺图")
