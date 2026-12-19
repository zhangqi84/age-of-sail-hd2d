# 验收：无（RC-457 港城门轴、分户与屋顶净空校验，表现层）
# RC-457。使用游戏实际的地图补丁、分户层和 GLB。门洞、退台和屋顶不能只测底图。
extends GutTest


func test_split_respects_both_door_columns() -> void:
	var plots: Array[Vector2i] = [Vector2i(1, 12)]
	var left: Array[int] = [2]
	var right: Array[int] = [9]
	var pair: Array[int] = [2, 9]
	assert_eq(Hd2dCityFrontage.divide(plots, left), [Vector2i(1, 5), Vector2i(5, 12)])
	assert_eq(Hd2dCityFrontage.divide(plots, right), [Vector2i(1, 8), Vector2i(8, 12)])
	assert_eq(Hd2dCityFrontage.divide(plots, pair), plots)


func test_street_meshes_and_palace_thresholds() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty() or not PackFiles.dir_exists(directory.path_join("maps/city")):
		pending("实景核对需要 NEWKOUKAI2_DATA 下的城市地图")
		return
	var art: ArtResolver = ArtResolver.new()
	for id: int in [0, 1, 2, 8, 29, 33, 42, 60, 75, 81, 86, 94, 95, 97, 98, 99]:
		var g: Hd2dCityGeometry = CityPortBuild.geometry(directory, id, art)
		assert_not_null(g, "港 %d" % id)
		if g == null:
			continue
		var root: Node3D = g.build()
		assert_false(g.houses.houses.is_empty())
		for h: Hd2dCityHouses.House in g.houses.houses:
			var tag: String = "港 %d，地块 %d,%d" % [id, h.x0, h.z0]
			assert_true(h.has_meta(&"street_box"), tag)
			if h.has_meta(&"street_box"):
				_check_house(h, g, tag)
		if id in [0, 1, 2, 8, 29, 33]:
			_check_gate(g)
		root.free()


func _check_house(h: Hd2dCityHouses.House, g: Hd2dCityGeometry, tag: String) -> void:
	var actual: AABB = h.get_meta(&"street_box")
	var door: Vector3 = h.get_meta(&"street_door")
	assert_true(actual.position.x >= h.wx0 - 0.01 and actual.end.x <= h.wx1 + 0.01, tag)
	assert_true(actual.position.z >= h.wz0 - 0.01 and actual.end.z <= h.wz1 + 0.01, tag)
	var cap: float = Hd2dCityFrontage.limit(h, g)
	var retreat: float = (actual.position.z - h.wz0) * tan(deg_to_rad(44.0))
	assert_true(actual.size.y <= cap + retreat + 0.03, tag)
	for d: Dictionary in g.map.doors:
		var pos: Vector2i = Vector2i(
			Hd2dSceneDesc.number(d, "x", 0), Hd2dSceneDesc.number(d, "y", 0)
		)
		if not Hd2dCitySigns.is_valid_door(
			g.map, pos, int(Hd2dSceneDesc.number(d, "building_id", -1))
		):
			continue
		var face: Vector2i = g.door_face(pos)
		if face.x >= h.x0 and face.x + 2 <= h.x1 and face.y >= h.z0 and face.y < h.z1:
			var entrance: Vector3 = door
			if h.has_meta(&"second_door") and pos.x + 1.0 > door.x + 0.03:
				entrance = h.get_meta(&"second_door")
			assert_almost_eq(entrance.x, pos.x + 1.0, 0.03, tag)
			assert_almost_eq(entrance.z, g.sign_wall_front(pos), 0.05, tag)


func _check_gate(g: Hd2dCityGeometry) -> void:
	var count: int = 0
	var models: Dictionary = Hd2dSceneDesc.section(g.houses.spec, "models")
	for entry: Dictionary in models["entries"]:
		if entry.get("fit") != "palace":
			continue
		for d: Dictionary in g.map.doors:
			if int(Hd2dSceneDesc.number(d, "building_id", -1)) == 5:
				var pos: Vector2i = Vector2i(
					Hd2dSceneDesc.number(d, "x", 0), Hd2dSceneDesc.number(d, "y", 0)
				)
				count += 1
				assert_almost_eq(Hd2dSceneDesc.number(entry, "center", 0), pos.x + 1.0, 0.01)
				assert_almost_eq(
					Hd2dSceneDesc.number(entry, "front", 0), g.sign_wall_front(pos), 0.01
				)
	assert_eq(count, 1)
