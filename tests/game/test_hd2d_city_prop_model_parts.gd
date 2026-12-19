# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：主导 2026-11-22（美术 4ce848af0 入库水烟桌小地毯 prop_rug_ground_small）：道具低模里可以整件挂美术模型；
# 模型在 hd2d 美术索引里登记了才挂，没登记（入库前）时退回基本几何体，严格模式不记缺图。
extends GutTest

const SMALL_RUG: String = "hd2d:city:islamic:model:prop_rug_ground_small"
const STALL_RUG: String = "hd2d:city:islamic:model:prop_rug_stall_ground"


func _city(map_id: int, region: StringName, art: ArtResolver) -> Hd2dCityGeometry:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	var path: String = directory.path_join("maps/city/%03d.json" % map_id)
	if directory.is_empty() or not PackFiles.exists(path):
		pending("真实城市地图须设置 NEWKOUKAI2_DATA；缺数据不计为通过")
		return null
	var parsed: Variant = JSON.parse_string(PackFiles.read_text(path))
	var row: Dictionary = parsed if parsed is Dictionary else {}
	var map: CityMapDef = CityMapDef.from_dict(row)
	var reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
	var geometry: Hd2dCityGeometry = Hd2dCityGeometry.new(
		map, reader.tileset(map.tileset_id), 1.0, art, region
	)
	geometry.prop_rules = reader.city_props()
	return geometry


## 没登记的模型不挂、返回假，严格模式不记缺图（调用方退回基本几何体）。
func test_unindexed_model_falls_back_quietly() -> void:
	var art: ArtResolver = ArtResolver.new("user://missing-data")
	art.strict = true
	var geometry: Hd2dCityGeometry = Hd2dCityGeometry.new(
		CityMapDef.new(), {}, 1.0, art, &"islamic"
	)
	var maker: Hd2dCityPropModels = Hd2dCityPropModels.new(geometry)
	assert_false(maker.put_model("hd2d:city:islamic:model:no_such_rug", Transform3D()), "没登记不挂")
	assert_eq(art.strict_report(), [] as Array[Dictionary], "不记严格缺图")


## 突尼斯（港 5）水烟桌：小地毯入库后挂模型；入库前没有这个节点（照旧平面毯）。
func test_hookah_table_uses_small_rug_when_present() -> void:
	var art: ArtResolver = ArtResolver.new()
	var geometry: Hd2dCityGeometry = _city(5, &"islamic", art)
	if geometry == null:
		return
	var root: Node3D = geometry.build()
	add_child_autofree(root)
	var found: Array[Node] = root.find_children("PropModel_prop_rug_ground_small", "", true, false)
	gut.p("NK2_RUG 小地毯模型 %d 件" % found.size())
	if not Hd2dCityHouseStyle.available(art, {"requires": [SMALL_RUG]}):
		assert_eq(found.size(), 0, "小地毯入库前不挂模型")
		return
	assert_gt(found.size(), 0, "水烟桌下挂了小地毯模型")
	for node: Node in found:
		var rug: Node3D = node
		var platform: float = geometry.height(Vector2i(32, 76))
		assert_almost_eq(platform, 0.4, 0.001, "水烟桌下的石台")
		assert_almost_eq(rug.position.y, platform, 0.05, "小地毯贴台面")


## 突尼斯地毯摊（用户 2026-11-22 批准，美术 12680736f）：地上那张入库后挂模型，否则照旧平面毯；
## 挂毯、毯卷用专用花纹，未入库时借地毯原图 prop_rug（画面同改前）；贴图运行时载入没有资源路径，按尺寸比对。
func test_rug_stall_models_and_patterns() -> void:
	var art: ArtResolver = ArtResolver.new()
	var geometry: Hd2dCityGeometry = _city(5, &"islamic", art)
	if geometry == null:
		return
	var root: Node3D = geometry.build()
	add_child_autofree(root)
	var stall: Array[Node] = root.find_children("PropModel_prop_rug_stall_ground", "", true, false)
	gut.p("NK2_RUG 地毯摊地毯模型 %d 件" % stall.size())
	if Hd2dCityHouseStyle.available(art, {"requires": [STALL_RUG]}):
		assert_gt(stall.size(), 0, "地毯摊挂了地上那张模型")
	else:
		assert_eq(stall.size(), 0, "地毯摊那张入库前不挂模型")
	for part: String in ["rug_hang", "rug_roll"]:
		var nodes: Array[Node] = root.find_children(
			"PropModels_*_%s" % part, "MeshInstance3D", true, false
		)
		assert_gt(nodes.size(), 0, "%s 部件合批出来了" % part)
		if nodes.is_empty():
			continue
		var mesh: MeshInstance3D = nodes[0]
		var material: ShaderMaterial = mesh.material_override as ShaderMaterial
		var texture: Texture2D = material.get_shader_parameter(&"albedo_texture")
		assert_not_null(texture, "%s 有贴图" % part)
		if texture == null:
			continue
		var own: StringName = StringName("hd2d:city:islamic:mat:prop_%s" % part)
		var wanted: StringName = own
		if not Hd2dCityHouseStyle.available(art, {"requires": [String(own)]}):
			wanted = &"hd2d:city:islamic:mat:prop_rug"
		var expected: Texture2D = art.resolve(wanted, &"hd2d") as Texture2D
		gut.p("NK2_RUG %s 贴图应为 %s" % [part, art.asset_path(wanted, &"hd2d")])
		assert_not_null(expected, "%s 应取的贴图解析得到" % part)
		if expected != null:
			assert_eq(texture.get_size(), expected.get_size(), "%s 用对贴图" % part)
