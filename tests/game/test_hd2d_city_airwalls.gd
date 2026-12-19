# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# RCW-0277、UX-008：直接从游戏数据取套过补丁的地图，逐港核对合批实例与水线。
extends GutTest

const CURBS: Dictionary = {0: [31, 32, 33, 36, 37, 38, 39], 1: [22, 27], 2: [22, 27], 5: [32, 37]}
const BLOCKS: Dictionary = {1: [171, 176, 177], 2: [83, 84, 85, 86, 95, 97], 3: [89]}


func test_all_ports() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty() or not PackFiles.exists(directory.path_join("maps/city/000.json")):
		pending("全港检查需要真实数据")
		return
	var data: GameData = GameData.load_from(directory)
	var reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
	var total: int = 0
	var ports: int = 0
	var shores: int = 0
	var peak: int = 0
	for port: int in 130:
		var map: CityMapDef = data.city_map(port)
		assert_not_null(map, "港 %d" % port)
		if map == null:
			return
		var geo: Hd2dCityGeometry = Hd2dCityGeometry.new(map, reader.tileset(map.tileset_id))
		var root: Node3D = Hd2dCityCurbs.build(geo)
		var stones: MultiMeshInstance3D = root.get_node_or_null("Stone") as MultiMeshInstance3D
		var count: int = stones.multimesh.instance_count if stones != null else 0
		var ids: Array = CURBS.get(map.tileset_id, [])
		var obstacles: Array = BLOCKS.get(map.tileset_id, [])
		var expected: int = 0
		var shore_ids: Array[int] = []
		for id: int in geo.tiles:
			var row: Dictionary = geo.tiles[id]
			if map.tileset_id > 0 and row.get("category") == "shore":
				shore_ids.append(id)
				var mask: String = row.get("water_mask", "")
				assert_true(mask.contains("#") and mask.contains("."), "港 %d 岸 %d" % [port, id])
		var water: PackedByteArray = Hd2dCityHarbor.fine_cells(geo, false)
		var wet_cells: Dictionary = {}
		var triangles: int = _low_water(geo, water, wet_cells)
		peak = maxi(peak, triangles)
		assert_lte(triangles, 10000, "港 %d 低档水面含外延" % port)
		if port in [12, 13, 28, 61]:
			gut.p("低档港 %d 水面 %d 三角形" % [port, triangles])
		for i: int in map.tiles.size():
			var tile: int = map.tiles[i]
			var cell: Vector2i = Vector2i(i % map.width, i / map.width)
			if ids.has(tile) and _by_street(geo, cell):
				expected += 1
			if obstacles.has(tile):
				assert_true(geo.is_solid(cell), "港 %d 矮墙 %s" % [port, cell])
			if shore_ids.has(tile):
				shores += 1
				assert_true(wet_cells.has(cell), "港 %d 岸格有实际水面 %s" % [port, cell])
				var wet: int = 0
				for n: int in 16:
					wet += water[(cell.y * 4 + n / 4) * map.width * 4 + cell.x * 4 + n % 4]
				assert_between(wet, 1, 15, "港 %d 低档水角 %s" % [port, cell])
		assert_eq(count, expected, "港 %d 贴边护沿" % port)
		if port in [1, 9]:
			assert_true(root.has_node("Rack"), "造船厂木架")
		if port == 33:
			_pier(geo)
		total += count
		ports += int(count > 0)
		root.free()
	gut.p("130 港护沿 %d 港 %d 格，组 1–6 湿岸 %d 格" % [ports, total, shores])
	assert_gte(ports, 44)
	var baked: bool = false
	for patch: Dictionary in CityMapPatches._patches():
		if patch.get("decision") == "DEC-HARBOR-DISTRICTS":
			baked = true
			break
	assert_gte(total, 550 if baked else 650)
	assert_eq(shores, 4850 if baked else 4861)
	gut.p("低档水面最高 %d 三角形" % peak)


func _pier(geo: Hd2dCityGeometry) -> void:
	var fine: PackedByteArray = Hd2dCityHarbor.fine_cells(geo, false)
	for y: int in [72, 73]:
		for x: int in [52, 53, 54, 53, 52]:
			assert_false(CityMapRules.is_blocked(geo.map, Vector2i(x, y)), "南栈桥双向通行")
		assert_eq(geo.tile_at(Vector2i(53, y + 1)), 14)
		for fy: int in range((y + 1) * 4, (y + 2) * 4):
			for fx: int in range(52 * 4, 56 * 4):
				assert_eq(fine[fy * geo.map.width * 4 + fx], 0, "两脚不入水")


func _by_street(geo: Hd2dCityGeometry, cell: Vector2i) -> bool:
	var map: CityMapDef = geo.map
	for x: int in range(maxi(0, cell.x - 1), mini(map.width, cell.x + 2)):
		var at: Vector2i = Vector2i(x, cell.y)
		if geo.stands_on(at) or (x != cell.x and geo.category(at) == "paving"):
			return true
	for y: int in [cell.y - 1, cell.y + 1]:
		if y >= 0 and y < map.height and geo.category(Vector2i(cell.x, y)) == "quay":
			return true
	return false


## 用与低档相同的网格生成路径计数。半湿格不会合并，三角形重心应落在格内。
func _low_water(geo: Hd2dCityGeometry, fine: PackedByteArray, wet: Dictionary) -> int:
	var mesh: ArrayMesh = Hd2dCityHarbor._mesh(
		Hd2dCityHarbor.water_cells(geo),
		geo.map.width,
		geo.map.height,
		geo.cell_size,
		Hd2dCityGround.APRON_M,
		fine,
		true,
		geo
	)
	var arrays: Array = mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for i: int in range(0, indices.size(), 3):
		var center: Vector3 = (
			(vertices[indices[i]] + vertices[indices[i + 1]] + vertices[indices[i + 2]]) / 3.0
		)
		wet[Vector2i(floori(center.x), floori(center.z))] = true
	return indices.size() / 3
