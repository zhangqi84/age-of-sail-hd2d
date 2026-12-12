# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：主导 2026-11-22 转用户（地摊“用1.25倍那版……再往门边侧处放远一点，不要贴着建筑物那么近”）：
# 印度门旁地摊 prop_mat_stall 按 flank_space 摆在户侧墙外，离任何户墙不少于 wall_gap 米、朝南不转、不压街面铺装。
extends GutTest

const INDIA: Array[int] = [81, 82, 83, 85, 92]
const STALL: String = "hd2d:city:india:model:prop_mat_stall"


func _geometry(id: int) -> Hd2dCityGeometry:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	var path: String = directory.path_join("maps/city/%03d.json" % id)
	if directory.is_empty() or not PackFiles.exists(path):
		pending("真实城市地图须设置 NEWKOUKAI2_DATA；缺数据不计为通过")
		return null
	var parsed: Variant = JSON.parse_string(PackFiles.read_text(path))
	var row: Dictionary = parsed if parsed is Dictionary else {}
	var map: CityMapDef = CityMapDef.from_dict(row)
	var reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
	var geometry: Hd2dCityGeometry = Hd2dCityGeometry.new(
		map, reader.tileset(map.tileset_id), 1.0, ArtResolver.new(), &"india"
	)
	geometry.prop_rules = reader.city_props()
	return geometry


func test_stalls_keep_clear_of_walls() -> void:
	var total: int = 0
	for id: int in INDIA:
		var geometry: Hd2dCityGeometry = _geometry(id)
		if geometry == null:
			return
		var root: Node3D = geometry.build()
		add_child_autofree(root)
		var found: Dictionary = Hd2dCityFlankSpace.spec(geometry, STALL)
		assert_false(found.is_empty(), "港 %d 登记了地摊摆位" % id)
		var size: Array = found.get("size", [])
		var wide: float = size[0]
		var deep: float = size[1]
		var gap: float = Hd2dSceneDesc.number(found, "wall_gap", 0.0)
		var street: String = Hd2dSceneDesc.text(Hd2dCityPaving.keys_for(geometry), "street", "")
		for node: Node in root.find_children("Prop_prop_mat_stall_*", "", true, false):
			var stall: Node3D = node
			total += 1
			var label: String = "港 %d %s" % [id, stall.name]
			assert_almost_eq(stall.rotation.y, 0.0, 0.001, label + " 朝南不转")
			var at: Vector3 = stall.position
			var rect: Rect2 = Rect2(at.x - wide * 0.5, at.z - deep * 0.5, wide, deep)
			for house: Hd2dCityHouses.House in geometry.houses.houses:
				var wall: Rect2 = Rect2(
					house.wx0, house.wz0, house.wx1 - house.wx0, house.wz1 - house.wz0
				)
				assert_false(
					wall.grow(gap - 0.01).intersects(rect),
					"%s 离户 %d,%d 的墙不少于 %.1f 米" % [label, house.x0, house.z0, gap]
				)
			for cell: Vector2i in Hd2dCityFlankSpace._cells(geometry, rect):
				assert_ne(geometry.art_key(cell, "material"), street, label + " 不压街面铺装")
	gut.p("印度五港门旁地摊 %d 件" % total)
	assert_gt(total, 0, "印度五港仍摆得下地摊")


## 只登记在印度区。
func test_flank_space_only_in_india() -> void:
	var regions: Dictionary = Hd2dSceneDesc.section(
		Hd2dSceneDesc.section(Hd2dSceneDesc.new().city_props(), "houses"), "regions"
	)
	for style: Variant in regions:
		var spec: Dictionary = Hd2dSceneDesc.section(regions, str(style))
		assert_eq(spec.has("flank_space"), str(style) == "india", "%s 区" % style)
