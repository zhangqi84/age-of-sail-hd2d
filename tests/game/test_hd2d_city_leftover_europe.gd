# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：docs/art/hd2d-city.md 9.28、9.42（RC-285 追问，用户 2026-12-05 选 A；RC-455 主导 12-07 范围先限北欧、南欧）：
# 北欧、南欧打开 leftover_match，紧贴某户的留存格改用那户的墙面、屋面材质。原定样例（伦敦王宫大道两侧、里斯本
# 门洞）已由 RC-457 王宫段接管，样例改用王宫区以外的残列（线 1 12-07 逐格核）。伊斯兰、奥斯曼、中、日、印不动。
extends GutTest

## 最近一次 _port 搭出的城市几何根节点。
var _root: Node3D


func _port(map_id: int, props: Dictionary = {}) -> Hd2dCityGeometry:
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
	var region: StringName = reader.culture_region("original:port:%d" % map_id)
	var geometry: Hd2dCityGeometry = Hd2dCityGeometry.new(
		map, reader.tileset(map.tileset_id), 1.0, art, region
	)
	var signs: Hd2dCitySigns = Hd2dCitySigns.new(reader.city_signs(), art)
	geometry.door_decals = Hd2dCityView.door_decals(map, signs)
	Hd2dCitySigns.bind_to(signs, geometry)
	geometry.prop_rules = props if not props.is_empty() else reader.city_props()
	_root = geometry.build()
	add_child_autofree(_root)
	return geometry


## 北欧：伦敦（港 29）(42,71) 白墙残列贴着 wall_b 户，换成那户的墙。
func test_london_strip_takes_house_look() -> void:
	var geometry: Hd2dCityGeometry = _port(29)
	if geometry == null:
		return
	var owners: Dictionary = Hd2dCityBoxes.owners(geometry)
	assert_true(owners.has(Vector2i(42, 71)), "伦敦 (42,71) 归到紧贴的那户")
	var house: Hd2dCityHouses.House = owners.get(Vector2i(42, 71))
	assert_eq(house.wall_key if house != null else "", "wall_b", "伦敦 (42,71) 换成所贴户的墙")


## RC-455（主导 12-07）：独立戳在街上的单格高柱换材质反而更扎眼（白光面方柱顶一小块瓦），这类格并进王宫段占格，
## 压成约 1.1 米带压顶石的矮墙墩（end_piers）。伦敦 (60,44)、阿姆斯特丹 (31,72)（同贴图、不贴户，原本不换）也一并处理。
func test_freestanding_columns_become_piers() -> void:
	var samples: Dictionary = {
		29: [Vector2i(60, 44)],
		33: [Vector2i(31, 72)],
		0: [Vector2i(87, 32), Vector2i(30, 36), Vector2i(6, 48), Vector2i(90, 53)],
		1: [Vector2i(57, 57)],
		8: [Vector2i(24, 43), Vector2i(36, 58), Vector2i(82, 60)]
	}
	for map_id: int in samples:
		var geometry: Hd2dCityGeometry = _port(map_id)
		if geometry == null:
			return
		var owners: Dictionary = Hd2dCityBoxes.owners(geometry)
		for cell: Vector2i in samples[map_id]:
			assert_true(geometry.houses.castle.has(cell), "港 %d %s 归王宫段（不再立留存盒体）" % [map_id, cell])
			assert_false(owners.has(cell), "港 %d %s 不再换材质" % [map_id, cell])


## 这次没开的区不变：伊斯坦布尔（港 2，奥斯曼）、麦加（港 77，伊斯兰，主导 12-07 范围先限北欧南欧）、日本（港 98）。
func test_other_regions_unchanged() -> void:
	for map_id: int in [2, 77, 98]:
		var geometry: Hd2dCityGeometry = _port(map_id)
		if geometry == null:
			return
		assert_eq(Hd2dCityBoxes.owners(geometry).size(), 0, "港 %d 不开 leftover_match" % map_id)


## 去掉某城王宫段 end_piers 的 city_props 副本。
func _without_piers(region: String, map_id: int) -> Dictionary:
	var props: Dictionary = Hd2dSceneDesc.new().city_props().duplicate(true)
	var rules: Dictionary = props["houses"]["regions"][region]["map_rules"][str(map_id)]
	var castle: Dictionary = rules["castle"]
	castle.erase("end_piers")
	return props


## 一城各户的位置、墙屋面材质与样式种子（mix）。
func _house_list(geometry: Hd2dCityGeometry) -> PackedStringArray:
	var result: PackedStringArray = []
	for house: Hd2dCityHouses.House in geometry.houses.houses:
		result.append(
			(
				"%d,%d-%d,%d %s %s %d"
				% [
					house.x0,
					house.z0,
					house.x1,
					house.z1,
					house.wall_key,
					house.roof_key,
					house.mix
				]
			)
		)
	return result


## 主导 12-07 验收口径：改墩只动目标格，其余各户的分户与样式取用逐项与不改时一致（墩格在分户之后才并进王宫段）。
## 遍历 city_props 里所有写了王宫段 end_piers 的城，不写死港号。
func test_piers_leave_houses_unchanged() -> void:
	var regions: Dictionary = Hd2dSceneDesc.new().city_props()["houses"]["regions"]
	var checked: int = 0
	for region: String in regions:
		if not regions[region] is Dictionary:
			continue
		var region_rules: Dictionary = regions[region]
		var raw: Variant = region_rules.get("map_rules", {})
		if not raw is Dictionary:
			continue
		var maps: Dictionary = raw
		for key: String in maps:
			if not maps[key] is Dictionary:
				continue
			var rules: Dictionary = maps[key]
			var found: Variant = rules.get("castle", {})
			if not found is Dictionary:
				continue
			var castle: Dictionary = found
			var piers: Array = castle.get("end_piers", [])
			if piers.is_empty():
				continue
			var map_id: int = int(key)
			var plain: Hd2dCityGeometry = _port(map_id, _without_piers(region, map_id))
			if plain == null:
				return
			var before: PackedStringArray = _house_list(plain)
			var plain_castle: int = plain.houses.castle.size()
			var piered: Hd2dCityGeometry = _port(map_id)
			assert_eq(_house_list(piered), before, "港 %d 加墩后各户不变" % map_id)
			assert_gt(piered.houses.castle.size(), plain_castle, "港 %d 墩格并进王宫段" % map_id)
			checked += 1
	assert_eq(checked, 6, "六港有墩格（里斯本、塞维利亚、热那亚、伦敦、阿姆斯特丹、伊斯坦布尔）")


## 主导 12-07：北欧、南欧只换“民居之间一格宽的窄墙”（墙类、2 米以上、所在高墙片宽或深为 1 格）；屋顶类、码头类、
## 矮盒（阿姆斯特丹锚形挂牌下、伦敦码头沿）与成片的墙都保持原材质。
func test_only_narrow_wall_strips_change() -> void:
	for map_id: int in [29, 33, 0, 1, 8]:
		var geometry: Hd2dCityGeometry = _port(map_id)
		if geometry == null:
			return
		for cell: Vector2i in Hd2dCityBoxes.owners(geometry).keys():
			assert_eq(geometry.category(cell), "wall", "港 %d %s 换材质的是墙类" % [map_id, cell])
			assert_gte(
				geometry.height(cell),
				Hd2dCityBoxes.SPREAD_MIN_HEIGHT,
				"港 %d %s 换材质的是高留存格" % [map_id, cell]
			)
			assert_true(Hd2dCityBoxes._strip(geometry, cell), "港 %d %s 是一格宽的窄墙" % [map_id, cell])


## 主导 12-07 定甲：南欧只换嵌在实心体之间的窄墙（东西或南北两侧都贴实心格，或三面以上贴），“北贴户、三面是路”的
## 独立高柱不换；北欧（leftover_freestanding）照换。原五港：南欧三港不再有换材质的格，伦敦只换 (42,71)。
func test_south_europe_only_embedded_strips() -> void:
	for map_id: int in [0, 1, 8, 3]:
		var geometry: Hd2dCityGeometry = _port(map_id)
		if geometry == null:
			return
		var owners: Dictionary = Hd2dCityBoxes.owners(geometry)
		for cell: Vector2i in owners.keys():
			assert_true(Hd2dCityBoxes._embedded(geometry, cell), "港 %d %s 嵌在实心体之间" % [map_id, cell])
			assert_false(
				Hd2dCityBoxes._joined(geometry, cell), "港 %d %s 顶面不与留存盒连成一条" % [map_id, cell]
			)
		if map_id != 3:
			assert_eq(owners.size(), 0, "港 %d 没有换材质的格" % map_id)
			continue
		for cell: Vector2i in [
			Vector2i(50, 16), Vector2i(72, 16), Vector2i(50, 33), Vector2i(72, 33)
		]:
			assert_true(Hd2dCityBoxes._joined(geometry, cell), "港 3 %s 顶面与相邻矮屋顶连成一条" % cell)
			assert_false(owners.has(cell), "港 3 %s 不换，免得屋面切成两截" % cell)
		assert_false(owners.has(Vector2i(11, 39)), "港 3 (11,39) 北贴户、三面是路，不换")
	var london: Hd2dCityGeometry = _port(29)
	if london == null:
		return
	assert_eq(Hd2dCityBoxes.owners(london).keys(), [Vector2i(42, 71)], "伦敦只换 (42,71)")
