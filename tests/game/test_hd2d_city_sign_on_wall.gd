# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：docs/art/hd2d-city.md 9.41（用户 2026-11-09：好多挂牌没挂在墙上，而是悬空挂着）。
# 全港逐块核对门旁挂牌：铁臂根部两侧都落在门所在立面的同一面墙上（不伸出户角、不落在岸沿上），
# 挂点 z 等于那一列墙面的前沿（不离墙、不嵌墙），墙面前没有别的高实心体，墙顶高过铁臂；
# 露天棚的挂牌挂在棚的右前檐柱上，这根柱加高伸出棚檐，铁臂和墙上一样高，不再另立木杆。
extends GutTest

const ARM_HEIGHT: float = 3.05
const ROOT_HALF: float = 0.06


func _data() -> String:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty() or not PackFiles.exists(directory.path_join("tables/ports.json")):
		pending("真实城市地图须设置 NEWKOUKAI2_DATA；缺数据不计为通过")
		return ""
	return directory


func test_every_port_sign_hangs_on_wall_or_shelter_post() -> void:
	var directory: String = _data()
	if directory.is_empty():
		return
	var reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
	var art: ArtResolver = ArtResolver.new("user://missing-data")
	var parsed: Variant = JSON.parse_string(
		PackFiles.read_text(directory.path_join("tables/ports.json"))
	)
	var table: Dictionary = parsed if parsed is Dictionary else {}
	var entries: Array = table.get("entries", [])
	var signs: int = 0
	var sheds: int = 0
	var bad: Array[String] = []
	for raw: Variant in entries:
		var port: Dictionary = raw if raw is Dictionary else {}
		var id: int = port.get("id", -1)
		var map_id: int = port.get("map_id", -1)
		var key: String = port.get("key", "")
		var path: String = directory.path_join("maps/city/%03d.json" % map_id)
		if not PackFiles.exists(path):
			continue
		var row: Variant = JSON.parse_string(PackFiles.read_text(path))
		var fields: Dictionary = row if row is Dictionary else {}
		var map: CityMapDef = CityMapDef.from_dict(fields)
		var geometry: Hd2dCityGeometry = Hd2dCityGeometry.new(
			map, reader.tileset(map.tileset_id), 1.0, art, reader.culture_region(key)
		)
		var maker: Hd2dCitySigns = Hd2dCitySigns.new(reader.city_signs(), art, 1.0)
		geometry.door_decals = Hd2dCityView.door_decals(map, maker)
		Hd2dCitySigns.bind_to(maker, geometry)
		geometry.prop_rules = reader.city_props()
		var root: Node3D = geometry.build()
		for door_raw: Dictionary in map.doors:
			var x: int = door_raw["x"]
			var y: int = door_raw["y"]
			var building: int = door_raw["building_id"]
			var door: Vector2i = Vector2i(x, y)
			if not Hd2dCitySigns.is_valid_door(map, door, building):
				continue
			if maker.key_for(building, map.tileset_id).is_empty():
				continue
			signs += 1
			var at: Vector3 = maker.anchor(door)
			var root_x: float = at.x + maker._side_offset(door)
			var label: String = "港 %d 门 %s 建筑 %d" % [id, door, building]
			if geometry.open_doors.has(door):
				sheds += 1
				var problem: String = _shed_problem(door, at, root_x)
				if not problem.is_empty():
					bad.append("%s：%s" % [label, problem])
				continue
			var reason: String = _wall_problem(geometry, door, at, root_x)
			if not reason.is_empty():
				bad.append("%s：%s" % [label, reason])
		root.free()
	assert_gt(signs, 800, "全港门旁挂牌")
	assert_gt(sheds, 50, "露天棚挂牌")
	assert_eq(bad, [] as Array[String], "挂牌都挂在墙上或檐柱上")


## 露天棚：挂点在右前檐柱南面，铁臂与墙上同高，檐柱加高到铁臂以上。
func _shed_problem(door: Vector2i, at: Vector3, root_x: float) -> String:
	var corner: float = Hd2dCityHouseNative.SHELTER_CORNER
	var post_x: float = door.x + 1.0 + Hd2dCityHouseNative.SHELTER.x * corner
	var post_z: float = (
		door.y
		+ Hd2dCityHouseNative.SHELTER.y * Hd2dCityHouseNative.SHELTER_CORNER
		+ Hd2dCityHouseNative.POST * 0.5
	)
	if absf(root_x - post_x) > 0.01 or absf(at.z - post_z) > 0.01:
		return "没挂在右前檐柱上（%.2f, %.2f）" % [root_x, at.z]
	if absf(at.y) > 0.001:
		return "挂牌没按地面起算（%.2f）" % at.y
	if Hd2dCityHouseNative.SHELTER_SIGN_POST < ARM_HEIGHT + 0.05:
		return "檐柱高 %.2f 低于铁臂" % Hd2dCityHouseNative.SHELTER_SIGN_POST
	return ""


## 门所在立面上铁臂根部那一列的墙：两侧同一面墙、前沿与挂点 z 一致、墙前不挡、墙顶高过铁臂。
func _wall_problem(
	geometry: Hd2dCityGeometry, door: Vector2i, at: Vector3, root_x: float
) -> String:
	var fronts: Array[float] = []
	var tops: Array[float] = []
	for column: int in [floori(root_x - ROOT_HALF), floori(root_x + ROOT_HALF)]:
		var row: int = geometry.door_face(door).y
		if row < 0 or not geometry.is_solid(Vector2i(column, row)):
			return "铁臂根部 x=%.2f 那一列没有墙" % root_x
		var owner: Variant = geometry.houses._covered.get(Vector2i(column, row))
		while geometry.is_solid(Vector2i(column, row + 1)):
			var next: Vector2i = Vector2i(column, row + 1)
			if geometry.houses.yards.has(next):
				break
			if owner != null and geometry.houses._covered.get(next) != owner:
				break
			row += 1
		var ahead: Vector2i = Vector2i(column, row + 1)
		if (
			geometry.is_solid(ahead)
			and not geometry.houses.yards.has(ahead)
			and geometry.height(ahead) > 1.0
		):
			return "墙前 %s 有实心体挡住铁臂" % ahead
		var cell: Vector2i = Vector2i(column, row)
		var top: float = geometry.height(cell)
		if geometry.houses._covered.has(cell):
			var house: Hd2dCityHouses.House = geometry.houses._covered[cell]
			top = house.eave
		fronts.append(row + 1.0)
		tops.append(top)
	if absf(fronts[0] - fronts[1]) > 0.01:
		return "铁臂根部跨在两面墙上"
	if absf(at.z - fronts[0]) > 0.01:
		return "离墙 %.2f 米" % (at.z - fronts[0])
	if minf(tops[0], tops[1]) < ARM_HEIGHT + 0.05:
		return "墙顶 %.2f 低于铁臂" % minf(tops[0], tops[1])
	return ""
