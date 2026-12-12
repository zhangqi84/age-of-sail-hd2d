# 需求：REQ-M13-PRESENT   验收：无（RC-352：暴风海上旗舰旁冒出灰绿硬边块；RC-456：暴风中旗舰船身消失只剩帆和缆绳）
# 原因（线 7 12-05 连拍＋代码）：暴风浪振幅和 0.345 格，浪谷沉到浅海海底下面，露出海底纯色（关掉顶点起伏就不出现）；
# 船按整幅浪起落，近岸水面却按离岸距离衰减几乎不动，浪谷时船身沉到水面下。
# 修法（主导 12-05 定）：海上同城市港内 RC-113，浪整体抬高振幅和（swell_rest = 1），浪谷不低于静水面；
# 船的浮起高度同样抬高，并与海面乘同一个近岸衰减；NPC 船模与旗舰一样随浪。
extends GutTest


class ShoreTerrain:
	extends Hd2dSeaTerrain

	var distance: float = 6.0

	func shore_distance(_point: Vector2) -> float:
		return distance


func _surface(distance: float) -> Hd2dSeaSurface:
	var surface: Hd2dSeaSurface = Hd2dSeaSurface.new()
	add_child_autofree(surface)
	var terrain: ShoreTerrain = ShoreTerrain.new()
	terrain.distance = distance
	autofree(terrain)
	surface.terrain = terrain
	surface.set_weather(&"storm", 2, 7)
	return surface


## 外海暴风：船心在浪谷也不低于静水面（原先最低约 −0.31 格）。
func test_open_sea_storm_ship_never_below_rest() -> void:
	var surface: Hd2dSeaSurface = _surface(6.0)
	var lowest: float = INF
	for step: int in 400:
		surface.swell.time = step * 0.05
		for x: int in 8:
			lowest = minf(lowest, surface.ship_pose(Vector2(100 + x * 0.7, 40), Vector2.UP, 2.5).x)
	assert_gt(lowest, -0.01, "船心最低 %.3f 格" % lowest)


## 近岸（离岸 0.4 格以内）：海面不起伏，船也不升降、不随浪摇，只留微小摆动。
func test_shore_ship_stays_level_with_flat_water() -> void:
	var surface: Hd2dSeaSurface = _surface(0.2)
	for step: int in 50:
		surface.swell.time = step * 0.13
		var pose: Vector3 = surface.ship_pose(Vector2(100, 40), Vector2.UP, 2.5)
		assert_almost_eq(pose.x, 0.0, 0.0001, "近岸不升降")
		assert_lt(absf(pose.y), 0.007, "纵摇只剩微摆")
		assert_lt(absf(pose.z), 0.011, "横摇只剩微摆")


## 低档海面（detail 0）没有顶点起伏：船不升降。
func test_low_tier_ship_does_not_heave() -> void:
	var surface: Hd2dSeaSurface = _surface(6.0)
	surface.set_tier(Hd2dSeaQuality.LOW)
	surface.swell.time = 3.7
	assert_eq(surface.ship_pose(Vector2(100, 40), Vector2.UP, 2.5).x, 0.0)


## 区块离岸距离与海面着色器同一张图：线性取样，区块外当外海。
func test_chunk_shore_distance_matches_depth_map() -> void:
	var chunk: Hd2dSeaChunk = Hd2dSeaChunk.new()
	autofree(chunk)
	chunk.rect = Rect2(100, 40, 4, 4)
	var image: Image = Image.create(4, 4, false, Image.FORMAT_L8)
	for y: int in 4:
		for x: int in 4:
			image.set_pixel(x, y, Color8(x * 85, x * 85, x * 85))
	chunk._depth = image
	assert_almost_eq(chunk.shore_distance(Vector2(100.5, 41.5)), 0.0, 0.001, "最左一列 0")
	assert_almost_eq(chunk.shore_distance(Vector2(103.5, 41.5)), 6.0, 0.001, "最右一列 6 格")
	assert_almost_eq(chunk.shore_distance(Vector2(102.0, 41.5)), 3.0, 0.001, "两列之间线性")
	assert_eq(chunk.shore_distance(Vector2(90, 41)), 6.0, "区块外当外海")


## NPC 船模随浪：舰队层每帧按船心与船头问 pose。
func test_fleet_layer_poses_npc_ships() -> void:
	var layer: Hd2dSeaFleetLayer = Hd2dSeaFleetLayer.new()
	add_child_autofree(layer)
	var asked: Array[Vector2] = []
	layer.configure(
		{},
		1.0,
		func(center: Vector2, _heading: Vector2) -> Vector3:
			asked.append(center)
			return Vector3(0.2, 0.0, 0.0)
	)
	var ship: Hd2dSeaShip = Hd2dSeaShip.new()
	layer.add_child(ship)
	ship.position = Vector3(12.0, 0.0, 7.0)
	layer._ships[5] = ship
	layer.drawn = [5]
	layer._process(0.016)
	assert_eq(asked, [Vector2(12, 7)] as Array[Vector2])
