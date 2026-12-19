# 验收：无（RC-457 十六世纪 130 港街区通道校验，表现层）
# 各港共用同一验收。底图相同也要按实际港号搭建，避免漏掉补给港的地区变体。
extends GutTest


func test_routes_and_street_clearance() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	var folder: String = directory.path_join("maps/city")
	if directory.is_empty() or not PackFiles.dir_exists(folder):
		pending("逐港走查需要 NEWKOUKAI2_DATA 下的城市地图")
		return
	var art: ArtResolver = ArtResolver.new()
	var ports: int = 0
	var entries: int = 0
	for file: String in PackFiles.files_at(folder):
		if not file.ends_with(".json") or not file.get_basename().is_valid_int():
			continue
		var id: int = file.get_basename().to_int()
		var geometry: Hd2dCityGeometry = CityPortBuild.geometry(directory, id, art)
		assert_not_null(geometry, "港 %d" % id)
		if geometry == null:
			continue
		var scene: Node3D = geometry.build()
		var tag: String = "港 %d" % id
		assert_true(Hd2dSceneDesc.flag(geometry.houses.spec, "planned_props", false), tag)
		_check_passages(geometry, tag)
		var axes: Array[Vector2] = _check_boxes(geometry, tag)
		var doors: Dictionary[Vector2i, int] = {}
		for row: Dictionary in geometry.map.doors:
			var pos: Vector2i = Vector2i(
				Hd2dSceneDesc.number(row, "x", 0), Hd2dSceneDesc.number(row, "y", 0)
			)
			var facility: int = row["building_id"]
			if not Hd2dCitySigns.is_valid_door(geometry.map, pos, facility):
				continue
			doors[pos] = facility
			var front: Vector2 = Vector2(pos.x + 1, geometry.sign_wall_front(pos))
			var matched: bool = false
			for axis: Vector2 in axes:
				if axis.distance_to(front) < 0.055:
					matched = true
					break
			assert_true(matched, "%s 设施 %d 的门轴与挂牌位置一致" % [tag, facility])
		assert_true(doors.values().has(3), tag + " 码头")
		for mode: int in 3:
			_walk(geometry.map, id, doors, mode)
		entries += doors.size()
		ports += 1
		scene.free()
	assert_gt(ports, 0)
	print("港城验证 %d 港、%d 扇门，分别走查无行人、白天和敌港守卫三种情况" % [ports, entries])


func _check_boxes(g: Hd2dCityGeometry, tag: String) -> Array[Vector2]:
	var axes: Array[Vector2] = []
	var footprints: Array[Rect2] = []
	for h: Hd2dCityHouses.House in g.houses.houses:
		for key: StringName in [&"street_door", &"second_door"]:
			if h.has_meta(key):
				var point: Vector3 = h.get_meta(key)
				axes.append(Vector2(point.x, point.z))
		if not h.has_meta(&"street_box"):
			continue
		var box: AABB = h.get_meta(&"street_box")
		var flat: Rect2 = Rect2(box.position.x, box.position.z, box.size.x, box.size.z)
		for other: Rect2 in footprints:
			assert_false(flat.intersects(other), tag + " 房屋互不侵占")
		footprints.append(flat)
	var cfg: Dictionary = Hd2dSceneDesc.section(g.houses.spec, "models")
	var entries: Array = cfg.get("entries", [])
	for piece: Dictionary in entries:
		if piece.get("fit") == "palace":
			axes.append(
				Vector2(
					Hd2dSceneDesc.number(piece, "center", 0),
					Hd2dSceneDesc.number(piece, "front", 0)
				)
			)
	var props: Array = g.houses.spec.get("planted_site", [])
	for row: Array in props:
		var start: Vector2 = Vector2(Hd2dCityHouses.real(row[0]), Hd2dCityHouses.real(row[1]))
		var ends: Vector2 = Vector2(Hd2dCityHouses.real(row[2]), Hd2dCityHouses.real(row[3]))
		var area: Rect2 = Rect2(start, ends - start)
		for occupied: Rect2 in footprints:
			if area.intersects(occupied):
				fail_test("%s 道具 %s 与其他占地 %s 相交" % [tag, area, occupied])
		footprints.append(area)
		for axis: Vector2 in axes:
			if start.x >= axis.x + 2.3 or ends.x <= axis.x - 1 or ends.y <= axis.y:
				continue
			var limit: float = 1.0 + maxf(0.0, start.y - axis.y) * tan(deg_to_rad(44.0))
			assert_lte(Hd2dCityHouses.real(row[4]), limit, "%s 门前 %s 视线" % [tag, axis])
	return axes


func _walk(map: CityMapDef, id: int, doors: Dictionary[Vector2i, int], mode: int) -> void:
	var entry: CityWalkState = CityWalkRules.enter(map, id)
	var start: Vector2i = entry.position()
	entry.actors = CityActorRules.initial_actors(map, mode == 2)
	CityActorRules.clear_door_zones(map, entry.actors, start)
	var blocked: Dictionary[Vector2i, bool] = {}
	if mode != 0:
		for actor: CityActor in entry.actors:
			if not CityWalkRules.door_walkthrough(map, actor.position):
				blocked[actor.position] = true
	var queue: Array[Vector2i] = [start]
	var parent: Dictionary[Vector2i, Vector2i] = {start: start}
	var head: int = 0
	while head < queue.size():
		var cell: Vector2i = queue[head]
		head += 1
		for delta: Vector2i in CityWalkRules.DIRECTIONS:
			var next: Vector2i = cell + delta
			if parent.has(next) or blocked.has(next) or CityMapRules.is_blocked(map, next):
				continue
			parent[next] = cell
			if CityMapRules.door_at(map, next) < 0:
				queue.append(next)
	for pos: Vector2i in doors:
		var tag: String = "港 %d 设施 %d 场景 %d" % [id, doors[pos], mode]
		var pad: Vector2i = pos + Vector2i.DOWN
		assert_true(parent.has(pad), tag + " 门前站位")
		if not parent.has(pad):
			continue
		var path: Array[Vector2i] = [pos]
		while pad != start:
			path.append(pad)
			pad = parent[pad]
		path.reverse()
		var walk: CityWalkState = CityWalkRules.enter(map, id)
		walk.daylight = mode != 0
		walk.actors = entry.actors
		walk.prompt_counter = 10
		for target: Vector2i in path:
			var step: int = CityWalkRules.DIRECTIONS.find(target - walk.position())
			if not CityWalkRules.step(walk, step) or walk.position() != target:
				fail_test("%s 无法走到 %s" % [tag, target])
				break
		assert_eq(CityMapRules.door_at(map, walk.position()), doors[pos], tag)


# 绕城走得到门前仍可能卡在两栋楼中间。只测独立街屋，贴合的连屋分段没有巷子。
func _check_passages(g: Hd2dCityGeometry, tag: String) -> void:
	var plots: Array[Rect2i] = []
	for h: Hd2dCityHouses.House in g.houses.houses:
		if h.has_meta(&"street_box"):
			plots.append(Rect2i(h.x0, h.z0, h.x1 - h.x0, h.z1 - h.z0))
	for a: Rect2i in plots:
		for b: Rect2i in plots:
			var north: int = maxi(a.position.y, b.position.y)
			var south: int = mini(a.end.y, b.end.y)
			var west: int = maxi(a.position.x, b.position.x)
			var east: int = mini(a.end.x, b.end.x)
			var width: int = b.position.x - a.end.x
			var depth: int = b.position.y - a.end.y
			if north < south and width > 0 and width <= 4:
				# 纵巷多检查南北口各一行。两脚落在精灵下一行，横向可站宽度比巷宽少一格。
				assert_gte(width, 3, "%s 纵巷 %s 到 %s" % [tag, a, b])
				for x: int in range(a.end.x, b.position.x - 1):
					for z: int in range(maxi(1, north - 1), mini(g.map.height, south + 1)):
						_check_stance(g.map, Vector2i(x, z - 1), tag)
			if west < east and depth > 0 and depth <= 5:
				assert_gte(depth, 3, "%s 横巷 %s 到 %s" % [tag, a, b])
				# 北屋的进门格在五格横街的第一行，南侧四行须连续可走。
				for z: int in range(maxi(a.end.y, b.position.y - 4), b.position.y):
					for x: int in range(maxi(0, west - 1), mini(g.map.width - 1, east)):
						_check_stance(g.map, Vector2i(x, z - 1), tag)


func _check_stance(map: CityMapDef, cell: Vector2i, tag: String) -> void:
	if CityMapRules.is_blocked(map, cell) or CityMapRules.door_at(map, cell) >= 0:
		fail_test("%s 通道被占用 %s" % [tag, cell])
