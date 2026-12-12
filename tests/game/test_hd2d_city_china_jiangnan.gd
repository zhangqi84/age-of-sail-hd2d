# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：中国 A 江南粉墙黛瓦推广到中国 4 港（用户 2026-11-20 批准，摆法规则主导定）：泉州 94、澳门 95、长安 97 共用
# model_sets.jiangnan，河内 96 单独一条开关；模型段与地面段都带 requires，美术键缺任何一个整段不生效（画面同未配置），
# 美术件入库后自动生效。
extends GutTest

const CHINA_MAPS: Array[int] = [94, 95, 96, 97]
const MACAU: int = 95
const CHANGAN: int = 97
const HOUSE: String = "hd2d:city:china:model:jn_house"
const MODELS: Array[String] = [
	"hd2d:city:china:model:jn_dock",
	"hd2d:city:china:model:jn_house",
	"hd2d:city:china:model:jn_court",
	"hd2d:city:china:model:jn_shop3",
	"hd2d:city:china:model:jn_shop5",
	"hd2d:city:china:model:jn_shop7",
	"hd2d:city:china:model:jn_court_s",
]
## 美术 2026-11-20 入本地分支的变体（不进 requires）。
const VARIANTS: Array[String] = [
	"hd2d:city:china:model:jn_house_b",
	"hd2d:city:china:model:jn_house_c",
	"hd2d:city:china:model:jn_court_b",
	"hd2d:city:china:model:jn_shop3_b",
	"hd2d:city:china:model:jn_shop5_b",
	"hd2d:city:china:model:jn_court_s_b",
]
const PAVE: String = "hd2d:city:china:mat:ground_paving_jn"

var _signs: Hd2dCitySigns = null
var _temp: String = ""


func after_each() -> void:
	Hd2dCityHouseModels.forget_primed()
	if not _temp.is_empty():
		DirAccess.remove_absolute(_temp.path_join("hd2d/index.json"))
		DirAccess.remove_absolute(_temp.path_join("hd2d"))
		DirAccess.remove_absolute(_temp)
		_temp = ""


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
		map, reader.tileset(map.tileset_id), 1.0, art, &"china"
	)
	_signs = Hd2dCitySigns.new(reader.city_signs(), art, 1.0)
	geometry.door_decals = Hd2dCityView.door_decals(map, _signs)
	Hd2dCitySigns.bind_to(_signs, geometry)
	geometry.prop_rules = rules
	add_child_autofree(geometry.build())
	return geometry


## 发布配置去掉中国四港这次新加的段（模型套引用、四港地面），即推广前的样子。
func _without_rollout(rules: Dictionary) -> Dictionary:
	var copy: Dictionary = rules.duplicate(true)
	var china: Dictionary = copy["houses"]["regions"]["china"]
	var map_rules: Dictionary = china.get("map_rules", {})
	for map_id: int in CHINA_MAPS:
		map_rules.erase(str(map_id))
	china.erase("model_sets")
	var paving: Dictionary = copy["paving"]
	var maps: Array = paving["maps"]
	var regions: Dictionary = paving["map_regions"]
	for map_id: int in CHINA_MAPS:
		maps.erase(str(map_id))
		regions.erase(str(map_id))
	return copy


## 去掉 requires（模拟美术件已入库），并给模型键注入测试盒子模型。
func _with_art(rules: Dictionary, art: ArtResolver) -> Dictionary:
	var copy: Dictionary = rules.duplicate(true)
	var jiangnan: Dictionary = copy["houses"]["regions"]["china"]["model_sets"]["jiangnan"]
	jiangnan.erase("requires")
	for map_id: int in CHINA_MAPS:
		var keys: Dictionary = copy["paving"]["map_regions"][str(map_id)]["china"]
		keys.erase("requires")
	for id: String in MODELS + VARIANTS:
		Hd2dCityHouseModels.prime(art, id, _box_scene())
	return copy


## 澳门道观（建筑 10，门 33,54）那户挑定的件。
func _court_door(geometry: Hd2dCityGeometry) -> String:
	var house: Hd2dCityHouses.House = Hd2dCitySigns._model_house_at(Vector2i(33, 54), geometry)
	if house == null:
		return ""
	var entry: Dictionary = house.get_meta(Hd2dCityHouseModels.META)
	return Hd2dCityHouseModels.pick(house, entry)


## 变体键去掉后缀 _b、_c，归到基础件。
func _base(id: String) -> String:
	for suffix: String in ["_b", "_c"]:
		if id.ends_with(suffix):
			return id.left(id.length() - suffix.length())
	return id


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


## 江南模型套的 requires 是否都在美术索引里（main 上缺件为假；叠了美术分支定稿件的合并树、发布包为真）。
func _art_present(rules: Dictionary, art: ArtResolver) -> bool:
	var jiangnan: Dictionary = rules["houses"]["regions"]["china"]["model_sets"]["jiangnan"]
	return Hd2dCityHouseStyle.available(art, jiangnan)


## 缺件（main 现状）：中国四港分户、模型、地面与挂牌都和没配推广时一样，模型格为 0。
## 有件（合并树、发布包带美术分支定稿 jn_*，按设计自动生效）：每港都换上江南模型，落位合法——
## 铺面按沿街宽、宅院后方有落脚处（不压可走格与别户）、占地不压水与岸；每扇有效门都还有挂牌，铺上门连路网。
func test_ports_follow_art_availability() -> void:
	var rules: Dictionary = Hd2dSceneDesc.new().city_props()
	for map_id: int in CHINA_MAPS:
		var map: CityMapDef = _map(map_id)
		if map == null:
			pending("真实城市地图须设置 NEWKOUKAI2_DATA；缺数据不计为通过")
			return
		var art: ArtResolver = ArtResolver.new()
		var geometry: Hd2dCityGeometry = _build(map, rules, art)
		var now: Array = _signature(geometry)
		var before: Array = _signature(_build(map, _without_rollout(rules), ArtResolver.new()))
		var count: int = now[1]
		if not _art_present(rules, art):
			assert_eq(now, before, "地图 %d 缺美术件时与推广前一致" % map_id)
			assert_eq(count, 0, "地图 %d 缺件不换模型" % map_id)
			continue
		gut.p("NK2_JIANGNAN map=%d models=%d（美术件已入索引）" % [map_id, count])
		assert_gt(count, 0, "地图 %d 有件：换上江南模型" % map_id)
		var anchors_now: Array = now[3]
		var anchors_before: Array = before[3]
		assert_eq(anchors_now.size(), anchors_before.size(), "地图 %d 每扇有效门都还有挂牌" % map_id)
		assert_false(geometry._paving.is_empty(), "地图 %d 铺上门连路网" % map_id)
		_assert_placements_legal(geometry, map_id)


## 有件时逐户核落位：模型户的占地格不压水、不压岸，铺面、宅院按沿街宽，宅院后方有落脚处。
func _assert_placements_legal(geometry: Hd2dCityGeometry, map_id: int) -> void:
	for house: Hd2dCityHouses.House in geometry.houses.houses:
		if not Hd2dCityHouseModels.has(house):
			continue
		var entry: Dictionary = house.get_meta(Hd2dCityHouseModels.META)
		var id: String = _base(Hd2dCityHouseModels.pick(house, entry))
		var label: String = "地图 %d 户 %d,%d %s" % [map_id, house.x0, house.z0, id]
		var bad: Array[Vector2i] = []
		for z: int in range(house.z0, house.z1):
			for x: int in range(house.x0, house.x1):
				var cell: Vector2i = Vector2i(x, z)
				if geometry.category(cell) in ["water", "shore"]:
					bad.append(cell)
		assert_true(bad.is_empty(), label + " 占地不压水、不压岸" + " %s" % [bad])
		var width: int = house.x1 - house.x0
		match id:
			"hd2d:city:china:model:jn_shop3":
				assert_true(width <= 7, label + " 3 间铺面只放 7 格以内")
			"hd2d:city:china:model:jn_shop5":
				assert_true(width >= 8 and width <= 10, label + " 5 间铺面放 8–10 格")
			"hd2d:city:china:model:jn_court", "hd2d:city:china:model:jn_court_s":
				assert_true(width >= 10, label + " 宅院只放 10 格以上")
				assert_true(
					Hd2dCityHouseModels._room_behind(geometry.houses, house, entry),
					label + " 宅院后方有落脚处"
				)


## 美术件齐：澳门码头户换码头屋，设施户按沿街宽换铺面 3／5／7 间，宅院只给够宽的道观、行会、王宫且后方有落脚处，
## 普通户换民居；四港都铺上门连路网。
func test_present_art_applies_rules_in_macau() -> void:
	var map: CityMapDef = _map(MACAU)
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
		match id:
			"hd2d:city:china:model:jn_shop3":
				assert_true(width <= 7, "3 间铺面只放 7 格以内 x%d" % house.x0)
			"hd2d:city:china:model:jn_shop5":
				assert_true(width >= 8 and width <= 10, "5 间铺面放 8–10 格 x%d" % house.x0)
			"hd2d:city:china:model:jn_court", "hd2d:city:china:model:jn_court_s":
				assert_true(width >= 10, "宅院只放 10 格以上 x%d" % house.x0)
				assert_true(Hd2dCityHouseModels._room_behind(geometry.houses, house, entry))
	var docks: int = found.get("hd2d:city:china:model:jn_dock", 0)
	var shops: int = found.get("hd2d:city:china:model:jn_shop3", 0)
	var homes: int = found.get("hd2d:city:china:model:jn_house", 0)
	var shallow: int = found.get("hd2d:city:china:model:jn_court_s", 0)
	assert_eq(docks, 1, "港务所户换码头屋")
	assert_eq(shallow, 1, "澳门道观户后方放不下原宅院，换浅进深宅院")
	assert_eq(_court_door(geometry), "hd2d:city:china:model:jn_court_s", "道观用朱漆钉门件")
	assert_gt(shops, 0)
	assert_gt(homes, 0, "普通户换民居")
	assert_false(geometry._paving.is_empty(), "铺上门连路网")


## 宅院伸出处压到可走格或别户时换浅进深宅院，再放不下回退铺面（澳门道观户 10 格宽：结果须与落脚检查一致）。
func test_court_falls_back_without_room() -> void:
	var map: CityMapDef = _map(MACAU)
	if map == null:
		pending("真实城市地图须设置 NEWKOUKAI2_DATA；缺数据不计为通过")
		return
	var art: ArtResolver = ArtResolver.new()
	var rules: Dictionary = _with_art(Hd2dSceneDesc.new().city_props(), art)
	var geometry: Hd2dCityGeometry = _build(map, rules, art)
	var jiangnan: Dictionary = rules["houses"]["regions"]["china"]["model_sets"]["jiangnan"]
	var all: Array = jiangnan["entries"]
	var courts: Array = all.slice(1, 5)
	var checked: int = 0
	for house: Hd2dCityHouses.House in geometry.houses.houses:
		var expected: String = ""
		var wide: bool = false
		for raw: Variant in courts:
			var court: Dictionary = raw
			if not Hd2dCityHouseModels._matches(house, court, geometry.houses):
				continue
			wide = true
			if Hd2dCityHouseModels._room_behind(geometry.houses, house, court):
				expected = court["model"]
				break
		if not wide:
			continue
		checked += 1
		if expected.is_empty():
			expected = "hd2d:city:china:model:jn_shop5"
		var entry: Dictionary = house.get_meta(Hd2dCityHouseModels.META)
		var got: String = Hd2dCityHouseModels.pick(house, entry)
		assert_eq(_base(got) if expected.ends_with("shop5") else got, expected, "放得下哪件宅院用哪件、门色按设施")
	assert_gt(checked, 0, "澳门有够宽的道观户")


## 长安南排民居（主导 2026-11-20）：同排相邻两户不连着同一件，马头墙 jn_house_b 与其余件交替，三件都出现。
func test_houses_vary_along_rows_in_changan() -> void:
	var map: CityMapDef = _map(CHANGAN)
	if map == null:
		pending("真实城市地图须设置 NEWKOUKAI2_DATA；缺数据不计为通过")
		return
	var art: ArtResolver = ArtResolver.new()
	var geometry: Hd2dCityGeometry = _build(
		map, _with_art(Hd2dSceneDesc.new().city_props(), art), art
	)
	var by_east: Dictionary = {}
	var homes: Array[Hd2dCityHouses.House] = []
	for house: Hd2dCityHouses.House in geometry.houses.houses:
		if not Hd2dCityHouseModels.has(house):
			continue
		var entry: Dictionary = house.get_meta(Hd2dCityHouseModels.META)
		var id: String = Hd2dCityHouseModels.pick(house, entry)
		if id.begins_with(HOUSE):
			by_east[Vector2i(house.x1, house.z0)] = id
			homes.append(house)
	var seen: Dictionary = {}
	var pairs: int = 0
	for house: Hd2dCityHouses.House in homes:
		var entry: Dictionary = house.get_meta(Hd2dCityHouseModels.META)
		var id: String = Hd2dCityHouseModels.pick(house, entry)
		seen[id] = true
		var west: String = by_east.get(Vector2i(house.x0, house.z0), "")
		if west.is_empty():
			continue
		pairs += 1
		assert_ne(id, west, "x%d,z%d 与西邻不同件" % [house.x0, house.z0])
		assert_true(id == HOUSE + "_b" or west == HOUSE + "_b", "马头墙与其余件交替 x%d" % house.x0)
	assert_gt(pairs, 5, "长安有成排相邻的民居")
	assert_eq(seen.size(), 3, "民居三件都出现")


## 码头屋挂牌 sign.side=corner：铁臂根部在本户较宽一侧墙角里 WALL_MARGIN，不压门旁窗。
func test_dock_sign_hangs_at_corner() -> void:
	var map: CityMapDef = _map(MACAU)
	if map == null:
		pending("真实城市地图须设置 NEWKOUKAI2_DATA；缺数据不计为通过")
		return
	var art: ArtResolver = ArtResolver.new()
	var geometry: Hd2dCityGeometry = _build(
		map, _with_art(Hd2dSceneDesc.new().city_props(), art), art
	)
	var door: Vector2i = Vector2i(50, 28)
	var house: Hd2dCityHouses.House = Hd2dCitySigns._model_house_at(door, geometry)
	assert_not_null(house)
	if house == null:
		return
	var root: float = _signs.anchor(door).x + _signs._side_offset(door)
	var near: float = minf(absf(root - house.wx0), absf(house.wx1 - root))
	assert_almost_eq(near, Hd2dCitySigns.WALL_MARGIN, 0.001, "挂在墙角里")


## 变体：model 写数组时按户位置散列挑，同一户每次一样，多户能分到不同件。
func test_variants_pick_stably_by_position() -> void:
	var entry: Dictionary = {"model": ["a", "b", "c"]}
	var seen: Dictionary = {}
	for x: int in range(0, 40, 4):
		var house: Hd2dCityHouses.House = Hd2dCityHouses.House.new()
		house.x0 = x
		house.z0 = 10
		var first: String = Hd2dCityHouseModels.pick(house, entry)
		assert_eq(Hd2dCityHouseModels.pick(house, entry), first)
		seen[first] = true
	assert_gt(seen.size(), 1, "不同户能分到不同变体")
	var single: Hd2dCityHouses.House = Hd2dCityHouses.House.new()
	assert_eq(Hd2dCityHouseModels.pick(single, {"model": "only"}), "only")


## requires：键全在美术索引里才生效；没写为真；缺解析器为假。
func test_requires_checks_art_index() -> void:
	_temp = OS.get_user_data_dir().path_join("jn_index_%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(_temp.path_join("hd2d"))
	var file: FileAccess = FileAccess.open(_temp.path_join("hd2d/index.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify({"assets": {PAVE: "city/china/mat/ground_paving_jn.png"}}))
	file.close()
	var art: ArtResolver = ArtResolver.new()
	art.art_directory = _temp
	assert_true(Hd2dCityHouseStyle.available(art, {"requires": [PAVE]}))
	assert_false(Hd2dCityHouseStyle.available(art, {"requires": [PAVE, MODELS[0]]}))
	assert_true(Hd2dCityHouseStyle.available(art, {}))
	assert_false(Hd2dCityHouseStyle.available(null, {"requires": [PAVE]}))
