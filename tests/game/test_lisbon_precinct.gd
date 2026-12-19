# 验收：无（RC-457 里斯本宫城、府邸与港区街景校验，表现层）
# RC-457 里斯本。真实地图的宫门、城墙、景观与设施通路必须在同一版图上。
extends GutTest


func test_lisbon_square_and_harbor() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty() or not PackFiles.dir_exists(directory.path_join("maps/city")):
		pending("实景核对需要 NEWKOUKAI2_DATA 下的城市地图")
		return
	var geometry: Hd2dCityGeometry = CityPortBuild.geometry(directory, 0, ArtResolver.new())
	assert_not_null(geometry)
	if geometry == null:
		return
	var root: Node3D = geometry.build()
	_check_lots(geometry)
	_check_approach(geometry)
	var castle: Dictionary = Hd2dCityCastle.rules(geometry.houses.spec)
	assert_false(castle.is_empty())
	var moat: Array = castle["moat"]
	assert_true(moat.is_empty(), "墙前为广场")
	assert_gt(geometry.tree_spots.size(), 30, "每棵行道树单独遮挡")
	assert_false(geometry.tree_fade_materials.is_empty())
	var ground: MeshInstance3D = root.get_node("Ground") as MeshInstance3D
	var shader: ShaderMaterial = ground.material_override as ShaderMaterial
	var pavement: Variant = shader.get_shader_parameter(&"district")
	assert_true(pavement is Texture2D)
	var extent: Vector2 = shader.get_shader_parameter(&"district_size")
	assert_eq(extent, Vector2(96, 72))
	var map: CityMapDef = geometry.map
	assert_eq(CityMapRules.door_at(map, Vector2i(48, 7)), 5)
	assert_eq(CityMapRules.door_at(map, Vector2i(54, 67)), 3)
	var spawn: Vector2i = CityWalkRules.enter(map, 0).position()
	var paths: Dictionary = _from_quay(map, spawn)
	var count: int = 0
	for d: Dictionary in map.doors:
		var x: int = d["x"]
		var z: int = d["y"]
		var facility: int = d["building_id"]
		var door: Vector2i = Vector2i(x, z)
		if Hd2dCitySigns.is_valid_door(map, door, facility):
			assert_true(paths.has(door), "码头能到达设施 %d" % facility)
			count += 1
	assert_eq(count, 11)
	for z: int in range(8, 69):
		assert_false(CityMapRules.is_blocked(map, Vector2i(48, z)), "大道第 %d 行" % z)
	assert_true(CityMapRules.is_blocked(map, Vector2i(34, 20)), "树池禁止通行")
	assert_true(paths.has(Vector2i(21, 14)), "西侧广场连通")
	assert_true(paths.has(Vector2i(74, 14)), "东侧广场连通")
	root.free()


# DOS 里斯本城墙以南九栋主体、两处棚屋。府邸不分户，商馆一栋两门。
func _check_lots(geometry: Hd2dCityGeometry) -> void:
	var lots: Dictionary = {}
	for h: Hd2dCityHouses.House in geometry.houses.houses:
		var plot: Rect2i = Rect2i(h.x0, h.z0, h.x1 - h.x0, h.z1 - h.z0)
		lots[plot] = h.get_meta(Hd2dCityHouseModels.PICK_META, "")
		if plot.position == Vector2i(60, 35):
			var box: AABB = h.get_meta(&"street_box", AABB())
			assert_gt(box.size.x, 20.0)
			assert_gt(box.size.z, 15.0)
			assert_gt(box.size.y, 12.0)
			assert_eq(h.notches, [69])
		if plot.position == Vector2i(28, 52):
			var west: Vector3 = h.get_meta(&"street_door", Vector3.ZERO)
			var east: Vector3 = h.get_meta(&"second_door", Vector3.ZERO)
			assert_almost_eq(west.x, 32.0, 0.03)
			assert_almost_eq(east.x, 42.0, 0.03)
			assert_almost_eq(east.z, 61.0, 0.03)
	assert_eq(geometry.houses.houses.size(), 11)
	assert_eq(str(lots.get(Rect2i(60, 35, 21, 16))), "hd2d:city:lisbon:model:solar")
	assert_eq(str(lots.get(Rect2i(28, 52, 18, 9))), "hd2d:city:lisbon:model:mercado")
	assert_eq(str(lots.get(Rect2i(87, 28, 7, 5))), "hd2d:city:lisbon:model:alpendre")
	assert_eq(str(lots.get(Rect2i(74, 55, 4, 3))), "hd2d:city:lisbon:model:alpendre")


func _check_approach(geometry: Hd2dCityGeometry) -> void:
	var zones: Array[Dictionary] = []
	var areas: Array = geometry.houses.spec["camera_zones"]
	zones.assign(areas)
	for start: Vector2 in [Vector2(49, 51.5), Vector2(70, 61.5)]:
		var zoom: Hd2dCityCameraZoom = Hd2dCityCameraZoom.new()
		zoom.configure(zones, 27.0)
		zoom.step(start, 1.0)
		var street: float = zoom.factor
		zoom.step(Vector2(70, 51.5), 1.0)
		assert_gt(zoom.factor, street, "从街上走到府邸门前应拉远")
		assert_gt(zoom.lead, 10.0, "画面北移以容纳冠楼")


func _from_quay(map: CityMapDef, start: Vector2i) -> Dictionary:
	var queue: Array[Vector2i] = [start]
	var visited: Dictionary = {start: true}
	var index: int = 0
	while index < queue.size():
		var here: Vector2i = queue[index]
		index += 1
		for offset: Vector2i in CityWalkRules.DIRECTIONS:
			var cell: Vector2i = here + offset
			if visited.has(cell) or CityMapRules.is_blocked(map, cell):
				continue
			visited[cell] = true
			if CityMapRules.door_at(map, cell) < 0:
				queue.append(cell)
	return visited


# 样板港复用相同的双脚走格检查。门数量与整栋地块分别核对。
func test_pilot_ports_from_quay() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty() or not PackFiles.dir_exists(directory.path_join("maps/city")):
		pending("实景核对需要 NEWKOUKAI2_DATA 下的城市地图")
		return
	var art: ArtResolver = ArtResolver.new()
	for row: Array in [[94, 10, 10], [97, 10, 10], [98, 31, 9], [86, 7, 7], [1, 12, 12]]:
		var id: int = row[0]
		var plots: int = row[1]
		var entrances: int = row[2]
		var tag: String = "样板港 %d" % id
		var geo: Hd2dCityGeometry = CityPortBuild.geometry(directory, id, art)
		assert_not_null(geo, tag)
		if geo == null:
			continue
		var root: Node3D = geo.build()
		assert_eq(geo.houses.houses.size(), plots, tag)
		for h: Hd2dCityHouses.House in geo.houses.houses:
			var asset: String = h.get_meta(Hd2dCityHouseModels.PICK_META, "")
			assert_true(asset.begins_with("hd2d:city:precincts:model:"), tag)
			if id == 97:
				assert_true(asset.begins_with("hd2d:city:precincts:model:changan_"), "长安使用关中院落")
		var ground: MeshInstance3D = root.get_node("Ground") as MeshInstance3D
		var shader: ShaderMaterial = ground.material_override as ShaderMaterial
		var extent: Vector2 = shader.get_shader_parameter(&"district_size")
		assert_eq(extent, Vector2(96, 96), tag)
		assert_false(geo.tree_fade_materials.is_empty(), tag)
		var map: CityMapDef = geo.map
		var start: Vector2i = CityWalkRules.enter(map, id).position()
		var paths: Dictionary = _from_quay(map, start)
		var found: int = 0
		for d: Dictionary in map.doors:
			var x: int = d["x"]
			var z: int = d["y"]
			var facility: int = d["building_id"]
			var door: Vector2i = Vector2i(x, z)
			if Hd2dCitySigns.is_valid_door(map, door, facility):
				assert_true(paths.has(door), "%s 设施 %d 可达" % [tag, facility])
				assert_true(paths.has(door + Vector2i.DOWN), "%s 设施 %d 门前可站" % [tag, facility])
				found += 1
		assert_eq(found, entrances, tag)
		if id == 86:
			# 全港寻路会绕过死巷，另验从码头到主街、从主街到酒馆的直穿净宽。
			_check_lane(map, Rect2i(42, 54, 5, 19))
			_check_lane(map, Rect2i(55, 43, 4, 12))
		root.free()


func _check_lane(map: CityMapDef, lane: Rect2i) -> void:
	# 角色左脚在 x，右脚在 x + 1。只检验双脚都在巷内的站位。
	for x: int in range(lane.position.x, lane.end.x - 1):
		for y: int in range(lane.position.y, lane.end.y):
			var cell: Vector2i = Vector2i(x, y)
			assert_false(CityMapRules.is_blocked(map, cell), "马六甲直穿通道 %s" % cell)
			assert_lt(CityMapRules.door_at(map, cell), 0, "通道不借用门格 %s" % cell)
