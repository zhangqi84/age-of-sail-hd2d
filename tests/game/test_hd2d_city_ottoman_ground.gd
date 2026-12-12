# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：RC-051 第二轮（用户 2026-11-22：伊斯坦布尔“再改一轮地面和空墙”；主导核：街道深一档、空地保留沙黄加变化）：
# 奥斯曼区主街改按门连路网铺灰米卵石 ground_street（第二版借南欧那张，不算石材、与空地不规则过渡），路网外空地
# 保留沙黄 ground_paving；地面着色器在空地层做同色深浅斑驳（mottle）、按 damp 压暗墙根。只在奥斯曼区生效。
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
		map,
		reader.tileset(map.tileset_id),
		1.0,
		art,
		reader.culture_region("original:port:%d" % id)
	)
	geometry.door_decals = Hd2dCityView.door_decals(
		map, Hd2dCitySigns.new(reader.city_signs(), art)
	)
	geometry.prop_rules = reader.city_props()
	add_child_autofree(geometry.build())
	return geometry


func _ground() -> ShaderMaterial:
	for index: int in range(get_child_count() - 1, -1, -1):
		var root: Node = get_child(index)
		var node: Node = root.get_node_or_null("Ground")
		if node is MeshInstance3D:
			var mesh: MeshInstance3D = node
			return mesh.material_override as ShaderMaterial
	return null


## 伊斯坦布尔、特拉布宗：门连路网铺卵石、空地是沙黄，两种都有；卵石借南欧贴图、不算石材（走软边过渡）；
## 地面材质开了空地斑驳、墙根阴湿带与街面压暗渐隐（第三版）。
func test_ottoman_streets_darker_than_open_ground() -> void:
	for id: int in [2, 25]:
		var geometry: Hd2dCityGeometry = _city(id)
		if geometry == null:
			return
		var counts: Dictionary[String, int] = {}
		for cell: Vector2i in geometry._paving:
			var key: String = geometry._paving[cell]
			counts[key] = counts.get(key, 0) + 1
		var streets: int = counts.get("ground_street", 0)
		var open_ground: int = counts.get("ground_paving", 0)
		assert_gt(streets, 50, "港 %d 门连路网铺深铺石" % id)
		assert_gt(open_ground, 50, "港 %d 路网外空地保留沙黄" % id)
		var material: ShaderMaterial = _ground()
		assert_not_null(material, "港 %d 有地面材质" % id)
		if material == null:
			continue
		var layer: int = material.get_shader_parameter(&"mottle_layer")
		var damp: float = material.get_shader_parameter(&"damp_cells")
		var shade: float = material.get_shader_parameter(&"damp_shade")
		var street_layer: int = material.get_shader_parameter(&"street_layer")
		var fade: float = material.get_shader_parameter(&"street_fade")
		assert_gt(layer, 0, "港 %d 空地层有斑驳" % id)
		assert_gt(damp, 0.0, "港 %d 墙根阴湿带" % id)
		assert_gte(shade, 0.7, "港 %d 阴湿带只压暗地面一档" % id)
		assert_gt(street_layer, 0, "港 %d 街面层压暗带灰" % id)
		assert_gt(fade, 0.0, "港 %d 街面与空地渐隐过渡" % id)
		assert_eq(
			Hd2dCityPaving.mat_region(geometry, "mat", "ground_street"), "south_europe", "卵石借南欧贴图"
		)
		for cell: Vector2i in geometry._paving:
			if geometry._paving[cell] == "ground_street":
				assert_eq(Hd2dCityPaving.stone(geometry, cell), 0, "港 %d 街面不算石材（不硬切）" % id)
				break


## 干草（RC-051 第二轮 b 第二版）：伊斯坦布尔原版草地格那层改用空地层贴图（dry_base 即斑驳的空地层）、略暗于空地，
## 与空地交界软过渡；伊斯坦布尔里有草地格。
func test_ottoman_grass_dried_like_open_ground() -> void:
	var geometry: Hd2dCityGeometry = _city(2)
	if geometry == null:
		return
	var grass: int = 0
	for y: int in geometry.map.height:
		for x: int in geometry.map.width:
			if geometry.category(Vector2i(x, y)) == "grass":
				grass += 1
	assert_gt(grass, 0, "伊斯坦布尔有原版草地格")
	var material: ShaderMaterial = _ground()
	assert_not_null(material, "有地面材质")
	if material == null:
		return
	var layer: int = material.get_shader_parameter(&"dry_layer")
	var base: int = material.get_shader_parameter(&"dry_base")
	var open_layer: int = material.get_shader_parameter(&"mottle_layer")
	var shade: float = material.get_shader_parameter(&"dry_shade")
	var fade: float = material.get_shader_parameter(&"dry_fade")
	assert_gt(layer, 0, "设了干草层")
	assert_ne(layer, base, "干草层不是空地层")
	assert_eq(base, open_layer, "干草取空地层贴图")
	assert_true(shade > 0.85 and shade < 1.0, "只比空地略暗")
	assert_gt(fade, 0.0, "与空地软过渡")


## 其他文化区不变：里斯本（南欧）与阿尔及尔（伊斯兰平顶）的地面键里没有路网、斑驳与阴湿带，材质也不设。
func test_other_regions_unchanged() -> void:
	for id: int in [0, 4]:
		var geometry: Hd2dCityGeometry = _city(id)
		if geometry == null:
			return
		var keys: Dictionary = Hd2dCityPaving.keys_for(geometry)
		assert_false(keys.has("mottle"), "港 %d 没有斑驳" % id)
		assert_false(keys.has("damp"), "港 %d 没有阴湿带" % id)
		assert_false(keys.has("edge"), "港 %d 没有分界扰动" % id)
		assert_false(keys.has("street_look"), "港 %d 街面不压暗渐隐" % id)
		var material: ShaderMaterial = _ground()
		if material == null:
			continue
		var layer: Variant = material.get_shader_parameter(&"mottle_layer")
		var damp: Variant = material.get_shader_parameter(&"damp_cells")
		var dry: Variant = material.get_shader_parameter(&"dry_layer")
		var no_dry: bool = dry == null or dry == 0
		assert_true(no_dry, "港 %d 不设干草层" % id)
		var no_mottle: bool = layer == null or layer == 0
		var no_damp: bool = damp == null or damp == 0.0
		assert_true(no_mottle, "港 %d 地面不混土" % id)
		assert_true(no_damp, "港 %d 地面不压墙根" % id)
	var algiers: Hd2dCityGeometry = _city(4)
	if algiers == null:
		return
	var flat: Dictionary = Hd2dCityPaving.keys_for(algiers)
	assert_eq(str(flat.get("street", "")), "ground_street", "阿尔及尔街道照旧")
	assert_eq(str(flat.get("back", "")), "ground_earth", "阿尔及尔背街照旧")
	assert_false(flat.has("door_roads"), "阿尔及尔仍按直路长度分主街")
