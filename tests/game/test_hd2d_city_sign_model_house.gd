# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：澳门 95 中国 A 试产（主导 2026-11-20）：码头屋换成外部模型后很窄，挂牌按规则右偏 1.6 米，铁臂落到了右邻那户墙前。
# 没开 door_safe 的样式里，门所在那户换成模型时也按户限位：铁臂根部落在本户正面墙上（必要时换到左侧或收进屋角）。
extends GutTest

const MACAU_MAP: int = 95
const MODEL_ID: String = "test:city:sign_model_house"
## 澳门港务所（码头，建筑 3）的门位。
const DOCK_DOOR: Vector2i = Vector2i(50, 28)
## 浮点容差（米）。
const EPSILON: float = 0.001

var _signs: Hd2dCitySigns = null


func _port() -> Hd2dCityGeometry:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	var path: String = directory.path_join("maps/city/%03d.json" % MACAU_MAP)
	if directory.is_empty() or not FileAccess.file_exists(path):
		pending("真实城市地图须设置 NEWKOUKAI2_DATA；缺数据不计为通过")
		return null
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var row: Dictionary = parsed if parsed is Dictionary else {}
	var map: CityMapDef = CityMapDef.from_dict(row)
	var art: ArtResolver = ArtResolver.new()
	var reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
	var geometry: Hd2dCityGeometry = Hd2dCityGeometry.new(
		map, reader.tileset(map.tileset_id), 1.0, art, &"china"
	)
	_signs = Hd2dCitySigns.new(reader.city_signs(), art)
	geometry.door_decals = Hd2dCityView.door_decals(map, _signs)
	Hd2dCitySigns.bind_to(_signs, geometry)
	geometry.prop_rules = _rules()
	Hd2dCityHouseModels.prime(art, MODEL_ID, _box_scene())
	var root: Node3D = geometry.build()
	add_child_autofree(root)
	return geometry


## 中国区在澳门打开模型：码头那户（含门位）与全部普通户都换成测试模型。
func _rules() -> Dictionary:
	var rules: Dictionary = Hd2dSceneDesc.new().city_props().duplicate(true)
	var regions: Dictionary = Hd2dSceneDesc.section(
		Hd2dSceneDesc.section(rules, "houses"), "regions"
	)
	var china: Dictionary = regions["china"]
	if not china.has("map_rules"):
		china["map_rules"] = {}
	var maps: Dictionary = china["map_rules"]
	var dock: String = "%d,%d" % [DOCK_DOOR.x, DOCK_DOOR.y]
	var above: String = "%d,%d" % [DOCK_DOOR.x, DOCK_DOOR.y - 1]
	maps[str(MACAU_MAP)] = {
		"models":
		{
			"enabled": true,
			"drop_below": 3,
			"entries":
			[
				{"model": MODEL_ID, "cells": [dock, above]},
				{"model": MODEL_ID, "kinds": ["house"]},
			],
		}
	}
	return rules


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


## 码头屋换成模型后，挂牌按本户限位：铁臂根部在本户正面墙两端之间，不落到邻户墙前。
func test_dock_sign_arm_stays_on_own_model_house() -> void:
	var geometry: Hd2dCityGeometry = _port()
	if geometry == null:
		return
	var house: Hd2dCityHouses.House = _model_house(DOCK_DOOR, geometry)
	assert_not_null(house, "码头门所在那户换成了模型，取得到户")
	if house == null:
		return
	assert_true(Hd2dCityHouseModels.has(house))
	var root_x: float = _signs.anchor(DOCK_DOOR).x + _signs._side_offset(DOCK_DOOR)
	assert_between(root_x, house.wx0 - EPSILON, house.wx1 + EPSILON, "铁臂根部落在本户正面墙上")


## 澳门所有设施门：门所在那户是模型户时，铁臂根部都在本户墙两端之间。
func test_every_model_house_sign_stays_on_its_wall() -> void:
	var geometry: Hd2dCityGeometry = _port()
	if geometry == null:
		return
	var checked: int = 0
	for door: Dictionary in geometry.map.doors:
		var x: int = door["x"]
		var y: int = door["y"]
		var cell: Vector2i = Vector2i(x, y)
		var building: int = door["building_id"]
		if not Hd2dCitySigns.is_valid_door(geometry.map, cell, building):
			continue
		var house: Hd2dCityHouses.House = _model_house(cell, geometry)
		if house == null:
			continue
		checked += 1
		var root_x: float = _signs.anchor(cell).x + _signs._side_offset(cell)
		assert_between(root_x, house.wx0 - EPSILON, house.wx1 + EPSILON, "建筑 %d 铁臂在本户墙上" % building)
	assert_gt(checked, 0, "至少有一处设施门落在模型户上")


## 盖住门两格（门位与右一列，门所在行与上一行）的模型户；用例自己找，不依赖被测代码。
func _model_house(door: Vector2i, geometry: Hd2dCityGeometry) -> Hd2dCityHouses.House:
	var covered: Dictionary = geometry.houses._covered
	for row: int in [door.y, door.y - 1]:
		for column: int in [door.x, door.x + 1]:
			var cell: Vector2i = Vector2i(column, row)
			if covered.has(cell):
				var house: Hd2dCityHouses.House = covered[cell]
				if Hd2dCityHouseModels.has(house):
					return house
	return null


## 测试模型用完就清，不串到别的用例（模型缓存按资源路径作键，跨解析器共用）。
func after_each() -> void:
	Hd2dCityHouseModels.forget_primed()
