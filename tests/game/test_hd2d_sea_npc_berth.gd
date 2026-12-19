# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：RC-438（RC-435 合入后线 7 实拍（主导 2026-11-30 批准改法）：近窗 NPC 开到港旁最后一格时，舰队层把所有舰队都过
# 停港让位（place），行进中的船被横挪约 1.6 格到徽标旁的泊位，船头跟着位移转向再转回，一甩一回。
# 改为：停港船位只给停港舰队（停港标记，或已在港口格上）；行进中的舰队按真实格位加格内分数画；
# 进港那一刻补间到泊位，且不随这段位移转船头）。
extends GutTest

## 假泊位：离真实格位 (0, -2) 格，看得出用没用
const BERTH_SHIFT: Vector3 = Vector3(0.0, 0.0, -2.0)


class ListWorld:
	extends WorldService

	var shown: Array[Fleet] = []
	var port_cells: Array[Vector2i] = []

	func list_visible_fleets() -> Array[Fleet]:
		return shown

	func get_sea_cell_kind(position: Vector2i) -> int:
		return 2 if position in port_cells else 0


var _calls: int = 0


func _berth(cell: Vector2i, _length: float, _uid: int, _heading: int) -> Vector3:
	_calls += 1
	return Hd2dSeaFleetLayer.ship_point(cell, 1.0) + BERTH_SHIFT


func _setup() -> Array:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.new_game(data, 0)
	var world: ListWorld = ListWorld.new(state, data, EventBus.new())
	var layer: Hd2dSeaFleetLayer = Hd2dSeaFleetLayer.new()
	add_child_autofree(layer)
	layer.place = _berth
	layer.step_seconds = 0.05
	var npc: Fleet = Fleet.new()
	npc.uid = 999
	npc.status_condition_0 = true
	npc.world_x = 20
	npc.world_y = 20
	npc.fraction_x = 30
	npc.fraction_y = 30
	npc.heading = 2
	world.shown = [npc]
	return [layer, world, npc]


func test_moving_fleet_skips_berth_and_keeps_fraction() -> void:
	var parts: Array = _setup()
	var world: ListWorld = parts[1]
	var npc: Fleet = parts[2]
	var layer: Hd2dSeaFleetLayer = parts[0]
	npc.fraction_x = 50
	_calls = 0
	layer.sync(world)
	var ship: Hd2dSeaShip = layer.ship_of(npc.uid)
	var expect: Vector3 = (
		Hd2dSeaFleetLayer.ship_point(Vector2i(20, 20), 1.0)
		+ Hd2dSeaFleetLayer.fraction_offset(50, 30, 1.0)
	)
	assert_eq(_calls, 0, "行进中的舰队不过停港让位")
	assert_true(ship.position.is_equal_approx(expect), "按真实格位加格内分数画")


func test_docked_fleet_uses_berth() -> void:
	var parts: Array = _setup()
	var world: ListWorld = parts[1]
	var npc: Fleet = parts[2]
	var layer: Hd2dSeaFleetLayer = parts[0]
	npc.status_condition_4 = true
	layer.sync(world)
	var expect: Vector3 = Hd2dSeaFleetLayer.ship_point(Vector2i(20, 20), 1.0) + BERTH_SHIFT
	assert_true(layer.ship_of(npc.uid).position.is_equal_approx(expect), "停港舰队画在泊位")
	assert_lt(layer.ship_of(npc.uid).scale.x, 1.0)
	npc.status_condition_4 = false
	layer.sync(world)
	assert_eq(layer.ship_of(npc.uid).scale, Vector3.ONE)


func test_fleet_on_port_cell_counts_as_docked() -> void:
	var parts: Array = _setup()
	var world: ListWorld = parts[1]
	var npc: Fleet = parts[2]
	world.port_cells = [Vector2i(20, 20)]
	assert_true(Hd2dSeaFleetLayer.docked(world, npc), "到达流程放到港口格上也算停港")
	world.port_cells = []
	assert_false(Hd2dSeaFleetLayer.docked(world, npc))


## 进港那一刻：补间滑到泊位，船头保持原航向，不跟这段横移转向。
func test_entering_port_slides_to_berth_without_turning_bow() -> void:
	var parts: Array = _setup()
	var world: ListWorld = parts[1]
	var npc: Fleet = parts[2]
	var layer: Hd2dSeaFleetLayer = parts[0]
	layer.sync(world)
	var ship: Hd2dSeaShip = layer.ship_of(npc.uid)
	for frame: int in 30:
		await get_tree().process_frame
	var bow: Vector2 = ship.facing()
	npc.status_condition_4 = true
	layer.sync(world)
	var goal: Vector3 = Hd2dSeaFleetLayer.ship_point(Vector2i(20, 20), 1.0) + BERTH_SHIFT
	assert_false(ship.position.is_equal_approx(goal), "两格内补间过去，不是瞬移")
	var elapsed: float = 0.0
	while elapsed < 0.5:
		await get_tree().process_frame
		elapsed += get_process_delta_time()
	assert_true(ship.position.is_equal_approx(goal), "补间结束停在泊位")
	assert_almost_eq(rad_to_deg(absf(ship.facing().angle_to(bow))), 0.0, 1.0, "船头不随横移转向")
