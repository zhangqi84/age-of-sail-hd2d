# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：docs/art/prop-models.md 第 5 节（用户 2026-10-26：树木像纸片、互相压盖）。
# 里斯本按正式规则搭城：植被不再立公告板，改栽低模树；树与树冠幅加空隙不相交，门前不栽，
# 道具不放在树干旁；树的部件与道具合批在 PropModels 节点里。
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


func _geometry(map: CityMapDef) -> Hd2dCityGeometry:
	var art: ArtResolver = ArtResolver.new("user://missing-data")
	var reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
	var geometry: Hd2dCityGeometry = Hd2dCityGeometry.new(
		map, reader.tileset(0), 1.0, art, &"south_europe"
	)
	geometry.door_decals = Hd2dCityView.door_decals(
		map, Hd2dCitySigns.new(reader.city_signs(), art)
	)
	geometry.prop_rules = reader.city_props()
	return geometry


func test_trees_replace_billboards_without_overlap() -> void:
	var map: CityMapDef = _lisbon()
	if map == null:
		return
	var geometry: Hd2dCityGeometry = _geometry(map)
	var root: Node3D = geometry.build()
	add_child_autofree(root)
	assert_false(root.has_node("Flora"), "南欧不再立植被公告板")
	var planted: Array = geometry.tree_spots
	assert_gt(planted.size(), 10, "里斯本有树")
	for index: int in planted.size():
		var tree: Array = planted[index]
		var flat: Vector2 = tree[1]
		var radius: float = tree[2]
		for other_index: int in range(index + 1, planted.size()):
			var other: Array = planted[other_index]
			var other_flat: Vector2 = other[1]
			var other_radius: float = other[2]
			assert_gte(
				flat.distance_to(other_flat),
				radius + other_radius + Hd2dCityTrees.GAP,
				"树 %s 与 %s 冠幅不相交" % [tree[0], other[0]]
			)
	var fronts: Dictionary = Hd2dCityTrees.new(geometry)._door_fronts()
	for tree: Array in planted:
		assert_false(fronts.has(tree[0]), "门前 %s 不栽树" % [tree[0]])
	var parts: Dictionary = {}
	for node: Node in root.find_children("PropModels_*", "MeshInstance3D", true, false):
		parts[String(node.name).split("_", true, 3)[3]] = true
	for part: String in ["bark", "leaf", "leaf_dark"]:
		var key: String = Hd2dCityPropModels.TREE_PREFIX + part
		assert_true(parts.has(key), "树的 %s 部件与道具合批" % part)
	assert_gt(geometry.tree_fade_materials.size(), 0, "树另用一套材质")
	for material: ShaderMaterial in geometry.tree_fade_materials:
		var circle: bool = material.get_shader_parameter(&"circle_fade")
		assert_false(circle, "树不随主角周围的圆淡出（RC-045 复看）")
		var fade: float = material.get_shader_parameter(&"box_fade")
		assert_eq(fade, 0.75, "挡人的树按 75% 淡出（RC-045 用户选 B）")
		assert_false(geometry.fade_materials.has(material), "树的材质单独登记")
	for spot: Array in planted:
		var box: AABB = spot[4]
		var flat: Vector2 = spot[1]
		assert_true(
			box.has_point(Vector3(flat.x, box.get_center().y, flat.y)), "树 %s 的包围盒含树干" % [spot[0]]
		)


## RC-045 复看：栽了低模树的各港，道具（木桶、系缆桩、草捆等）都不在树干的八邻里，不和树干压在一起。
func test_props_keep_clear_of_trunks() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty() or not PackFiles.dir_exists(directory.path_join("maps/city")):
		pending("真实城市地图须设置 NEWKOUKAI2_DATA；缺数据不计为通过")
		return
	var reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
	var rules: Dictionary = reader.city_props()
	var ports: int = 0
	for file: String in PackFiles.files_at(directory.path_join("maps/city")):
		if not file.ends_with(".json") or not file.get_basename().is_valid_int():
			continue
		var id: int = file.get_basename().to_int()
		var region: StringName = reader.culture_region("original:port:%d" % id)
		var style: StringName = Hd2dCityHouseStyle.style_of(rules, id, region)
		if Hd2dCityTrees.species_table(rules, style).is_empty():
			continue
		var geometry: Hd2dCityGeometry = _port(
			directory.path_join("maps/city").path_join(file), region
		)
		var root: Node3D = geometry.build()
		var count: int = geometry.tree_spots.size()
		# prop_footprints 前 count 个是树干（树先栽），其余是道具。
		for index: int in range(count, geometry.prop_footprints.size()):
			var center: Vector2 = geometry.prop_footprints[index].get_center()
			var cell: Vector2i = Vector2i(floori(center.x), floori(center.y))
			for tree: Array in geometry.tree_spots:
				var trunk: Vector2i = tree[0]
				var apart: Vector2i = (cell - trunk).abs()
				assert_gt(maxi(apart.x, apart.y), 1, "港 %d 道具 %s 不在树干 %s 旁" % [id, cell, trunk])
		ports += 1
		root.free()
	gut.p("检查了 %d 个栽树的港" % ports)
	assert_gt(ports, 10, "南欧、北欧、奥斯曼各港都查到")


func _port(path: String, region: StringName) -> Hd2dCityGeometry:
	var parsed: Variant = JSON.parse_string(PackFiles.read_text(path))
	var row: Dictionary = parsed if parsed is Dictionary else {}
	var map: CityMapDef = CityMapDef.from_dict(row)
	var art: ArtResolver = ArtResolver.new("user://missing-data")
	var reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
	var geometry: Hd2dCityGeometry = Hd2dCityGeometry.new(
		map, reader.tileset(map.tileset_id), 1.0, art, region
	)
	geometry.door_decals = Hd2dCityView.door_decals(
		map, Hd2dCitySigns.new(reader.city_signs(), art)
	)
	geometry.prop_rules = reader.city_props()
	return geometry


## 用户 2026-10-27：橄榄约占一半、成年尺寸；有少量伞松；柏树只栽在贴着铺装路的格上。
func test_species_mix_and_roadside_cypress() -> void:
	var map: CityMapDef = _lisbon()
	if map == null:
		return
	var geometry: Hd2dCityGeometry = _geometry(map)
	add_child_autofree(geometry.build())
	var trees: Hd2dCityTrees = Hd2dCityTrees.new(geometry)
	var counts: Dictionary[String, int] = {}
	var big: int = 0
	for tree: Array in geometry.tree_spots:
		var species: String = tree[3]
		counts[species] = counts.get(species, 0) + 1
		var cell: Vector2i = tree[0]
		var radius: float = tree[2]
		if species == "cypress":
			assert_true(trees._roadside(cell), "柏树 %s 贴着铺装路" % cell)
		if species == "olive":
			assert_gte(
				radius,
				Hd2dCityTrees.CROWN["olive"] * 0.9 * geometry.cell_size - 0.001,
				"橄榄 %s 是成年树尺寸" % cell
			)
			big += 1
	gut.p("里斯本树种 %s" % [counts])
	var tall: int = 0
	for species: String in counts:
		if species != "shrub":
			tall += counts[species]
	var olives: int = counts.get("olive", 0)
	assert_gt(olives * 100, tall * 35, "橄榄约占乔木一半（不少于 35%）")
	assert_lt(olives * 100, tall * 70, "橄榄约占乔木一半（不超过 70%）")
	var pines: int = counts.get("pine", 0)
	assert_gt(pines, 0, "有伞松")
	assert_lt(pines * 100, tall * 35, "伞松是少量")
	assert_eq(big, olives)


## 北欧（汉堡，港 35；伦敦、阿姆斯特丹原版地图没有树格）：橡树、椴树，没有南欧的橄榄、伞松、柏树。
func test_hamburg_plants_oak_and_linden() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	var path: String = directory.path_join("maps/city/035.json")
	if directory.is_empty() or not PackFiles.exists(path):
		pending("真实城市地图须设置 NEWKOUKAI2_DATA；缺数据不计为通过")
		return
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
	var counts: Dictionary[String, int] = {}
	for tree: Array in geometry.tree_spots:
		var species: String = tree[3]
		counts[species] = counts.get(species, 0) + 1
	gut.p("汉堡树种 %s" % [counts])
	var oaks: int = counts.get("oak", 0)
	var lindens: int = counts.get("linden", 0)
	assert_gt(oaks, 0, "汉堡有橡树")
	assert_gt(lindens, 0, "汉堡有椴树")
	for southern: String in ["olive", "pine", "cypress"]:
		assert_false(counts.has(southern), "汉堡不栽南欧的 %s" % southern)


## 伦敦（港 29）原版没有树格：少量补种橡树、椴树，只在主角站不上的草地、空地格，不挡门。
func test_london_extra_trees_are_few_and_off_paths() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	var path: String = directory.path_join("maps/city/029.json")
	if directory.is_empty() or not PackFiles.exists(path):
		pending("真实城市地图须设置 NEWKOUKAI2_DATA；缺数据不计为通过")
		return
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
	var fronts: Dictionary = Hd2dCityTrees.new(geometry)._door_fronts()
	var tall: int = 0
	for tree: Array in geometry.tree_spots:
		var cell: Vector2i = tree[0]
		var species: String = tree[3]
		assert_false(geometry.stands_on(cell), "补种的树 %s 不占主角能走的格" % cell)
		assert_false(fronts.has(cell), "补种的树 %s 不挡门" % cell)
		assert_true(species in ["oak", "linden", "shrub"], "伦敦只栽橡树、椴树、灌木：%s" % species)
		if species != "shrub":
			tall += 1
	gut.p("伦敦补种 %d 棵，其中乔木 %d" % [geometry.tree_spots.size(), tall])
	assert_gt(tall, 0, "伦敦有少量橡树、椴树")
	assert_lt(geometry.tree_spots.size(), 40, "只是少量")


## 伊斯兰平顶港（阿尔及尔，港 4；用户 2026-11-03 选 B）：只栽椰枣树；主角能走的格只栽墙角，树干离格心
## Hd2dCityTrees.CORNER_OFFSET 格、贴着民居外墙，不挡门，每港至多 corner_max 棵。
func test_algiers_date_palms_hug_walls() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	var path: String = directory.path_join("maps/city/004.json")
	if directory.is_empty() or not PackFiles.exists(path):
		pending("真实城市地图须设置 NEWKOUKAI2_DATA；缺数据不计为通过")
		return
	var geometry: Hd2dCityGeometry = _port(path, &"islamic")
	add_child_autofree(geometry.build())
	var trees: Hd2dCityTrees = Hd2dCityTrees.new(geometry)
	var fronts: Dictionary = trees._door_fronts()
	var table: Dictionary = Hd2dCityTrees.species_table(geometry.prop_rules, &"islamic")
	var limit: int = int(Hd2dSceneDesc.number(table, "corner_max", 0))
	var corners: int = 0
	for tree: Array in geometry.tree_spots:
		var cell: Vector2i = tree[0]
		var flat: Vector2 = tree[1]
		var species: String = tree[3]
		assert_eq(species, "date_palm", "平顶港只栽椰枣树")
		assert_false(fronts.has(cell), "椰枣树 %s 不挡门" % cell)
		if not geometry.stands_on(cell):
			continue
		corners += 1
		var center: Vector3 = Hd2dPicker.square_center(cell, geometry.cell_size)
		var offset: float = flat.distance_to(Vector2(center.x, center.z))
		assert_almost_eq(offset, Hd2dCityTrees.CORNER_OFFSET * geometry.cell_size, 0.01, "能走的格只栽墙角")
	gut.p("阿尔及尔椰枣树 %d 棵，其中墙角 %d" % [geometry.tree_spots.size(), corners])
	assert_gt(corners, 5, "墙角栽上了一些")
	assert_lte(corners, limit, "每港至多 corner_max 棵")
