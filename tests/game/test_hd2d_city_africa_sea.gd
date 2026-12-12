# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：docs/art/hd2d-city.md 9.36、9.38。非洲 15 港、南洋 8 港按 1520 年代面貌分八类样式（用户 2026-11-07 认可四个代表港后推广）：
# 斯瓦希里平顶、萨赫勒泥砖、西非村落、非洲与南洋葡属据点、非洲与南洋早期据点、南洋高脚村。
extends GutTest

const AFRICA: Array[int] = [57, 58, 59, 60, 61, 62, 63, 64, 65, 66, 67, 68, 69, 70, 71]
const SOUTHEAST_ASIA: Array[int] = [84, 86, 87, 88, 89, 90, 91, 93]

## _port 最近一次建出的场景根。
var _root: Node3D = null


func _port(map_id: int, region: StringName) -> Hd2dCityGeometry:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	var path: String = directory.path_join("maps/city/%03d.json" % map_id)
	if directory.is_empty() or not FileAccess.file_exists(path):
		pending("真实城市地图须设置 NEWKOUKAI2_DATA；缺数据不计为通过")
		return null
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var row: Dictionary = parsed if parsed is Dictionary else {}
	var map: CityMapDef = CityMapDef.from_dict(row)
	var art: ArtResolver = ArtResolver.new()
	var reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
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


## 民居（不含教堂、官署）的屋面键计数。
func _roofs(geometry: Hd2dCityGeometry) -> Dictionary[String, int]:
	var counts: Dictionary[String, int] = {}
	for house: Hd2dCityHouses.House in geometry.houses.houses:
		if house.kind == &"house":
			counts[house.roof_key] = counts.get(house.roof_key, 0) + 1
	return counts


## 23 港都分了户，每户的墙面、屋面贴图在本区都有（发布包严格模式不读别区的图，缺图会记进报告）。
func test_every_port_builds_houses_with_own_region_art() -> void:
	var art: ArtResolver = ArtResolver.new()
	for map_id: int in AFRICA + SOUTHEAST_ASIA:
		var region: StringName = &"africa" if AFRICA.has(map_id) else &"southeast_asia"
		var geometry: Hd2dCityGeometry = _port(map_id, region)
		if geometry == null:
			return
		var count: int = geometry.houses.houses.size()
		assert_true(count >= 3, "港 %d 分了户（%d 户）" % [map_id, count])
		for house: Hd2dCityHouses.House in geometry.houses.houses:
			for key: String in [house.wall_key, house.roof_key]:
				var id: StringName = StringName("hd2d:city:%s:mat:%s" % [region, key])
				if art.asset_path(id, &"hd2d").is_empty():
					fail_test("港 %d 缺 %s" % [map_id, id])
					return


func test_styles_match_their_classes() -> void:
	# 斯瓦希里（蒙巴萨）平顶；西非村落（巴瑟斯特）茅草顶；南洋高脚村（班达）亚答顶；马六甲以红瓦为主。
	var cases: Array[Array] = [
		[69, &"africa", "roof_flat"],
		[63, &"africa", "roof_thatch"],
		[88, &"southeast_asia", "roof_palm"],
	]
	for case: Array in cases:
		var map_id: int = case[0]
		var region: StringName = case[1]
		var key: String = case[2]
		var geometry: Hd2dCityGeometry = _port(map_id, region)
		if geometry == null:
			return
		var roofs: Dictionary[String, int] = _roofs(geometry)
		gut.p("港 %d 民居屋面 %s" % [map_id, roofs])
		assert_eq(roofs.keys(), [key], "港 %d 民居全是 %s" % [map_id, key])
	var malacca: Hd2dCityGeometry = _port(86, &"southeast_asia")
	if malacca == null:
		return
	var roofs: Dictionary[String, int] = _roofs(malacca)
	gut.p("马六甲民居屋面 %s" % roofs)
	var tile: int = roofs.get("roof_tile", 0)
	var palm: int = roofs.get("roof_palm", 0)
	assert_gt(tile, palm, "马六甲红瓦多于亚答顶")


## 西非村落（比绍 60、巴瑟斯特 63）的植被格与院子林子改栽猴面包树低模，不再立像素公告板（9.37）。
func test_west_african_villages_plant_baobab_models() -> void:
	for map_id: int in [60, 63]:
		var geometry: Hd2dCityGeometry = _port(map_id, &"africa")
		if geometry == null:
			return
		var species: Dictionary[String, int] = {}
		for spot: Array in geometry.tree_spots:
			var kind: String = spot[3]
			species[kind] = species.get(kind, 0) + 1
		gut.p("港 %d 树种 %s" % [map_id, species])
		var baobabs: int = species.get("baobab", 0)
		assert_gt(baobabs, 0, "港 %d 栽了猴面包树" % map_id)
		var flora: Node = _root.find_child("Flora", true, false)
		var boards: int = 0 if flora == null else flora.get_child_count()
		assert_eq(boards, 0, "港 %d 不再立植被公告板" % map_id)


## 西非村落（比绍 60）按 16 世纪初当地做法（9.38）：民居墙全是抹平红土泥墙，原版画的门换成木板门或草帘门，
## 墙脚一圈深色泥基（Houses_wall_wall_mud_base 网格）。
func test_west_african_village_uses_mud_walls_and_plinth() -> void:
	var geometry: Hd2dCityGeometry = _port(60, &"africa")
	if geometry == null:
		return
	var doors: Dictionary[String, int] = {}
	for house: Hd2dCityHouses.House in geometry.houses.houses:
		if house.kind == &"house":
			assert_true(house.wall_key.begins_with("wall_mud_"), "民居墙 %s" % house.wall_key)
		for raw: Variant in house.door_keys.values():
			var key: String = raw
			doors[key] = doors.get(key, 0) + 1
	gut.p("比绍门贴花 %s" % doors)
	for key: String in doors:
		assert_has(["door_plank_single", "door_mat"], key, "门贴花 %s" % key)
	var plinth: Array[Node] = _root.find_children("Houses_wall_wall_mud_base*", "", true, false)
	assert_gt(plinth.size(), 0, "墙脚有泥基")
