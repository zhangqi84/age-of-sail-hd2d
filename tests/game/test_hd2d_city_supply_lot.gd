# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：主导 2026-11-22（东南亚等比摆放开启前）：补给港南洋高脚屋等比后屋后、屋下露出一块颜色不同的矩形占地底板，
# 码头屋锚牌压门。models.lot_ground 为 around 时换模型户的占地铺四周地面、不按户内压暗；码头屋锚牌挂墙角。
extends GutTest

const SUPPLY_MAP: int = 100


func _geometry(region: StringName) -> Hd2dCityGeometry:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	var path: String = directory.path_join("maps/city/%03d.json" % SUPPLY_MAP)
	if directory.is_empty() or not PackFiles.exists(path):
		pending("真实城市地图须设置 NEWKOUKAI2_DATA；缺数据不计为通过")
		return null
	var parsed: Variant = JSON.parse_string(PackFiles.read_text(path))
	var row: Dictionary = parsed if parsed is Dictionary else {}
	var map: CityMapDef = CityMapDef.from_dict(row)
	var reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
	var geometry: Hd2dCityGeometry = Hd2dCityGeometry.new(
		map, reader.tileset(map.tileset_id), 1.0, ArtResolver.new(), region
	)
	geometry.prop_rules = reader.city_props()
	return geometry


func _layers(root: Node3D) -> Image:
	var ground: MeshInstance3D = root.find_child("*Ground*", true, false) as MeshInstance3D
	if ground == null:
		return null
	var material: ShaderMaterial = ground.material_override as ShaderMaterial
	if material == null:
		material = ground.get_active_material(0) as ShaderMaterial
	var texture: Texture2D = material.get_shader_parameter(&"cell_layers")
	return texture.get_image()


## 换模型户的占地格：有地面层号、不是户内（B 为 0）；关掉 lot_ground 时同一批格仍是户内压暗（改动只在这一处）。
func test_model_lots_match_surrounding_ground() -> void:
	var geometry: Hd2dCityGeometry = _geometry(&"southeast_asia")
	if geometry == null:
		return
	var root: Node3D = geometry.build()
	add_child_autofree(root)
	var spec: Dictionary = Hd2dSceneDesc.section(geometry.houses.spec, "models")
	assert_eq(Hd2dSceneDesc.text(spec, "lot_ground", ""), "around", "南洋补给港开着")
	var layers: Image = _layers(root)
	assert_not_null(layers, "有地面层号图")
	if layers == null:
		return
	var lots: int = 0
	var cell: float = geometry.houses.cell_meters
	for house: Hd2dCityHouses.House in geometry.houses.houses:
		if not Hd2dCityHouseModels.listed(geometry.houses, house):
			continue
		for z: int in range(floori(house.wz0 / cell), ceili(house.wz1 / cell)):
			for x: int in range(floori(house.wx0 / cell), ceili(house.wx1 / cell)):
				var pixel: Color = layers.get_pixel(x, z)
				lots += 1
				assert_gt(pixel.r, 0.0, "户 %d,%d 格 %d,%d 有地面" % [house.x0, house.z0, x, z])
				assert_eq(pixel.b, 0.0, "户 %d,%d 格 %d,%d 不按户内压暗" % [house.x0, house.z0, x, z])
	assert_gt(lots, 0, "南洋补给港有换模型的户")
	var dock: Dictionary = {}
	var raw: Variant = spec.get("entries", [])
	var entries: Array = raw if raw is Array else []
	for entry: Variant in entries:
		var item: Dictionary = entry
		if str(item.get("model", "")).ends_with(":dock_house"):
			dock = item
	assert_eq(
		Hd2dSceneDesc.text(Hd2dSceneDesc.section(dock, "sign"), "side", ""), "corner", "码头屋锚牌挂墙角"
	)


## 别的区的补给港不写 lot_ground，照旧。
func test_other_supply_styles_unchanged() -> void:
	for region: StringName in [&"south_europe", &"africa", &"india"]:
		var geometry: Hd2dCityGeometry = _geometry(region)
		if geometry == null:
			return
		add_child_autofree(geometry.build())
		var spec: Dictionary = Hd2dSceneDesc.section(geometry.houses.spec, "models")
		assert_eq(Hd2dSceneDesc.text(spec, "lot_ground", ""), "", "%s 区补给港不改占地地面" % region)
