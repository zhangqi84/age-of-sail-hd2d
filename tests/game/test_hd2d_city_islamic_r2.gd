# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：docs/art/hd2d-city-islamic-r2.md（城市第二轮伊斯兰区素材，#811）与 hd2d-city.md 9.22：
# 伊斯兰区船台 3 格宽、5 行（含船尾一格）换在建船骨架公告板；伊斯兰两套样式近水地面归码头区铺条石；
# 栈桥侧边铺栈桥木板；地域道具 local_1–4 搭低模（黄铜、地毯材质，地毯按网格 UV 整张贴）。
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
	var root: Node3D = geometry.build()
	add_child_autofree(root)
	geometry.set_meta(&"root", root)
	return geometry


func test_slipway_spec_overridden_by_region() -> void:
	var rules: Dictionary = Hd2dSceneDesc.new().city_props()
	var south: Hd2dCityGeometry = Hd2dCityGeometry.new(
		CityMapDef.new(), {}, 1.0, null, &"south_europe"
	)
	south.prop_rules = rules
	var islamic: Hd2dCityGeometry = Hd2dCityGeometry.new(
		CityMapDef.new(), {}, 1.0, null, &"islamic"
	)
	islamic.prop_rules = rules
	assert_eq(int(Hd2dSceneDesc.number(south.tile_prop_spec("slipway"), "rows", 0)), 3)
	assert_eq(Hd2dSceneDesc.text(south.tile_prop_spec("slipway"), "long_key", ""), "slipway_long")
	assert_eq(int(Hd2dSceneDesc.number(islamic.tile_prop_spec("slipway"), "rows", 0)), 5)
	assert_eq(
		Hd2dSceneDesc.text(islamic.tile_prop_spec("slipway"), "long_key", "x"), "", "伊斯兰不换长船台"
	)


func test_istanbul_slipways_quay_and_pier() -> void:
	var geometry: Hd2dCityGeometry = _city(2)
	if geometry == null:
		return
	var root: Node3D = geometry.get_meta(&"root")
	var slipways: int = 0
	for child: Node in root.get_node("TileProps").get_children():
		if String(child.name).begins_with("TileProp_slipway_"):
			slipways += 1
			var quad: QuadMesh = (child as MeshInstance3D).mesh
			assert_almost_eq(quad.size.x, 3.0, 0.01, "船台 3 米宽")
			assert_almost_eq(quad.size.y, 336.0 / 64.0, 0.01, "5 行不拉伸")
	assert_eq(slipways, 2, "造船厂两座船台换成船骨架")
	var zones: Dictionary = Hd2dCityPaving.zones(geometry)
	var quay: int = 0
	for cell: Vector2i in zones:
		if zones[cell] == "ground_ashlar":
			quay += 1
	gut.p("伊斯坦布尔码头条石 %d 格" % quay)
	assert_gt(quay, 100, "近水地面归码头区铺条石")
	assert_not_null(geometry.art_texture("mat", "pier"), "栈桥木板入库")
	var piers: int = 0
	for y: int in geometry.map.height:
		for x: int in geometry.map.width:
			if geometry.art_key(Vector2i(x, y), "material") == "pier":
				piers += 1
	assert_gt(piers, 10, "栈桥侧边铺栈桥木板")


func test_islamic_local_props_are_models() -> void:
	var geometry: Hd2dCityGeometry = Hd2dCityGeometry.new(
		CityMapDef.new(), {}, 1.0, null, &"islamic"
	)
	var maker: Hd2dCityPropModels = Hd2dCityPropModels.new(geometry)
	var at: Vector3 = Vector3(0.5, 0.0, 0.5)
	for index: int in range(1, 5):
		assert_true(maker.has("local_%d" % index), "伊斯兰区 local_%d 有低模" % index)
		maker.add("local_%d" % index, Vector2i(index * 4, 0), at + Vector3(index * 4, 0, 0))
	var holder: Node3D = Node3D.new()
	add_child_autofree(holder)
	maker.commit(holder)
	var parts: Dictionary[String, MeshInstance3D] = {}
	for child: Node in holder.get_children():
		parts[String(child.name).get_slice("_", 3)] = child as MeshInstance3D
	assert_true(parts.has("brass"), "铜器部件")
	assert_true(parts.has("rug"), "地毯部件")
	var rug: ShaderMaterial = parts["rug"].material_override
	var tiled: bool = rug.get_shader_parameter(&"use_texture")
	assert_false(tiled, "缺图时地毯用底色，不平铺")
