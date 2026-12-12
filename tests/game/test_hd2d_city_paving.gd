# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：docs/art/hd2d-city.md 9.14、docs/art/hd2d-city-ground.md（用户 2026-10-26 定方案 A）。
# 城市地面分区：码头铺石、成片铺石的广场、长直路的主街、其余背街，各换一种地面材质；
# 正式贴图未到时用现有贴图代替四区的键，只核对分区。
extends GutTest

const STAND_IN: Dictionary = {
	"street": "ground_paving", "square": "ground_plaza", "quay": "quay", "back": "ground_dirt"
}


func _lisbon() -> CityMapDef:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	var path: String = directory.path_join("maps/city/000.json")
	if directory.is_empty() or not PackFiles.exists(path):
		pending("真实城市地图须设置 NEWKOUKAI2_DATA；缺数据不计为通过")
		return null
	var parsed: Variant = JSON.parse_string(PackFiles.read_text(path))
	var row: Dictionary = parsed if parsed is Dictionary else {}
	return CityMapDef.from_dict(row)


func _geometry(map: CityMapDef, maps: Array) -> Hd2dCityGeometry:
	var art: ArtResolver = ArtResolver.new()
	var reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
	var geometry: Hd2dCityGeometry = Hd2dCityGeometry.new(
		map, reader.tileset(0), 1.0, art, &"south_europe"
	)
	var rules: Dictionary = reader.city_props().duplicate(true)
	var paving: Dictionary = Hd2dSceneDesc.section(rules, "paving")
	paving["maps"] = maps
	paving["regions"] = {"south_europe": STAND_IN}
	rules["paving"] = paving
	geometry.prop_rules = rules
	return geometry


func test_lisbon_zones() -> void:
	var map: CityMapDef = _lisbon()
	if map == null:
		return
	var geometry: Hd2dCityGeometry = _geometry(map, ["0"])
	add_child_autofree(geometry.build())
	assert_eq(geometry.art_key(Vector2i(49, 30), "material"), STAND_IN["street"], "中轴大道是主街")
	assert_eq(geometry.art_key(Vector2i(40, 68), "material"), STAND_IN["quay"], "码头铺石")
	assert_eq(geometry.art_key(Vector2i(49, 13), "material"), STAND_IN["square"], "宫殿前成片铺石是广场")
	assert_eq(geometry.art_key(Vector2i(6, 30), "material"), STAND_IN["back"], "池边短路是背街")
	assert_eq(geometry.art_key(Vector2i(10, 39), "material"), "ground_grass", "离房子远的草地照映射表")
	assert_eq(geometry.art_key(Vector2i(39, 61), "material"), STAND_IN["back"], "门前墙根的草地归背街")
	assert_eq(Hd2dCityPaving.stone(geometry, Vector2i(49, 30)), 255, "主街是石材，直边加收边石")
	assert_eq(Hd2dCityPaving.stone(geometry, Vector2i(40, 68)), 255, "码头是石材")
	assert_eq(Hd2dCityPaving.stone(geometry, Vector2i(6, 30)), 0, "背街是软边")
	assert_eq(Hd2dCityPaving.stone(geometry, Vector2i(10, 39)), 0, "草地是软边")
	var counts: Dictionary = {}
	for y: int in map.height:
		for x: int in map.width:
			var key: String = geometry.art_key(Vector2i(x, y), "material")
			var seen: int = counts.get(key, 0)
			counts[key] = seen + 1
	for zone: String in STAND_IN:
		var key: String = STAND_IN[zone]
		var found: int = counts.get(key, 0)
		assert_gt(found, 40, "%s 区有成片的格" % zone)


func test_unlisted_map_keeps_table_materials() -> void:
	var map: CityMapDef = _lisbon()
	if map == null:
		return
	var geometry: Hd2dCityGeometry = _geometry(map, [])
	add_child_autofree(geometry.build())
	assert_eq(geometry.art_key(Vector2i(49, 30), "material"), "ground_dirt", "没登记的城市照映射表")
	assert_eq(geometry.art_key(Vector2i(40, 68), "material"), "ground_paving")
	assert_eq(Hd2dCityPaving.stone(geometry, Vector2i(40, 68)), 0, "没登记的城市全是软边，画面不变")
