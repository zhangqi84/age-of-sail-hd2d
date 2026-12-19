# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：日本 B 板葺压石町屋重制堺 98、长崎 99（用户 2026-11-19 选定方向，12-07 定“现在排”，摆法照中国 A，线 1 草案
# local/cnjp-b1/日本B-摆放规则草案与美术清单.md）：两港共用 model_sets.machiya_b，模型段带 requires，美术键缺任何一个
# 整段不生效（不分户、不换模型，画面同未配置），美术件入库后自动生效。
extends GutTest

const JAPAN_MAPS: Array[int] = [98, 99]
const SAKAI: int = 98
const NAGASAKI: int = 99
const PREFIX: String = "hd2d:city:japan:model:"
const MODELS: Array[String] = [
	"hd2d:city:japan:model:jp_dock",
	"hd2d:city:japan:model:jp_shop3",
	"hd2d:city:japan:model:jp_shop5",
	"hd2d:city:japan:model:jp_house",
	"hd2d:city:japan:model:jp_house_b",
	"hd2d:city:japan:model:jp_house_c",
	"hd2d:city:japan:model:jp_row2",
]
## 铺面第二版（不进 requires，同中国 A 的变体）。
const VARIANTS: Array[String] = [
	"hd2d:city:japan:model:jp_shop3_b",
	"hd2d:city:japan:model:jp_shop5_b",
]

var _signs: Hd2dCitySigns = null


func after_each() -> void:
	Hd2dCityHouseModels.forget_primed()


func _map(map_id: int) -> CityMapDef:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	var path: String = directory.path_join("maps/city/%03d.json" % map_id)
	if directory.is_empty() or not FileAccess.file_exists(path):
		return null
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var row: Dictionary = parsed if parsed is Dictionary else {}
	return CityMapDef.from_dict(row)


func _build(map: CityMapDef, rules: Dictionary, art: ArtResolver) -> Hd2dCityGeometry:
	var reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
	var geometry: Hd2dCityGeometry = Hd2dCityGeometry.new(
		map, reader.tileset(map.tileset_id), 1.0, art, &"japan"
	)
	_signs = Hd2dCitySigns.new(reader.city_signs(), art, 1.0)
	geometry.door_decals = Hd2dCityView.door_decals(map, _signs)
	Hd2dCitySigns.bind_to(_signs, geometry)
	geometry.prop_rules = rules
	add_child_autofree(geometry.build())
	return geometry


## 发布配置去掉这次新加的段（模型套与两港引用），即重制前的样子。
func _without_rollout(rules: Dictionary) -> Dictionary:
	var copy: Dictionary = rules.duplicate(true)
	var japan: Dictionary = copy["houses"]["regions"]["japan"]
	var map_rules: Dictionary = japan.get("map_rules", {})
	for map_id: int in JAPAN_MAPS:
		map_rules.erase(str(map_id))
	japan.erase("model_sets")
	var paving: Dictionary = copy["paving"]
	var maps: Array = paving["maps"]
	var regions: Dictionary = paving["map_regions"]
	var even: Dictionary = copy["houses"]["even_fit"]
	var even_regions: Array = even["regions"]
	for map_id: int in JAPAN_MAPS:
		maps.erase(str(map_id))
		regions.erase(str(map_id))
		even_regions.erase("japan:%d" % map_id)
	return copy


## 去掉 requires（模拟美术件已入库），并给模型键注入测试盒子模型。
func _with_art(rules: Dictionary, art: ArtResolver) -> Dictionary:
	var copy: Dictionary = rules.duplicate(true)
	var machiya: Dictionary = copy["houses"]["regions"]["japan"]["model_sets"]["machiya_b"]
	machiya.erase("requires")
	for map_id: int in JAPAN_MAPS:
		var keys: Dictionary = copy["paving"]["map_regions"][str(map_id)]["japan"]
		keys.erase("requires")
	for id: String in MODELS + VARIANTS:
		Hd2dCityHouseModels.prime(art, id, _box_scene())
	return copy


func _box_scene() -> PackedScene:
	var root: Node3D = Node3D.new()
	var mesh: MeshInstance3D = MeshInstance3D.new()
	var box: BoxMesh = BoxMesh.new()
	box.size = Vector3(2.0, 3.0, 1.5)
	mesh.mesh = box
	root.add_child(mesh)
	mesh.owner = root
	var scene: PackedScene = PackedScene.new()
	scene.pack(root)
	root.free()
	return scene


## 变体键去掉后缀 _b，归到基础件（民居三版各算各的）。
func _base(id: String) -> String:
	if id.begins_with(PREFIX + "jp_shop") and id.ends_with("_b"):
		return id.left(id.length() - 2)
	return id


func _signature(geometry: Hd2dCityGeometry) -> Array:
	var anchors: Array = []
	for door: Dictionary in geometry.map.doors:
		var x: int = door["x"]
		var y: int = door["y"]
		var building: int = door["building_id"]
		var cell: Vector2i = Vector2i(x, y)
		if Hd2dCitySigns.is_valid_door(geometry.map, cell, building):
			anchors.append([cell, _signs.anchor(cell), _signs._side_offset(cell)])
	var models: int = 0
	for house: Hd2dCityHouses.House in geometry.houses.houses:
		if Hd2dCityHouseModels.has(house):
			models += 1
	return [geometry.houses.houses.size(), models, geometry._paving, anchors]


## 缺件（main 现状）：两港不分户、不换模型，挂牌与地面和重制前一样。
## 有件（叠了美术分支定稿件的合并树、发布包）：两港换上町屋模型，每扇有效门都还有挂牌。
func test_ports_follow_art_availability() -> void:
	var rules: Dictionary = Hd2dSceneDesc.new().city_props()
	var machiya: Dictionary = rules["houses"]["regions"]["japan"]["model_sets"]["machiya_b"]
	for map_id: int in JAPAN_MAPS:
		var map: CityMapDef = _map(map_id)
		if map == null:
			pending("真实城市地图须设置 NEWKOUKAI2_DATA；缺数据不计为通过")
			return
		var art: ArtResolver = ArtResolver.new()
		var now: Array = _signature(_build(map, rules, art))
		var before: Array = _signature(_build(map, _without_rollout(rules), ArtResolver.new()))
		var count: int = now[1]
		if not Hd2dCityHouseStyle.available(art, machiya):
			assert_eq(now, before, "地图 %d 缺美术件时与重制前一致" % map_id)
			assert_eq(count, 0, "地图 %d 缺件不换模型" % map_id)
			continue
		gut.p("NK2_MACHIYA map=%d models=%d（美术件已入索引）" % [map_id, count])
		assert_gt(count, 0, "地图 %d 有件：换上町屋模型" % map_id)
		var anchors_now: Array = now[3]
		var anchors_before: Array = before[3]
		assert_eq(anchors_now.size(), anchors_before.size(), "地图 %d 每扇有效门都还有挂牌" % map_id)


## 件齐时逐户核：码头户换码头屋，设施户按沿街宽换 3／5 间铺面，8–10 格民居换两户连排，5–7 格民居三版交替，
## 占地不压水与岸，不开栅院（与补给港拉开）。
func test_present_art_applies_rules() -> void:
	var totals: Dictionary = {}
	for map_id: int in JAPAN_MAPS:
		var map: CityMapDef = _map(map_id)
		if map == null:
			pending("真实城市地图须设置 NEWKOUKAI2_DATA；缺数据不计为通过")
			return
		var art: ArtResolver = ArtResolver.new()
		var geometry: Hd2dCityGeometry = _build(
			map, _with_art(Hd2dSceneDesc.new().city_props(), art), art
		)
		var found: Dictionary = {}
		for house: Hd2dCityHouses.House in geometry.houses.houses:
			if not Hd2dCityHouseModels.has(house):
				continue
			var entry: Dictionary = house.get_meta(Hd2dCityHouseModels.META)
			var id: String = _base(Hd2dCityHouseModels.pick(house, entry))
			var seen: int = found.get(id, 0)
			found[id] = seen + 1
			var width: int = house.x1 - house.x0
			var label: String = "地图 %d 户 %d,%d %s" % [map_id, house.x0, house.z0, id]
			match id:
				"hd2d:city:japan:model:jp_shop3":
					assert_true(width <= 7, label + " 3 间铺面只放 7 格以内")
				"hd2d:city:japan:model:jp_shop5":
					assert_true(width >= 8 and width <= 10, label + " 5 间铺面放 8–10 格")
				"hd2d:city:japan:model:jp_row2":
					assert_true(width >= 8, label + " 两户连排只放 8 格以上")
			var door_y: int = Hd2dCityDoorFront.door_row(geometry.houses, house)
			if door_y >= 0:
				var below: int = house.z1 - door_y
				assert_true(below >= 1 and below <= 2, label + " 门格在正面一行内，不落进模型")
			for z: int in range(house.z0, house.z1):
				for x: int in range(house.x0, house.x1):
					assert_false(
						geometry.category(Vector2i(x, z)) in ["water", "shore"],
						label + " 占地不压水、不压岸"
					)
		var docks: int = found.get(PREFIX + "jp_dock", 0)
		assert_eq(docks, 1, "地图 %d 港务所户换码头屋" % map_id)
		var roof_look: Dictionary = Hd2dCityBoxes.model_look(geometry, "roof")
		var wall_look: Dictionary = Hd2dCityBoxes.model_look(geometry, "wall")
		var roof_top: String = Hd2dSceneDesc.text(roof_look, "top", "")
		var wall_top: String = Hd2dSceneDesc.text(wall_look, "top", "")
		assert_eq(roof_top, "roof_board_b", "地图 %d 残列屋面改板葺" % map_id)
		assert_eq(wall_top, "wall_earth_b", "地图 %d 矮围墙顶不再是草" % map_id)
		var fenced: int = 0
		for cell: Vector2i in geometry.houses.yards:
			if Hd2dCityHouseModels.fenced(geometry, cell):
				fenced += 1
		assert_eq(fenced, 0, "地图 %d 不围木栅小院（门廊并院只铺街面）" % map_id)
		# 用户 12-08：矮围墙土方块去掉，走不进去的格立细木栅。
		var low: Dictionary = Hd2dCityLowFence.cells(geometry)
		var south: int = 84 if map_id == SAKAI else 19
		for x: int in range(19, 26) if map_id == SAKAI else range(50, 96):
			var foot: Vector2i = Vector2i(x, south)
			var visible: bool = low.get(foot, false)
			assert_true(visible, "地图 %d 南行不可踩的墙脚 %s 必须立栅" % [map_id, foot])
		var shut: int = 0
		for cell: Vector2i in low:
			var blocked: bool = low[cell]
			assert_eq(blocked, not geometry.stands_on(cell), "栅栏按本格脚印判断 %s" % cell)
			shut += 1 if blocked else 0
			var kind: String = geometry.category(cell)
			assert_true(kind in ["wall", "roof"], "地图 %d %s 只改墙类与相连屋面残列" % [map_id, cell])
		assert_gt(shut, 0, "地图 %d 矮围墙改木栅" % map_id)
		# 主导 12-08 晚：不归户的墙类盒体不论高度都不画实心体（堺曾剩 12 格 3.2 米米色方块）。
		var solid_walls: int = 0
		for y: int in map.height:
			for x: int in map.width:
				var spot: Vector2i = Vector2i(x, y)
				if (
					geometry.category(spot) == "wall"
					and geometry.height(spot) > 0.0
					and not geometry.houses.covers(spot)
					and not low.has(spot)
				):
					solid_walls += 1
		assert_eq(solid_walls, 0, "地图 %d 不归户 wall 类实心盒体为 0" % map_id)
		if map_id == 98:
			# 主导 12-08 晚：与去掉的墙块相连的两段 1 格宽屋面残列不画实心体，其余屋面残列数量不变。
			for spot: Vector2i in [
				Vector2i(78, 46),
				Vector2i(78, 47),
				Vector2i(78, 48),
				Vector2i(42, 41),
				Vector2i(42, 42),
				Vector2i(42, 43)
			]:
				assert_true(low.has(spot), "堺 %s 屋面残列改木栅" % spot)
			var roofs: int = 0
			for y: int in map.height:
				for x: int in map.width:
					var spot: Vector2i = Vector2i(x, y)
					if (
						geometry.category(spot) == "roof"
						and geometry.height(spot) > 0.0
						and not geometry.houses.covers(spot)
						and not low.has(spot)
					):
						roofs += 1
			assert_eq(roofs, 16, "堺其余屋面残列 16 格不动")
		if map_id == 98:
			# 主导 12-08：草地只改矮墙周边。造船厂矮墙脚下改土，西岸码头那片草照旧。
			var zones: Dictionary = Hd2dCityPaving.zones(geometry)
			assert_true(zones.has(Vector2i(22, 85)), "堺矮墙脚下草地改背街土")
			assert_false(zones.has(Vector2i(18, 44)), "堺西岸草地照旧")
		for id: String in found:
			var sum: int = totals.get(id, 0)
			var add: int = found[id]
			totals[id] = sum + add
	for id: String in [
		PREFIX + "jp_house", PREFIX + "jp_house_b", PREFIX + "jp_house_c", PREFIX + "jp_shop3"
	]:
		var used: int = totals.get(id, 0)
		assert_gt(used, 0, "两港合计用上 %s" % id)
	var rows: int = totals.get(PREFIX + "jp_row2", 0)
	assert_gt(rows, 0, "长崎宽户换两户连排")
