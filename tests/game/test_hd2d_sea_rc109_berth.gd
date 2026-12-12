# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：RC-109（RCW-0054）：塞维利亚南边近岸，白帆船船体压在岸上，旁边红船叠在它上面。
# 原因：停港让位（Hd2dPortMarkerLayer.berth）只查船的 2×2 占地，船模却有 1.5–3.5 格长；塞维利亚港在两格宽的
# 水道里，船体两端压到岸上。停同一港的几艘船算出同一个泊位，叠在一起。只改表现位置，逻辑坐标不变。
extends GutTest

const SEVILLE: Vector2i = Vector2i(142, 372)


## 30×20：全是陆地，只有 y = 10..11 一条两格宽的东西向水道，和 x ≤ 15、y ≥ 14 的一片海湾；港口在水道北岸 (15, 9)。
func _channel_map() -> WorldMapDef:
	var tiles: PackedByteArray = PackedByteArray()
	for y: int in 20:
		for x: int in 30:
			var water: bool = y in [10, 11] or (x <= 15 and y >= 14)
			tiles.append(0x00 if water else 0x40)
	return WorldMapDef.new(30, 20, tiles)


func _layer(ports: Array[Vector2i]) -> Hd2dPortMarkerLayer:
	var layer: Hd2dPortMarkerLayer = Hd2dPortMarkerLayer.new()
	add_child_autofree(layer)
	layer._port_cells = ports
	return layer


func test_hull_stays_on_water_for_its_heading() -> void:
	var map: WorldMapDef = _channel_map()
	var layer: Hd2dPortMarkerLayer = _layer([Vector2i(15, 9)])
	var along: Vector2i = layer.berth(Vector2i(15, 9), map, 3.0, 1, 2)
	assert_true(Hd2dPortMarkerLayer.hull_on_water(map, along, 2, 3.0), "朝东的船停在水道里，整条船在水上")
	assert_eq(along.y, 10, "顺着水道停")
	var across: Vector2i = layer.berth(Vector2i(15, 9), map, 3.0, 2, 0)
	assert_true(Hd2dPortMarkerLayer.hull_on_water(map, across, 0, 3.0), "朝北的船在两格宽的水道放不下，挪到海湾")
	assert_gte(across.y, 14)
	assert_false(
		Hd2dPortMarkerLayer.hull_on_water(map, Vector2i(14, 10), 0, 3.0), "对照：水道里朝北，船体两端压岸"
	)


## 主导 2026-10-29：岸线美术比逻辑格往海里伸，船体检查四周再留 HULL_MARGIN（0.3 格）。
## 20×10 全是海，只有 x = 12 一列陆地；船心 x = 10、朝东：船长 3.0 时船头到 11.5，加余量 11.8，仍在海上；
## 船长 3.6 时船头到 11.8，逻辑格还在海上，加余量到 12.1 就碰到陆地列，不算放得下。
func test_hull_check_keeps_margin_from_coast() -> void:
	var tiles: PackedByteArray = PackedByteArray()
	for y: int in 10:
		for x: int in 20:
			tiles.append(0x40 if x == 12 else 0x00)
	var map: WorldMapDef = WorldMapDef.new(20, 10, tiles)
	assert_true(Hd2dPortMarkerLayer.hull_on_water(map, Vector2i(9, 4), 2, 3.0))
	assert_false(Hd2dPortMarkerLayer.hull_on_water(map, Vector2i(9, 4), 2, 3.6), "船头离岸不到 0.3 格算压岸")


func test_ships_at_same_port_do_not_share_a_berth() -> void:
	var map: WorldMapDef = _channel_map()
	var layer: Hd2dPortMarkerLayer = _layer([Vector2i(15, 9)])
	var spots: Array[Vector2i] = []
	for key: int in [1, 2, 3]:
		spots.append(layer.berth(Vector2i(15, 9), map, 2.5, key, 2))
	for a: int in spots.size():
		assert_true(Hd2dPortMarkerLayer.hull_on_water(map, spots[a], 2, 2.5))
		for b: int in range(a + 1, spots.size()):
			assert_gte(Vector2(spots[a] - spots[b]).length(), 2.5, "两船中心至少相距一个船长")
	assert_eq(layer.berth(Vector2i(15, 9), map, 2.5, 1, 2), spots[0], "同一艘船再算沿用原泊位，不跳")
	assert_eq(layer.berth(Vector2i(20, 15), map, 2.5, 1, 2), Vector2i(20, 15), "离港远的船照原样，并撤掉登记")
	assert_eq(layer.berth(Vector2i(15, 9), map, 2.5, 4, 2), spots[0], "撤掉的泊位可以给别的船")


func test_flagship_berth_uses_player_heading() -> void:
	var map: WorldMapDef = _channel_map()
	var layer: Hd2dPortMarkerLayer = _layer([Vector2i(15, 9)])
	layer.player_heading = 0
	var spot: Vector2i = layer.berth(Vector2i(15, 9), map, 3.0, Hd2dPortMarkerLayer.PLAYER_BERTH)
	assert_true(Hd2dPortMarkerLayer.hull_on_water(map, spot, 0, 3.0), "旗舰按视图写入的航向查船体")


func test_old_callers_without_key_or_heading_keep_old_berth() -> void:
	var map: WorldMapDef = _channel_map()
	var layer: Hd2dPortMarkerLayer = _layer([Vector2i(15, 9)])
	var spot: Vector2i = layer.berth(Vector2i(15, 9), map, 1.0)
	assert_true(MoveRules.passable(map, spot))
	assert_true(layer._berths.is_empty(), "不给 key 时不登记")


## 真实数据：塞维利亚各船长、各航向停港时船体都在水上，三艘船互不重叠（RCW-0054 截图处）。
func test_seville_berths_on_real_map() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		pending("需要真实内容（NEWKOUKAI2_DATA）")
		return
	var data: GameData = GameData.load_from(directory)
	var map: WorldMapDef = data.world_map()
	var layer: Hd2dPortMarkerLayer = Hd2dPortMarkerLayer.new()
	add_child_autofree(layer)
	layer.build(data)
	for length: float in [1.5, 2.5, 3.5]:
		for heading: int in 8:
			var spot: Vector2i = layer.berth(SEVILLE, map, length, 100 + heading, heading)
			assert_true(
				Hd2dPortMarkerLayer.hull_on_water(map, spot, heading, length),
				"塞维利亚 船长 %.1f 航向 %d 泊位 %s 船体在水上" % [length, heading, spot]
			)
			layer._berths.erase(100 + heading)
	var spots: Array[Vector2i] = []
	for key: int in [1, 2, 3]:
		spots.append(layer.berth(SEVILLE, map, 3.0, key, 0))
	for a: int in spots.size():
		for b: int in range(a + 1, spots.size()):
			assert_gte(Vector2(spots[a] - spots[b]).length(), 3.0, "塞维利亚三艘船互不重叠 %s" % [spots])
