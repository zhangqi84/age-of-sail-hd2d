# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：补给港中日“图生 3D”试产（主导转用户 2026-11-13）：补给港地图 100 指定户的程序盒体换成外部 .glb 房屋模型
# （Hd2dCityHouseModels）：按地图配置可选、默认关；按户占地缩放、正面贴南墙线、门对门格；淡出与幽灵照常。
extends GutTest

const SUPPLY_MAP: int = 100
const MODEL_ID: String = "test:city:house_model"
## 补给港非洲、南洋、新大陆（主导 2026-11-13：三区照中日走图生 3D；用户 2026-11-14 逐区选定效果图）：
## 发布配置已打开模型位、各接四栋；样式按港文化区取（非洲 africa_native、南洋 sea_native、新大陆 americas_outpost）。
const LATER_REGIONS: Dictionary = {
	&"africa": &"africa_native",
	&"southeast_asia": &"sea_native",
	&"americas": &"americas_outpost",
}
## 已接入模型的区（用户 2026-11-14 逐区选定效果图：南洋、新大陆、非洲）。
const OPEN_REGIONS: Array[StringName] = [&"southeast_asia", &"americas", &"africa"]

## _port 最近一次建出的场景根。
var _root: Node3D = null


func _port(region: StringName, rules: Dictionary) -> Hd2dCityGeometry:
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
	geometry.prop_rules = rules
	# 测试模型：2×3×1.5 米的盒子，原点不在底面中心（验证按包围盒归一）。
	Hd2dCityHouseModels.prime(art, MODEL_ID, _box_scene())
	_root = geometry.build()
	add_child_autofree(_root)
	return geometry


func _box_scene() -> PackedScene:
	var root: Node3D = Node3D.new()
	var mesh: MeshInstance3D = MeshInstance3D.new()
	var box: BoxMesh = BoxMesh.new()
	box.size = Vector3(2.0, 3.0, 1.5)
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = Color("#a08060")
	box.material = material
	mesh.mesh = box
	mesh.position = Vector3(5.0, 1.0, -2.0)
	root.add_child(mesh)
	mesh.owner = root
	var scene: PackedScene = PackedScene.new()
	scene.pack(root)
	root.free()
	return scene


func _rules(enabled: bool) -> Dictionary:
	var rules: Dictionary = Hd2dSceneDesc.new().city_props().duplicate(true)
	var regions: Dictionary = Hd2dSceneDesc.section(
		Hd2dSceneDesc.section(rules, "houses"), "regions"
	)
	var china: Dictionary = regions["china"]
	# 在地图 100 原有的分户规则（并块等）上只换 models 段。
	var maps: Dictionary = Hd2dSceneDesc.section(china, "map_rules")
	var per_map: Dictionary = Hd2dSceneDesc.section(maps, str(SUPPLY_MAP))
	per_map["models"] = {
		"enabled": enabled,
		"drop_below": 5,
		"entries": [{"model": MODEL_ID, "kinds": ["house"], "max_width": 7}]
	}
	return rules


func _models(node: Node, out: Array[MeshInstance3D]) -> void:
	for child: Node in node.get_children():
		_models(child, out)
	if node is MeshInstance3D and String(node.name).begins_with("HouseModel_"):
		out.append(node)


## 发布配置：中日两区在地图 100 打开了模型（用户 2026-11-13 样张 6 通过），地图 100 分户；普通港不配。
## 关掉开关时一户不换（下面按 _rules(false) 验）。
func test_models_release_on_and_switch_off_keeps_boxes() -> void:
	var houses: Dictionary = Hd2dSceneDesc.section(Hd2dSceneDesc.new().city_props(), "houses")
	var styles: Array[StringName] = [&"china", &"japan"]
	for region: StringName in OPEN_REGIONS:
		styles.append(LATER_REGIONS[region])
	for region: StringName in styles:
		var spec: Dictionary = Hd2dCityHouseStyle.house_rules(houses, region, SUPPLY_MAP)
		var models: Dictionary = Hd2dSceneDesc.section(spec, "models")
		assert_false(models.is_empty(), "%s 地图 100 配了模型" % region)
		assert_true(Hd2dSceneDesc.flag(models, "enabled", false), "%s 发布配置已打开" % region)
		var other: Dictionary = Hd2dCityHouseStyle.house_rules(houses, region, 1)
		assert_true(Hd2dSceneDesc.section(other, "models").is_empty(), "%s 普通港不配模型" % region)
		var maps: Dictionary = Hd2dSceneDesc.section(spec, "maps")
		assert_eq(str(maps.get(str(SUPPLY_MAP), "")), "all", "%s 打开后地图 100 分户" % region)
	var geometry: Hd2dCityGeometry = _port(&"china", _rules(false))
	if geometry == null:
		return
	for house: Hd2dCityHouses.House in geometry.houses.houses:
		assert_false(Hd2dCityHouseModels.has(house), "关着时 x%d 不换" % house.x0)


## 打开后：小屋换成模型，模型落在户占地里、正面贴南墙线、底面着地；材质换成淡出着色器并挂幽灵；
## 换模型的户上不立烟囱；码头楼（8 格以上）照旧。
func test_enabled_models_fit_footprints() -> void:
	var geometry: Hd2dCityGeometry = _port(&"china", _rules(true))
	if geometry == null:
		return
	var nodes: Array[MeshInstance3D] = []
	_models(_root, nodes)
	var replaced: int = 0
	for house: Hd2dCityHouses.House in geometry.houses.houses:
		if not Hd2dCityHouseModels.has(house):
			continue
		replaced += 1
		assert_true(house.x1 - house.x0 <= 7, "只换 7 格以内的户 x%d" % house.x0)
		var name: String = "HouseModel_%d_%d" % [house.x0, house.z0]
		var found: Array[MeshInstance3D] = []
		for node: MeshInstance3D in nodes:
			if node.name == name:
				found.append(node)
		assert_eq(found.size(), 1, "%s 有一个模型面" % name)
		if found.is_empty():
			continue
		var node: MeshInstance3D = found[0]
		var box: AABB = node.transform * node.mesh.get_aabb()
		assert_almost_eq(box.position.x, house.wx0, 0.01, "%s 西沿贴占地" % name)
		assert_almost_eq(box.end.x, house.wx1, 0.01, "%s 东沿贴占地" % name)
		assert_almost_eq(box.end.z, house.wz1, 0.01, "%s 正面贴南墙线" % name)
		assert_almost_eq(box.position.z, house.wz0, 0.01, "%s 北沿贴占地" % name)
		assert_almost_eq(box.position.y, 0.0, 0.01, "%s 底面着地" % name)
		var material: ShaderMaterial = node.material_override as ShaderMaterial
		assert_not_null(material, "%s 换成着色器材质" % name)
		if material != null:
			assert_eq(material.shader, Hd2dCityGeometry.FADE_SHADER, "%s 用淡出着色器" % name)
			assert_true(geometry.fade_materials.has(material), "%s 材质随主角淡出" % name)
			var circle: bool = material.get_shader_parameter(&"circle_fade")
			assert_false(circle, "%s 空壳模型不掏圆洞" % name)
			var ambient: float = material.get_shader_parameter(&"ambient_scale")
			assert_almost_eq(ambient, 1.0, 0.001, "%s 没配 ambient 时环境光照常" % name)
		assert_true(node.has_node(NodePath(Hd2dCityGhost.GHOST_NAME)), "%s 挂幽灵" % name)
		assert_ne(node.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "%s 投影照常" % name)
		assert_true(node.has_meta(&"chunk"), "%s 进分块" % name)
		var middle: Vector3 = Vector3(
			(house.wx0 + house.wx1) * 0.5, 0.0, (house.wz0 + house.wz1) * 0.5
		)
		assert_true(Hd2dCityHouseModels.covers_point(geometry.houses, middle), "%s 屋顶不立烟囱" % name)
	assert_true(replaced > 0, "有换成模型的户")
	for house: Hd2dCityHouses.House in geometry.houses.houses:
		assert_false(
			house.x1 - house.x0 < 5 and Hd2dCityYards._idle(house),
			"无门窄小块 x%d z%d 并进院子（drop_below）" % [house.x0, house.z0]
		)


## 摆放：等比时门中心对准户的第一个门洞凹口中线；越出占地时整体挪回占地以内；配置的 height、lift 生效。
func test_placement_aligns_door_and_clamps() -> void:
	var house: Hd2dCityHouses.House = Hd2dCityHouses.House.new()
	house.x0 = 10
	house.x1 = 16
	house.z0 = 5
	house.z1 = 9
	house.wx0 = 10.0
	house.wx1 = 16.0
	house.wz0 = 5.0
	house.wz1 = 9.0
	house.notches.append(12)
	var box: AABB = AABB(Vector3(-1, 0, -1), Vector3(2, 2, 2))
	var place: Transform3D = Hd2dCityHouseModels.placement(house, {"fit": "uniform"}, box, 0.0, 1.0)
	var placed: AABB = place * box
	assert_almost_eq(placed.get_center().x, 13.0, 0.001, "门中心对准凹口中线")
	assert_almost_eq(placed.size.x, 4.0, 0.001, "等比取较小比例")
	assert_almost_eq(placed.end.z, 9.0, 0.001, "正面贴南墙线")
	place = Hd2dCityHouseModels.placement(house, {"fit": "uniform", "door_x": 0.0}, box, 0.0, 1.0)
	placed = place * box
	assert_almost_eq(placed.end.x, 16.0, 0.001, "越出东沿时挪回占地")
	place = Hd2dCityHouseModels.placement(house, {"height": 5.0, "lift": 0.2}, box, 1.6, 1.0)
	placed = place * box
	assert_almost_eq(placed.size.y, 5.0, 0.001, "height 定高")
	assert_almost_eq(placed.position.y, 1.8, 0.001, "高脚屋抬高加配置抬高")
	assert_almost_eq(placed.size.x, 6.0, 0.001, "footprint 贴满宽")


## 美术交付的模型（图生 3D，2026-11-13）入库可读：各区配置的每个模型在发布资源清单里有、能解析成场景、带底色贴图；
## 中日 5 栋与南洋、新大陆、非洲各 4 栋都登记了。
func test_delivered_models_resolve() -> void:
	var art: ArtResolver = ArtResolver.new()
	var houses: Dictionary = Hd2dSceneDesc.section(Hd2dSceneDesc.new().city_props(), "houses")
	var ids: Array[String] = []
	var styles: Array[StringName] = [&"china", &"japan"]
	for region: StringName in OPEN_REGIONS:
		styles.append(LATER_REGIONS[region])
	for region: StringName in styles:
		var spec: Dictionary = Hd2dCityHouseStyle.house_rules(houses, region, SUPPLY_MAP)
		var entries: Array = Hd2dSceneDesc.section(spec, "models").get("entries", [])
		assert_false(entries.is_empty(), "%s 配了模型项" % region)
		for item: Variant in entries:
			var entry: Dictionary = item
			var id: String = Hd2dSceneDesc.text(entry, "model", "")
			if not ids.has(id):
				ids.append(id)
	for id: String in ids:
		var scene: PackedScene = art.resolve_model(StringName(id))
		assert_not_null(scene, "%s 能解析" % id)
		if scene == null:
			continue
		var root: Node = scene.instantiate()
		var parts: Array = []
		Hd2dCityHouseModels._collect(root, Transform3D.IDENTITY, parts)
		var textured: bool = false
		for part: Array in parts:
			var mesh: MeshInstance3D = part[0]
			var base: BaseMaterial3D = mesh.get_active_material(0) as BaseMaterial3D
			textured = textured or (base != null and base.albedo_texture != null)
		assert_true(textured, "%s 带底色贴图" % id)
		root.free()


## 去雾预补偿（defog）：按雾的混合式反推，雾色灰度不变、中灰压暗、不调时原样返回；配置的环境光响应进材质。
func test_defog_inverts_fog_blend() -> void:
	var image: Image = Image.create(3, 1, false, Image.FORMAT_RGB8)
	image.set_pixel(0, 0, Color(0.5, 0.5, 0.5))
	image.set_pixel(1, 0, Color(0.8, 0.8, 0.8))
	image.set_pixel(2, 0, Color(1.0, 1.0, 1.0))
	var texture: ImageTexture = ImageTexture.create_from_image(image)
	assert_eq(Hd2dCityHouseModels._graded(texture, Vector4(1, 1, 1, 0)), texture, "不调原样")
	var graded: Image = Hd2dCityHouseModels._graded(texture, Vector4(1, 1, 1, 0.2)).get_image()
	assert_almost_eq(graded.get_pixel(0, 0).r, 0.425, 0.02, "中灰 0.5 → (0.5 − 0.16) / 0.8")
	assert_almost_eq(graded.get_pixel(1, 0).r, 0.8, 0.02, "雾色灰度不变")
	assert_almost_eq(graded.get_pixel(2, 0).r, 1.0, 0.01, "白封顶")
	var houses: Dictionary = Hd2dSceneDesc.section(Hd2dSceneDesc.new().city_props(), "houses")
	var spec: Dictionary = Hd2dCityHouseStyle.house_rules(houses, &"china", SUPPLY_MAP)
	var entries: Array = Hd2dSceneDesc.section(spec, "models").get("entries", [])
	for item: Variant in entries:
		var entry: Dictionary = item
		assert_eq(Hd2dCityHouseModels._grade(entry), Vector4(1, 1, 1, 0), "改进版模型不叠调色（明暗交给本地光照）")


## 户旁道具（props）：摆在换模型的户四周两格内、人物走不到、不在任何户占地里的格上，不挡门前。
func test_model_houses_get_props() -> void:
	var rules: Dictionary = _rules(true)
	var china: Dictionary = Hd2dSceneDesc.section(
		Hd2dSceneDesc.section(Hd2dSceneDesc.section(rules, "houses"), "regions"), "china"
	)
	var per_map: Dictionary = Hd2dSceneDesc.section(
		Hd2dSceneDesc.section(china, "map_rules"), str(SUPPLY_MAP)
	)
	var models: Dictionary = Hd2dSceneDesc.section(per_map, "models")
	var entries: Array = models.get("entries", [])
	var entry: Dictionary = entries[0]
	entry["props"] = ["barrel", "crate_stack", "sacks"]
	var geometry: Hd2dCityGeometry = _port(&"china", rules)
	if geometry == null:
		return
	var found: int = 0
	for node: Node in _root.find_children("Prop_*", "", true, false):
		var parts: PackedStringArray = String(node.name).split("_")
		var cell: Vector2i = Vector2i(int(parts[-2]), int(parts[-1]))
		for house: Hd2dCityHouses.House in geometry.houses.houses:
			if not Hd2dCityHouseModels.has(house):
				continue
			var near: bool = (
				cell.x >= house.x0 - 2
				and cell.x < house.x1 + 2
				and cell.y >= house.z0 - 2
				and cell.y < house.z1 + 2
			)
			if near and Hd2dCityHouseModels._prop_spots(geometry, house).has(cell):
				found += 1
				assert_false(geometry.stands_on(cell), "道具 %s 不在走得到的格上" % cell)
				assert_false(Hd2dCityHouseModels._in_house(geometry, cell), "道具 %s 不在户占地里" % cell)
	assert_true(found > 0, "换模型的户旁摆了道具")


## 门旁小院（主导 2026-11-13）：码头楼门廊两侧并进院子（front_yard），模型户门前走不进去的格围木栅（yard），
## 院子格都走不到；户前后树高范围内的公告板树不立（shades）。
func test_model_yards_fence_and_porch() -> void:
	var rules: Dictionary = _rules(true)
	var china: Dictionary = Hd2dSceneDesc.section(
		Hd2dSceneDesc.section(Hd2dSceneDesc.section(rules, "houses"), "regions"), "china"
	)
	var per_map: Dictionary = Hd2dSceneDesc.section(
		Hd2dSceneDesc.section(china, "map_rules"), str(SUPPLY_MAP)
	)
	var models: Dictionary = Hd2dSceneDesc.section(per_map, "models")
	models["drop_shallow"] = 3
	models["entries"] = [
		{"model": MODEL_ID, "kinds": ["house"], "min_width": 8, "yard": true, "front_yard": 2},
		{"model": MODEL_ID, "kinds": ["house"], "max_width": 7, "yard": true}
	]
	var geometry: Hd2dCityGeometry = _port(&"china", rules)
	if geometry == null:
		return
	var porched: int = 0
	var fenced: int = 0
	for house: Hd2dCityHouses.House in geometry.houses.houses:
		if not Hd2dCityHouseModels.has(house):
			continue
		var entry: Dictionary = house.get_meta(Hd2dCityHouseModels.META)
		if Hd2dSceneDesc.number(entry, "front_yard", 0) > 0:
			porched += 1
			assert_eq(house.notch_depth, 0, "码头楼退到门廊后面，门对门洞")
		for y: int in range(house.z1, house.z1 + Hd2dCityYards.FRONT_ROWS):
			for x: int in range(house.x0, house.x1):
				var cell: Vector2i = Vector2i(x, y)
				if geometry.houses.yards.has(cell):
					assert_true(Hd2dCityHouseModels.fenced(geometry, cell), "门前院子格 %s 围栅" % cell)
					assert_false(geometry.stands_on(cell), "院子格 %s 走不到" % cell)
					fenced += 1
		var front: Vector2i = Vector2i(house.x0, house.z1)
		assert_true(Hd2dCityHouseModels.shades(geometry, front, 3.0), "户前的树盖住屋面")
		assert_true(
			Hd2dCityHouseModels.shades(geometry, Vector2i(house.x0, house.z0 - 2), 3.0), "户后的树冠冒出屋脊"
		)
		assert_false(
			Hd2dCityHouseModels.shades(geometry, Vector2i(house.x0, house.z1 + 4), 3.0),
			"离户正面超过树高的格照常立树"
		)
	assert_true(porched > 0, "补给港有码头楼并了门廊")
	assert_true(fenced > 0, "模型户门前有围栅的小院")
	assert_false(_root.find_children("YardRails", "", true, false).is_empty(), "立了围栏横杆")


func _rules_for(style: StringName) -> Dictionary:
	var rules: Dictionary = Hd2dSceneDesc.new().city_props().duplicate(true)
	var regions: Dictionary = Hd2dSceneDesc.section(
		Hd2dSceneDesc.section(rules, "houses"), "regions"
	)
	var region_rules: Dictionary = regions[String(style)]
	var per_map: Dictionary = Hd2dSceneDesc.section(
		Hd2dSceneDesc.section(region_rules, "map_rules"), str(SUPPLY_MAP)
	)
	per_map["models"] = {
		"enabled": true, "entries": [{"model": MODEL_ID, "kinds": ["house"], "max_width": 7}]
	}
	return rules


## 已接入的区发布配置打开了模型位，四栋各按 cells 落到地图 100 的码头楼、右侧民居与上方两栋上；
## 没接入的区仍是默认关的预留位。
func test_later_regions_release_slots_on() -> void:
	var props: Dictionary = Hd2dSceneDesc.new().city_props()
	var houses: Dictionary = Hd2dSceneDesc.section(props, "houses")
	for region: StringName in LATER_REGIONS:
		var style: StringName = LATER_REGIONS[region]
		assert_eq(Hd2dCityHouseStyle.style_of(props, SUPPLY_MAP, region), style, "%s 样式" % region)
		var spec: Dictionary = Hd2dCityHouseStyle.house_rules(houses, style, SUPPLY_MAP)
		assert_true(spec.has("models"), "%s 地图 100 有模型位" % region)
		var models: Dictionary = Hd2dSceneDesc.section(spec, "models")
		var open: bool = OPEN_REGIONS.has(region)
		assert_eq(Hd2dSceneDesc.flag(models, "enabled", false), open, "%s 开关" % region)
		if not open:
			continue
		var geometry: Hd2dCityGeometry = _port(region, props)
		if geometry == null:
			return
		var chosen: Array[String] = []
		for house: Hd2dCityHouses.House in geometry.houses.houses:
			if Hd2dCityHouseModels.has(house):
				var entry: Dictionary = house.get_meta(Hd2dCityHouseModels.META)
				chosen.append(Hd2dSceneDesc.text(entry, "model", ""))
		assert_eq(chosen.size(), 4, "%s 四栋都换上模型：%s" % [region, chosen])
		for item: Variant in models.get("entries", []):
			var entry: Dictionary = item
			var id: String = Hd2dSceneDesc.text(entry, "model", "")
			assert_true(chosen.has(id), "%s 落到了户上" % id)


## 三区打开模型位（测试模型）后同样按户换模型，南洋高脚屋也换得上。
func test_later_regions_take_models_when_enabled() -> void:
	for region: StringName in LATER_REGIONS:
		var style: StringName = LATER_REGIONS[region]
		var geometry: Hd2dCityGeometry = _port(region, _rules_for(style))
		if geometry == null:
			return
		var replaced: int = 0
		for house: Hd2dCityHouses.House in geometry.houses.houses:
			if Hd2dCityHouseModels.has(house):
				replaced += 1
		assert_gt(replaced, 0, "%s 有换成模型的户" % region)


## scale（主导 2026-11-14 照效果图校比例）：整体缩小，正面仍贴南墙线、门仍对门。
func test_placement_scale_keeps_front_and_door() -> void:
	var house: Hd2dCityHouses.House = Hd2dCityHouses.House.new()
	house.x0 = 10
	house.x1 = 16
	house.z0 = 5
	house.z1 = 9
	house.wx0 = 10.0
	house.wx1 = 16.0
	house.wz0 = 5.0
	house.wz1 = 9.0
	house.set_meta(Hd2dCityHouseModels.DOOR_META, 13.0)
	var box: AABB = AABB(Vector3(-1, 0, -1), Vector3(2, 2, 2))
	var full: AABB = Hd2dCityHouseModels.placement(house, {}, box, 0.0, 1.0) * box
	var place: Transform3D = Hd2dCityHouseModels.placement(house, {"scale": 0.5}, box, 0.0, 1.0)
	var placed: AABB = place * box
	assert_almost_eq(placed.size.x, full.size.x * 0.5, 0.001, "宽缩一半")
	assert_almost_eq(placed.size.y, full.size.y * 0.5, 0.001, "高缩一半")
	assert_almost_eq(placed.end.z, 9.0, 0.001, "正面贴南墙线")
	assert_almost_eq(placed.get_center().x, 13.0, 0.001, "门对 DOOR_META 记的门")


## 新大陆码头楼让出侧院（side_yard 2）：左两列并进院子，户收窄，门仍对门道中心；尖桩围在侧院、不在户正面前。
func test_americas_dock_side_yard() -> void:
	var geometry: Hd2dCityGeometry = _port(&"americas", Hd2dSceneDesc.new().city_props())
	if geometry == null:
		return
	var dock: Hd2dCityHouses.House = null
	for house: Hd2dCityHouses.House in geometry.houses.houses:
		if Hd2dCityHouseModels.has(house) and house.has_meta(Hd2dCityHouseModels.DOOR_META):
			dock = house
	assert_not_null(dock, "码头楼让了侧院")
	if dock == null:
		return
	var door: float = dock.get_meta(Hd2dCityHouseModels.DOOR_META)
	assert_true(door > dock.wx0 and door < dock.wx1, "门在收窄后的户宽里")
	for y: int in range(dock.z0, dock.z1):
		for x: int in range(dock.x0 - 2, dock.x0):
			assert_true(geometry.houses.yards.has(Vector2i(x, y)), "%d,%d 并进侧院" % [x, y])
	for key: Variant in Hd2dCityPalisade.edges(geometry).keys():
		var cell: Vector2i = key[0]
		var front: bool = cell.x >= dock.x0 and cell.x < dock.x1 and cell.y >= dock.z1
		assert_false(front and cell.y < dock.z1 + 3, "尖桩 %s 不挡码头楼正面" % cell)


## plants：南洋右侧民居右后方照效果图立芭蕉丛精灵。
func test_sea_banana_clump_planted() -> void:
	var geometry: Hd2dCityGeometry = _port(&"southeast_asia", Hd2dSceneDesc.new().city_props())
	if geometry == null:
		return
	var found: Array[Node] = _root.find_children("Plant_banana_clump_*", "", true, false)
	assert_eq(found.size(), 1, "立了一丛芭蕉")
	assert_not_null(geometry.art_texture("flora", "banana_clump"), "芭蕉丛精灵能解析")


## mat_from：地面键借别区的材质，没写的照本港文化区。
func test_mat_from_borrows_region() -> void:
	var geometry: Hd2dCityGeometry = _port(&"americas", Hd2dSceneDesc.new().city_props())
	if geometry == null:
		return
	assert_eq(Hd2dCityPaving.mat_region(geometry, "mat", "ground_grass"), "americas", "没写照本区")
	var rules: Dictionary = geometry.prop_rules.duplicate(true)
	var keys: Dictionary = Hd2dSceneDesc.section(
		Hd2dSceneDesc.section(Hd2dSceneDesc.section(rules, "paving"), "map_regions"),
		str(SUPPLY_MAP)
	)
	var own: Dictionary = Hd2dSceneDesc.section(keys, "americas_outpost")
	own["mat_from"] = {"ground_grass": "southeast_asia"}
	geometry.prop_rules = rules
	assert_eq(Hd2dCityPaving.mat_region(geometry, "mat", "ground_grass"), "southeast_asia", "借南洋")
	assert_eq(Hd2dCityPaving.mat_region(geometry, "flora", "ground_grass"), "americas", "只借材质")


## 非洲码头楼侧院照效果图栽一棵猴面包树（yard_tree，不按离墙缩小）；地面借南洋的土与草（mat_from），院子与屋周铺草皮。
func test_africa_side_yard_baobab_and_grass() -> void:
	var geometry: Hd2dCityGeometry = _port(&"africa", Hd2dSceneDesc.new().city_props())
	if geometry == null:
		return
	var trees: Array = geometry.houses.yard_trees
	assert_eq(trees.size(), 1, "侧院记了一棵树")
	if trees.size() == 1:
		var item: Array = trees[0]
		assert_true(geometry.houses.yards.has(item[0]), "树在侧院格上")
		assert_eq(str(item[1]), "baobab", "猴面包树")
	assert_eq(Hd2dCityPaving.mat_region(geometry, "mat", "ground_grass"), "southeast_asia", "借南洋草")
	assert_eq(Hd2dCityPaving.mat_region(geometry, "mat", "ground_dirt"), "southeast_asia", "借南洋土")
	var keys: Dictionary = Hd2dCityPaving.keys_for(geometry)
	assert_eq(Hd2dSceneDesc.text(keys, "yard", ""), "ground_grass", "院子铺草皮")
	assert_gt(int(Hd2dSceneDesc.number(keys, "around_models", 0)), 0, "屋周铺草皮")


## 印度普通港 B（科泽科德 92，主导 2026-11-14）：设施换木阳台楼、门廊长楼、教会；fill_front 把模型户
## 南墙线前一行不归户的门廊墙格并进院子，模型前面不再立砖墩，门格照旧。
func test_india_fill_front_clears_porch_walls() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	var path: String = directory.path_join("maps/city/%03d.json" % 92)
	if directory.is_empty() or not FileAccess.file_exists(path):
		pending("真实城市地图须设置 NEWKOUKAI2_DATA；缺数据不计为通过")
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var row: Dictionary = parsed if parsed is Dictionary else {}
	var map: CityMapDef = CityMapDef.from_dict(row)
	var art: ArtResolver = ArtResolver.new()
	var reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
	var geometry: Hd2dCityGeometry = Hd2dCityGeometry.new(
		map, reader.tileset(map.tileset_id), 1.0, art, &"india"
	)
	geometry.prop_rules = reader.city_props()
	add_child_autofree(geometry.build())
	var models: Dictionary = {}
	for house: Hd2dCityHouses.House in geometry.houses.houses:
		if not Hd2dCityHouseModels.has(house):
			continue
		var entry: Dictionary = house.get_meta(Hd2dCityHouseModels.META)
		models[str(entry.get("model", ""))] = true
		for x: int in range(house.x0, house.x1):
			var cell: Vector2i = Vector2i(x, house.z1)
			var kind: String = geometry.category(cell)
			if kind in Hd2dCityPaving.BUILDING and kind != "door":
				assert_true(geometry.houses.covers(cell), "%s 门廊墙格已接管" % cell)
	for key: String in ["f_balcony", "f_porch_long", "church", "house_tile"]:
		assert_true(models.has("hd2d:city:india:model:" + key), "换上了 %s" % key)


## 测试模型用完就清，不串到别的用例（模型缓存按资源路径作键，跨解析器共用）。
func after_each() -> void:
	Hd2dCityHouseModels.forget_primed()
