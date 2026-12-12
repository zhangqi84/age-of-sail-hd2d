# 需求：REQ-M13-PRESENT   验收：无（RC-453：近窗 NPC 出港后停港标记已清、却一直站在港口格上；线 2 核反汇编为原版行为，规则不改）
# 用户 12-05 定“照原版，只是不画”：原版 at-sea.md（C34B–C472）只画活跃、不在港、脚下四格都是水的舰队。
# 显示层：没有停港标记、站在不可航行格上的舰队不画、不占泊位；已画过的按 RC-438 的 0.15 秒淡出，不一帧消失；
# 被远窗调度带回海面后正常出现。真正停港（停港标记为真）的船照旧画在泊位。
extends GutTest

const PORT: Vector2i = Vector2i(15, 9)


class ListWorld:
	extends WorldService

	var shown: Array[Fleet] = []

	func list_visible_fleets() -> Array[Fleet]:
		return shown

	func get_sea_cell_kind(position: Vector2i) -> int:
		return 2 if position == PORT else (0 if data.world_map().tile(position) < 0x34 else 1)


## 30×20：全是陆地，只有 y = 10..11 一条两格宽的水道和 x ≤ 15、y ≥ 14 的一片海湾；港口格 (15, 9) 在陆上。
func _channel_map() -> WorldMapDef:
	var tiles: PackedByteArray = PackedByteArray()
	for y: int in 20:
		for x: int in 30:
			var water: bool = y in [10, 11] or (x <= 15 and y >= 14)
			tiles.append(0x00 if water else 0x40)
	return WorldMapDef.new(30, 20, tiles)


func _setup() -> Array:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	data._world_map = _channel_map()
	var state: GameState = GameState.new_game(data, 0)
	var world: ListWorld = ListWorld.new(state, data, EventBus.new())
	var ports: Hd2dPortMarkerLayer = Hd2dPortMarkerLayer.new()
	add_child_autofree(ports)
	ports._port_cells = [PORT]
	var layer: Hd2dSeaFleetLayer = Hd2dSeaFleetLayer.new()
	add_child_autofree(layer)
	layer.ports = ports
	layer.place = func(c: Vector2i, l: float, u: int, h: int) -> Vector3:
		return Hd2dSeaFleetLayer.ship_point(ports.berth(c, data.world_map(), l, u, h), 1.0)
	layer.step_seconds = 0.2
	var npc: Fleet = Fleet.new()
	npc.uid = 999
	npc.status_condition_0 = true
	npc.world_x = PORT.x
	npc.world_y = PORT.y
	npc.fraction_x = 30
	npc.fraction_y = 30
	npc.heading = 2
	world.shown = [npc]
	return [layer, world, npc, ports]


func _wait(seconds: float) -> void:
	var elapsed: float = 0.0
	while elapsed < seconds:
		await get_tree().process_frame
		elapsed += get_process_delta_time()


func test_stranded_fleet_not_drawn_and_no_berth() -> void:
	var parts: Array = _setup()
	var layer: Hd2dSeaFleetLayer = parts[0]
	var world: ListWorld = parts[1]
	var npc: Fleet = parts[2]
	var ports: Hd2dPortMarkerLayer = parts[3]
	npc.status_condition_4 = false
	layer.sync(world)
	assert_null(layer.ship_of(npc.uid), "出港后站在港口格：不建船")
	assert_false(npc.uid in layer.drawn, "不算画出来的船")
	assert_false(ports._berths.has(npc.uid), "不占泊位")


func test_departing_fleet_fades_out_then_hidden() -> void:
	var parts: Array = _setup()
	var layer: Hd2dSeaFleetLayer = parts[0]
	var world: ListWorld = parts[1]
	var npc: Fleet = parts[2]
	var ports: Hd2dPortMarkerLayer = parts[3]
	npc.status_condition_4 = true
	layer.sync(world)
	var ship: Hd2dSeaShip = layer.ship_of(npc.uid)
	assert_not_null(ship, "停港：画在泊位")
	assert_true(ports._berths.has(npc.uid), "停港占泊位")
	await _wait(0.1)
	npc.status_condition_4 = false
	layer.sync(world)
	assert_false(ports._berths.has(npc.uid), "出港后站在港口格：撤掉泊位")
	assert_false(npc.uid in layer.drawn, "不再算画出来的船")
	assert_true(ship.visible, "当帧不一帧消失")
	# 补间按实际流逝时间推进（无头时与帧时长不一致），所以逐帧看：途中有半透明仍可见的帧，最后隐藏
	var faded: bool = false
	var started: int = Time.get_ticks_msec()
	while ship.visible and Time.get_ticks_msec() - started < 1000:
		if ship.opacity > 0.0 and ship.opacity < 1.0:
			faded = true
		await get_tree().process_frame
	assert_true(faded, "途中半透明（淡出，不是一帧消失）")
	assert_false(ship.visible, "淡出后隐藏")
	layer.sync(world)
	assert_false(ship.visible, "仍在港口格：保持隐藏")


func test_fleet_back_at_sea_reappears() -> void:
	var parts: Array = _setup()
	var layer: Hd2dSeaFleetLayer = parts[0]
	var world: ListWorld = parts[1]
	var npc: Fleet = parts[2]
	npc.status_condition_4 = true
	layer.sync(world)
	var ship: Hd2dSeaShip = layer.ship_of(npc.uid)
	await _wait(0.1)
	npc.status_condition_4 = false
	layer.sync(world)
	await _wait(0.4)
	# 远窗调度把它放回海面（水道里）
	npc.world_x = 20
	npc.world_y = 10
	layer.sync(world)
	assert_true(ship.visible, "回到海面：重新出现")
	assert_almost_eq(ship.opacity, 1.0, 0.0001, "不透明")
	assert_true(npc.uid in layer.drawn)
	assert_true(
		ship.position.is_equal_approx(Hd2dSeaFleetLayer.ship_point(Vector2i(20, 10), 1.0)),
		"按新出现的船直接落位"
	)
