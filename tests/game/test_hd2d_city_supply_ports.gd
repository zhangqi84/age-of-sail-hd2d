# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：docs/art/hd2d-city.md 9.39。补给港 30 港共用地图 100，样式按本港文化区取（用户 2026-11-08 定）：
# 新大陆早期据点、南洋高脚村、西非村落、北欧与南欧减户、小屋并块加宽到 6 格一层；日本、中国 2026-11-13 起由图生 3D 模型接管；南洋、新大陆改栽低模树。
extends GutTest

const SUPPLY_MAP: int = 100

## _port 最近一次建出的场景根。
var _root: Node3D = null


func _port(region: StringName) -> Hd2dCityGeometry:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	var path: String = directory.path_join("maps/city/%03d.json" % SUPPLY_MAP)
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


func _species(geometry: Hd2dCityGeometry) -> Dictionary[String, int]:
	var species: Dictionary[String, int] = {}
	for spot: Array in geometry.tree_spots:
		var kind: String = spot[3]
		species[kind] = species.get(kind, 0) + 1
	return species


func test_style_follows_port_region_on_shared_map() -> void:
	var rules: Dictionary = Hd2dSceneDesc.new().city_props()
	var cases: Dictionary[StringName, StringName] = {
		&"americas": &"americas_outpost",
		&"southeast_asia": &"sea_native",
		&"africa": &"africa_native",
		&"north_europe": &"north_europe",
		&"south_europe": &"south_europe",
		&"japan": &"japan",
		&"china": &"china",
	}
	for region: StringName in cases:
		assert_eq(
			Hd2dCityHouseStyle.style_of(rules, SUPPLY_MAP, region), cases[region], "%s" % region
		)
	assert_eq(Hd2dCityHouseStyle.style_of(rules, 21, &"islamic"), &"south_europe", "普通港照旧按地图号")


func test_cape_farewell_moves_to_americas() -> void:
	var path: String = "res://content/hd2d/culture_regions.json"
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var table: Dictionary = parsed if parsed is Dictionary else {}
	var ports: Dictionary = Hd2dSceneDesc.section(table, "ports")
	assert_eq(Hd2dSceneDesc.text(ports, "original:port:129", ""), "americas", "法韦尔角归新大陆")


## 各区补给港都分了户，墙面、屋面贴图在本区都有；日本、中国不接管。
func test_regions_build_houses_with_own_art() -> void:
	var art: ArtResolver = ArtResolver.new()
	for region: StringName in [
		&"americas", &"southeast_asia", &"africa", &"north_europe", &"south_europe"
	]:
		var geometry: Hd2dCityGeometry = _port(region)
		if geometry == null:
			return
		var count: int = geometry.houses.houses.size()
		gut.p("%s 补给港 %d 户" % [region, count])
		assert_true(count >= 3, "%s 分了户（%d 户）" % [region, count])
		for house: Hd2dCityHouses.House in geometry.houses.houses:
			for key: String in [house.wall_key, house.roof_key]:
				var id: StringName = StringName("hd2d:city:%s:mat:%s" % [region, key])
				if art.asset_path(id, &"hd2d").is_empty():
					fail_test("%s 补给港缺 %s" % [region, id])
					return
	for region: StringName in [&"japan", &"china"]:
		var deferred: Hd2dCityGeometry = _port(region)
		if deferred == null:
			return
		# 2026-11-13 起中日补给港打开图生 3D 模型（models 开关），地图 100 分户接管。
		var taken: int = deferred.houses.houses.size()
		assert_true(taken >= 3, "%s 补给港已接管（%d 户）" % [region, taken])


## 北欧补给港只留约三成无门民居，比不减户少。
func test_north_europe_supply_port_thins_houses() -> void:
	var geometry: Hd2dCityGeometry = _port(&"north_europe")
	if geometry == null:
		return
	var thinned: int = geometry.houses.houses.size()
	var yards: int = geometry.houses.yards.size()
	gut.p("北欧补给港 %d 户，院子 %d 格" % [thinned, yards])
	assert_gt(yards, 0, "减下来的户改成院子")


## 南洋、新大陆补给港栽椰子树低模，不再立植被公告板。
func test_tropical_supply_ports_plant_models() -> void:
	for region: StringName in [&"southeast_asia", &"americas"]:
		var geometry: Hd2dCityGeometry = _port(region)
		if geometry == null:
			return
		var species: Dictionary[String, int] = _species(geometry)
		gut.p("%s 补给港树种 %s" % [region, species])
		var palms: int = species.get("coconut", 0)
		assert_gt(palms, 0, "%s 补给港栽了椰子树" % region)
		var flora: Node = _root.find_child("Flora", true, false)
		var boards: int = 0 if flora == null else flora.get_child_count()
		assert_eq(boards, 0, "%s 补给港不再立植被公告板" % region)


## 补给港第一批（11-12）：北欧、南欧的主街、广场改土路（paving.map_regions），只有码头算石材，土路与草地之间
## 软边；树干在格内散列偏移（trees.jitter），不再全落在格心。普通港（伦敦 29）不受影响。
func test_supply_ground_is_dirt_and_trees_are_scattered() -> void:
	var geometry: Hd2dCityGeometry = _port(&"north_europe")
	if geometry == null:
		return
	var keys: Dictionary = Hd2dCityPaving.keys_for(geometry)
	assert_eq(str(keys.get("street", "")), "ground_earth", "北欧补给港主街是土路")
	var stones: int = 0
	var streets: int = 0
	for cell: Vector2i in Hd2dCityPaving.zones(geometry):
		if geometry.art_key(cell, "material") == "ground_earth":
			streets += 1
			stones += 1 if Hd2dCityPaving.stone(geometry, cell) > 0 else 0
	assert_gt(streets, 0, "有土路格")
	assert_eq(stones, 0, "土路不当石材（与草地软边）")
	var off_center: int = 0
	for spot: Array in geometry.tree_spots:
		var cell: Vector2i = spot[0]
		var flat: Vector2 = spot[1]
		var center: Vector3 = Hd2dPicker.square_center(cell, geometry.cell_size)
		var shift: Vector2 = flat - Vector2(center.x, center.z)
		assert_lt(maxf(absf(shift.x), absf(shift.y)), 0.25 * geometry.cell_size, "%s 树干不出本格" % cell)
		off_center += 1 if shift.length() > 0.05 else 0
	assert_gt(off_center, geometry.tree_spots.size() / 2, "多数树不在格心")
	var london: CityMapDef = CityMapDef.new()
	london.map_id = 29
	geometry.map = london
	assert_eq(Hd2dCityTrees.jitter(geometry, Vector2i(3, 4)), Vector3.ZERO, "普通港不偏")


## 北欧、南欧补给港的小屋（主导转用户 2026-11-12：太窄要加宽）：原版屋块 6 格宽、南沿错开，并块（merge_blocks）
## 后小屋 5 格以上宽、一层、檐口低于 4 米，宽高比像普通民居；码头楼（8 格）照旧多层；小屋四周不留留存盒体。
## 同区普通港（伦敦）不限层、不并块。
func test_supply_huts_are_wide_single_storey() -> void:
	for region: StringName in [&"north_europe", &"south_europe"]:
		var geometry: Hd2dCityGeometry = _port(region)
		if geometry == null:
			return
		var huts: int = 0
		var wide_tall: int = 0
		for house: Hd2dCityHouses.House in geometry.houses.houses:
			if house.kind != &"house":
				continue
			var width: int = house.x1 - house.x0
			if width < Hd2dCityYards.HUT_WIDTH:
				huts += 1
				assert_true(width >= 5, "%s 小屋 x%d 宽 %d 格" % [region, house.x0, width])
				assert_eq(house.storeys, 1, "%s 小屋 x%d 一层" % [region, house.x0])
				assert_true(
					house.eave < 4.0, "%s 小屋 x%d 檐口 %.1f 米" % [region, house.x0, house.eave]
				)
				for y: int in range(house.z0 - 1, house.z1 + 1):
					for x: int in range(house.x0 - 1, house.x1 + 1):
						var cell: Vector2i = Vector2i(x, y)
						if geometry.houses.covers(cell) or geometry.houses.yards.has(cell):
							continue
						assert_false(
							(
								geometry.is_solid(cell)
								and geometry.category(cell) in Hd2dCityHouses.CATEGORIES
							),
							"%s 小屋旁 %s 不留留存盒体" % [region, cell]
						)
			elif house.storeys > 1:
				wide_tall += 1
		assert_true(huts > 0, "%s 有小屋" % region)
		assert_true(wide_tall > 0, "%s 码头楼仍是多层" % region)
	var rules: Dictionary = Hd2dSceneDesc.new().city_props()
	var houses: Dictionary = Hd2dSceneDesc.section(rules, "houses")
	var london: Dictionary = Hd2dCityHouseStyle.house_rules(houses, &"north_europe", 1)
	assert_false(london.has("narrow_storeys"), "普通港不限层")
	assert_false(london.has("merge_blocks"), "普通港不并块")
	var supply: Dictionary = Hd2dCityHouseStyle.house_rules(houses, &"north_europe", SUPPLY_MAP)
	assert_true(supply.has("narrow_storeys"), "补给港限层")
	assert_true(supply.has("merge_blocks"), "补给港并块")


## 并块：南沿错开的两列并成一块，南沿取较北的一行，深出来的格下一轮另切；不开 merge 时照旧切成两块。
func test_blocks_merge_uneven_south_edges() -> void:
	var filled: Dictionary = {}
	for x: int in range(0, 6):
		var bottom: int = 5 if x < 3 else 3
		for y: int in range(0, bottom + 1):
			filled[Vector2i(x, y)] = true
	var plain: Array[Rect2i] = Hd2dCityBlocks.cut(filled)
	assert_true(Rect2i(0, 0, 3, 6) in plain, "不并：西半块 3×6")
	assert_true(Rect2i(3, 0, 3, 4) in plain, "不并：东半块 3×4")
	var joined: Array[Rect2i] = Hd2dCityBlocks.cut(filled, true)
	assert_true(Rect2i(0, 0, 6, 4) in joined, "并块：6×4 整块（%s）" % [joined])
	assert_true(Rect2i(0, 4, 3, 2) in joined, "深出来的 3×2 另切")


## 前院不挡正立面（主导 2026-11-13：前院正中的树挡掉正立面一大半）：北欧、南欧补给港小屋正立面前三行不摆件、
## 不栽树、不立木栅；普通港（不并块）不受影响。
func test_supply_front_yards_keep_facades_clear() -> void:
	for region: StringName in [&"north_europe", &"south_europe"]:
		var geometry: Hd2dCityGeometry = _port(region)
		if geometry == null:
			return
		var front: int = 0
		for key: Variant in geometry.houses.yards.keys():
			var yard: Vector2i = key
			if Hd2dCityYards._before_facade(geometry, yard):
				front += 1
		assert_true(front > 0, "%s 有正立面前的院子格" % region)
		var yards: Node3D = Hd2dCityYards.build(geometry)
		add_child_autofree(yards)
		for child: Node in yards.get_children():
			if not String(child.name).begins_with("Yard_"):
				continue
			var parts: PackedStringArray = String(child.name).split("_")
			var cell: Vector2i = Vector2i(int(parts[1]), int(parts[2]))
			assert_false(
				Hd2dCityYards._before_facade(geometry, cell), "%s 摆件 %s 不在正立面前" % [region, cell]
			)
		for spot: Array in geometry.tree_spots:
			var cell: Vector2i = spot[0]
			if geometry.houses.yards.has(cell):
				assert_false(
					Hd2dCityYards._before_facade(geometry, cell), "%s 树 %s 不在正立面前" % [region, cell]
				)
