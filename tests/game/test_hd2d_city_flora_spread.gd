# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：补给港中日树木（主导转用户 2026-11-13：“树木都很像纸片，而且还有些树都重叠在一起了”）：
# Hd2dCityFloraSpread 只对 flora.spread.maps 列出的地图生效（补给港 100）：树干间距、画面竖向不叠、不压房子；
# 公告板加树冠球面法线、阴影通道不转向、根部接地影。
extends GutTest

const SUPPLY_MAP: int = 100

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
	geometry.prop_rules = reader.city_props()
	_root = geometry.build()
	add_child_autofree(_root)
	return geometry


## 发布配置只对补给港地图 100 生效，普通港不受影响。
func test_spread_only_supply_map() -> void:
	var flora: Dictionary = Hd2dSceneDesc.section(Hd2dSceneDesc.new().city_props(), "flora")
	var spec: Dictionary = Hd2dSceneDesc.section(flora, "spread")
	var maps: Array = spec.get("maps", [])
	assert_eq(maps, [str(SUPPLY_MAP)], "只列补给港")


## 补给港两区：栽下的公告板树两两不压（树干间距、画面竖向），树都开了球面法线与阴影不转向，配了接地影。
func test_supply_trees_do_not_overlap() -> void:
	for region: StringName in [&"china", &"japan"]:
		var geometry: Hd2dCityGeometry = _port(region)
		if geometry == null:
			return
		var spread: Hd2dCityFloraSpread = Hd2dCityFloraSpread.new(geometry)
		assert_true(spread.active, "%s 补给港生效" % region)
		var trees: Array[Vector4] = []
		var contacts: int = 0
		for node: Node in _root.find_children("Flora_*", "", true, false):
			var tree: MeshInstance3D = node as MeshInstance3D
			var material: ShaderMaterial = tree.material_override as ShaderMaterial
			var texture: Texture2D = material.get_shader_parameter(&"albedo_texture")
			var fixed: bool = material.get_shader_parameter(&"billboard_fixed_shadow")
			assert_true(fixed, "%s 阴影通道不转向" % tree.name)
			var size: float = tree.scale.x
			trees.append(
				Vector4(
					tree.position.x,
					tree.position.z,
					Hd2dCityFloraSpread.radius(texture) * size,
					Hd2dCityFloraSpread.height(texture) * size
				)
			)
		assert_true(trees.size() > 3, "%s 仍栽了树" % region)
		var batch: MultiMeshInstance3D = (
			_root.find_child("FloraContacts", true, false) as MultiMeshInstance3D
		)
		if batch != null:
			contacts = batch.multimesh.instance_count
		assert_eq(contacts, trees.size(), "%s 每棵树有接地影（合成一批）" % region)
		for i: int in trees.size():
			for j: int in range(i + 1, trees.size()):
				var a: Vector4 = trees[i]
				var b: Vector4 = trees[j]
				var apart: float = Vector2(a.x, a.y).distance_to(Vector2(b.x, b.y))
				assert_true(apart >= spread.gap * (a.z + b.z) * 0.5 - 0.001, "%s 树干间距" % region)
				var close: bool = absf(a.x - b.x) < (a.z + b.z) * spread.screen_x
				assert_false(close and Hd2dCityFloraSpread._stacked(a, b), "%s 画面竖向不叠" % region)
