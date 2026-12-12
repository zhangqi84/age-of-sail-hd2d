# 需求：REQ-M13-PRESENT   验收：无（RC-109 第二轮：RC23 实机塞维利亚港标下两格宽的水道里，两艘停港船一横一竖叠成一团，竖的伸进南岸）
# 原因（线 7 无头探针，12-04）：同港停港船一多，严格档（整条船在水上、不占别人泊位、BERTH_REACH 内）找不到泊位，
# berth() 退到宽松档只要“可航行、不压徽标”，不查占位也不查船体，于是后来的船都挑最近那格叠上去，南北向的船身压岸。
# 修法（主导 12-04 定方案甲）：NPC 停港船的画面船头可以不跟规则航向——原航向找不到时换向（夹 45°、90° 的船轴）、
# 扩到 BERTH_REACH_TURNED 圈，最后兜底取“船体在水上且离别的船泊位最远”的格；规则航向与存档不动，旗舰不换向。
extends GutTest

const SEVILLE: int = 1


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


## 停港船两两不叠（船心距离不小于两船长之和的一半），每艘按画面船头整条船在水上。
func _assert_spread(
	layer: Hd2dPortMarkerLayer, map: WorldMapDef, keys: Array, spots: Array, lengths: Array
) -> void:
	for a: int in spots.size():
		var key: int = keys[a]
		var face: int = layer.berth_face(key)
		var spot: Vector2i = spots[a]
		var length: float = lengths[a]
		assert_true(
			Hd2dPortMarkerLayer.hull_on_water(map, spot, face, length),
			"船 %d 泊位 %s 船头 %d 在水上" % [keys[a], spot, face]
		)
		for b: int in range(a + 1, spots.size()):
			var other: Vector2i = spots[b]
			var other_length: float = lengths[b]
			assert_gte(
				Vector2(spot - other).length(),
				(length + other_length) / 2.0,
				"船 %d %s 与船 %d %s 不叠" % [keys[a], spot, keys[b], other]
			)


## 通道港：六艘朝北的船（两格宽水道里朝北放不下）。原来第二艘起挤在同一格；现在换向顺水道或挪到海湾，互不重叠。
func test_crowded_channel_port_spreads_ships() -> void:
	var map: WorldMapDef = _channel_map()
	var layer: Hd2dPortMarkerLayer = _layer([Vector2i(15, 9)])
	var keys: Array = []
	var spots: Array = []
	var lengths: Array = []
	for key: int in range(1, 7):
		keys.append(key)
		lengths.append(2.5)
		spots.append(layer.berth(Vector2i(15, 9), map, 2.5, key, 0))
	_assert_spread(layer, map, keys, spots, lengths)


## 原航向放得下时不换向、泊位不变（里斯本、卡塔赫纳这类常见港不受影响）。
func test_fitting_heading_keeps_bow_and_berth() -> void:
	var map: WorldMapDef = _channel_map()
	var layer: Hd2dPortMarkerLayer = _layer([Vector2i(15, 9)])
	var spot: Vector2i = layer.berth(Vector2i(15, 9), map, 3.0, 1, 2)
	assert_eq(layer.berth_face(1), 2, "朝东顺水道放得下：船头不变")
	assert_eq(spot.y, 10, "顺着水道停，同改前")


## 旗舰不换向（PLAYER_BERTH）；没有登记时 berth_face 为 −1。
func test_flagship_never_turns() -> void:
	var map: WorldMapDef = _channel_map()
	var layer: Hd2dPortMarkerLayer = _layer([Vector2i(15, 9)])
	assert_eq(layer.berth_face(Hd2dPortMarkerLayer.PLAYER_BERTH), -1)
	layer.player_heading = 0
	layer.berth(Vector2i(15, 9), map, 3.0, Hd2dPortMarkerLayer.PLAYER_BERTH)
	assert_eq(layer.berth_face(Hd2dPortMarkerLayer.PLAYER_BERTH), 0, "旗舰船头同规则航向")


## 旗舰在港外下锚（海上、不登记泊位）：NPC 选泊位避开旗舰船体；旗舰不动、不进泊位登记。
func test_npc_berth_avoids_anchored_flagship() -> void:
	var map: WorldMapDef = _channel_map()
	var probe: Hd2dPortMarkerLayer = _layer([Vector2i(15, 9)])
	var usual: Vector2i = probe.berth(Vector2i(15, 9), map, 3.0, 1, 2)
	var layer: Hd2dPortMarkerLayer = _layer([Vector2i(15, 9)])
	var anchored: Vector2i = layer.berth(usual, map, 3.0, Hd2dPortMarkerLayer.PLAYER_BERTH, 2)
	assert_eq(anchored, usual, "旗舰在海上：画在自己的格，不让位")
	assert_false(layer._berths.has(Hd2dPortMarkerLayer.PLAYER_BERTH), "旗舰不登记泊位")
	var spot: Vector2i = layer.berth(Vector2i(15, 9), map, 3.0, 1, 2)
	assert_gte(Vector2(spot - anchored).length(), 3.0, "NPC 不压旗舰 %s（泊位 %s）" % [anchored, spot])
	assert_true(Hd2dPortMarkerLayer.hull_on_water(map, spot, layer.berth_face(1), 3.0))


## NPC 先停好、旗舰后来停到它的泊位上：NPC 重选让开，旗舰位置不变。
func test_cached_npc_berth_yields_to_flagship() -> void:
	var map: WorldMapDef = _channel_map()
	var layer: Hd2dPortMarkerLayer = _layer([Vector2i(15, 9)])
	var first: Vector2i = layer.berth(Vector2i(15, 9), map, 3.0, 1, 2)
	assert_eq(layer.berth(Vector2i(15, 9), map, 3.0, 1, 2), first, "没有旗舰时沿用原泊位")
	layer.berth(first, map, 3.0, Hd2dPortMarkerLayer.PLAYER_BERTH, 2)
	var moved: Vector2i = layer.berth(Vector2i(15, 9), map, 3.0, 1, 2)
	assert_gte(Vector2(moved - first).length(), 3.0, "让开旗舰（%s → %s）" % [first, moved])


class ListWorld:
	extends WorldService

	var shown: Array[Fleet] = []

	func list_visible_fleets() -> Array[Fleet]:
		return shown

	func get_sea_cell_kind(_position: Vector2i) -> int:
		return 0


## 舰队层：停港船的画面船头跟泊位方向转；规则航向（ship.heading）不变；泊位方向同规则航向时不转。
func test_fleet_layer_turns_docked_bow() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.new_game(data, 0)
	var world: ListWorld = ListWorld.new(state, data, EventBus.new())
	var layer: Hd2dSeaFleetLayer = Hd2dSeaFleetLayer.new()
	add_child_autofree(layer)
	layer.place = func(c: Vector2i, _l: float, _u: int, _h: int) -> Vector3:
		return Hd2dSeaFleetLayer.ship_point(c + Vector2i(0, 3), 1.0)
	var faces: Dictionary = {999: 2, 998: 0}
	layer.face = func(uid: int) -> int: return faces.get(uid, -1)
	for uid: int in [999, 998]:
		var npc: Fleet = Fleet.new()
		npc.uid = uid
		npc.status_condition_0 = true
		npc.status_condition_4 = true
		npc.world_x = 20 + (uid - 998) * 6
		npc.world_y = 20
		npc.heading = 0
		world.shown.append(npc)
	layer.sync(world)
	var turned: Hd2dSeaShip = layer.ship_of(999)
	assert_eq(turned.heading, 0, "规则航向不变")
	assert_almost_eq(turned.facing().x, 1.0, 0.001, "画面船头朝东（泊位方向）")
	var kept: Hd2dSeaShip = layer.ship_of(998)
	assert_almost_eq(kept.facing().y, -1.0, 0.001, "泊位方向同规则航向：船头朝北不动")


func _data() -> GameData:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty() or not DirAccess.dir_exists_absolute(directory):
		pending("真实内容须设置 NEWKOUKAI2_DATA；缺数据不计为通过")
		return null
	return GameData.load_from(directory)


## 塞维利亚真实地图：八艘不同航向、船长的停港船（探针里同时最多停到这么多），互不重叠、船体都在水上。
func test_seville_crowded_berths() -> void:
	var data: GameData = _data()
	if data == null:
		return
	var map: WorldMapDef = data.world_map()
	var port: PortDef = data.port(SEVILLE)
	var cell: Vector2i = Vector2i(port.world_x, port.world_y)
	var layer: Hd2dPortMarkerLayer = Hd2dPortMarkerLayer.new()
	add_child_autofree(layer)
	layer.configure(Hd2dSceneDesc.new().scene(&"sea"), 1.0, null)
	layer.build(data)
	var keys: Array = []
	var spots: Array = []
	var lengths: Array = []
	var headings: Array[int] = [2, 0, 6, 4, 1, 2, 0, 5]
	for index: int in headings.size():
		var length: float = [2.3, 2.5, 3.0, 3.5][index % 4]
		keys.append(1001 + index)
		lengths.append(length)
		spots.append(layer.berth(cell, map, length, 1001 + index, headings[index]))
	gut.p(
		"RC109 塞维利亚泊位 %s 船头 %s" % [spots, keys.map(func(k: int) -> int: return layer.berth_face(k))]
	)
	_assert_spread(layer, map, keys, spots, lengths)
