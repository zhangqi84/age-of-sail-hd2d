# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：docs/art/hd2d-city.md 9.42（RC-478（RC-455 后续），用户 2026-12-07 看样张定“统一改矮墩”）：南欧留存格里紧贴某户、
# 一格宽、不嵌在实心体之间、顶面不与相邻留存盒连成一条的独立高柱（3.2 米白墙红瓦方柱）压成 1.1 米矮墙墩，墩身用
# 所贴户墙面、上加压顶石；柱正面的门窗贴花随柱去掉；碰撞与走格不变。北欧、王宫段与“故意不换”的格不受影响。
extends GutTest

const BARCELONA: int = 3
const NAPLES: int = 10
const VENICE: int = 13

## 最近一次 _port 搭出的城市几何根节点。
var _root: Node3D


func _port(map_id: int) -> Hd2dCityGeometry:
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
	geometry.prop_rules = reader.city_props()
	_root = geometry.build()
	add_child_autofree(_root)
	return geometry


## 样张三处（巴塞罗那北贴户南开阔、那不勒斯北邻 3.2 米盒、威尼斯北贴户三面临路）：压成矮墩，墩身取所贴户墙面
## （南欧 plaster_a），格仍是实心（碰撞不变），不再立留存盒。
func test_sample_columns_become_piers() -> void:
	var samples: Dictionary = {
		BARCELONA: Vector2i(11, 39), NAPLES: Vector2i(78, 23), VENICE: Vector2i(37, 26)
	}
	for map_id: int in samples:
		var geometry: Hd2dCityGeometry = _port(map_id)
		if geometry == null:
			return
		var cell: Vector2i = samples[map_id]
		var piers: Dictionary = geometry.houses.piers
		assert_true(piers.has(cell), "港 %d %s 压成矮墩" % [map_id, cell])
		var house: Hd2dCityHouses.House = piers.get(cell)
		assert_eq(house.wall_key if house != null else "", "plaster_a", "港 %d 墩身用所贴户墙面" % map_id)
		assert_true(geometry.is_solid(cell), "港 %d %s 碰撞不变" % [map_id, cell])
		assert_true(geometry.houses.covers(cell), "港 %d %s 不再立留存盒" % [map_id, cell])
		# 墩身走户网格的墙面画法（主导 12-07：与旁边那户同样的墙面，复用同一个材质实例）：所贴户墙面的网格节点
		# 盖住墩格中心 1.1 米以下，压顶石是 wall:prop_stone 的网格。
		var center: Vector3 = Hd2dPicker.square_center(cell, 1.0, 0.5)
		assert_true(_covered_by(_root, "Houses_wall_plaster_a", center), "港 %d 墩身用户墙网格" % map_id)
		var cap: Vector3 = Hd2dPicker.square_center(cell, 1.0, 1.15)
		assert_true(_covered_by(_root, "Houses_wall_prop_stone", cap), "港 %d 有压顶石" % map_id)


## 那不勒斯 (78,23)：原柱正面画着绿百叶窗（立面底行落在柱格上的贴花），柱压矮后不能悬在墩上方，随柱去掉。
func test_window_on_column_goes_with_it() -> void:
	var geometry: Hd2dCityGeometry = _port(NAPLES)
	if geometry == null:
		return
	var pier: Vector2i = Vector2i(78, 23)
	for z: int in range(pier.y - 4, pier.y + 1):
		var cell: Vector2i = Vector2i(pier.x, z)
		if geometry.is_solid(cell) and geometry._face_row(cell) == pier.y:
			assert_eq(geometry._facade_decal(cell), "", "立面落在墩上的 %s 不贴门窗" % cell)


## 不受影响：北欧（伦敦 (42,71) 仍换墙、无矮墩），带王宫段的南欧港（里斯本、塞维利亚、热那亚）没有新墩，
## 巴塞罗那嵌在实心体之间的四格（RC-455 因顶面连成一条故意不换）不压墩。
func test_others_unchanged() -> void:
	for map_id: int in [29, 0, 1, 8]:
		var geometry: Hd2dCityGeometry = _port(map_id)
		if geometry == null:
			return
		assert_eq(geometry.houses.piers.size(), 0, "港 %d 没有新压的矮墩" % map_id)
	var barcelona: Hd2dCityGeometry = _port(BARCELONA)
	if barcelona == null:
		return
	for cell: Vector2i in [Vector2i(50, 16), Vector2i(72, 16), Vector2i(50, 33), Vector2i(72, 33)]:
		assert_false(barcelona.houses.piers.has(cell), "巴塞罗那 %s 嵌在实心体之间，不压墩" % cell)


## 名为 part 的网格节点里有没有一个的包围盒含 point（米）。
func _covered_by(root: Node3D, part: String, point: Vector3) -> bool:
	for node: Node in root.find_children(part, "MeshInstance3D", true, false):
		var item: MeshInstance3D = node
		var box: AABB = item.global_transform * item.get_aabb()
		if box.grow(0.01).has_point(point):
			return true
	return false
