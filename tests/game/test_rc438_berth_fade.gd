# 需求：REQ-M13-PRESENT   验收：无（RC-438 第二轮：RC23 实机卡塔赫纳 NPC 进港，船在相邻两帧间直接跳到名牌上方的泊位）
# 原因：进港滑到泊位走 Hd2dSeaFleetLayer._move，离船超过 MOVE_REACH（2.5 格）就直接落位；里斯本泊位约 1.6 格在门槛内，
# 卡塔赫纳泊位在名牌上方、离船两个船身，就一帧跳过去。
# 修法（主导 12-03 定方案 2）：停港由假变真、之前画过这艘船，且泊位超过 2.5 格时，原位淡出约 0.15 秒、泊位淡入约 0.15 秒；
# 2.5 格内照旧侧滑；读档、跳格、换视窗仍直接落位。泊位选择不改。
extends GutTest

const CARTAGENA: int = 43

var _shift: Vector3 = Vector3.ZERO


class ListWorld:
	extends WorldService

	var shown: Array[Fleet] = []

	func list_visible_fleets() -> Array[Fleet]:
		return shown

	func get_sea_cell_kind(_position: Vector2i) -> int:
		return 0


func _berth(cell: Vector2i, _length: float, _uid: int, _heading: int) -> Vector3:
	return Hd2dSeaFleetLayer.ship_point(cell, 1.0) + _shift


func _setup() -> Array:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.new_game(data, 0)
	var world: ListWorld = ListWorld.new(state, data, EventBus.new())
	var layer: Hd2dSeaFleetLayer = Hd2dSeaFleetLayer.new()
	add_child_autofree(layer)
	layer.place = _berth
	layer.step_seconds = 0.2
	var npc: Fleet = Fleet.new()
	npc.uid = 999
	npc.status_condition_0 = true
	npc.world_x = 20
	npc.world_y = 20
	npc.fraction_x = 30
	npc.fraction_y = 30
	npc.heading = 1
	world.shown = [npc]
	return [layer, world, npc]


func _wait(seconds: float) -> void:
	var elapsed: float = 0.0
	while elapsed < seconds:
		await get_tree().process_frame
		elapsed += get_process_delta_time()


## 进港那一刻泊位离船 3 格：不是一帧落位，而是原位淡出、到泊位淡入，船头不动；结束后不透明、停在泊位。
func test_far_berth_fades_out_and_in() -> void:
	var parts: Array = _setup()
	var layer: Hd2dSeaFleetLayer = parts[0]
	var world: ListWorld = parts[1]
	var npc: Fleet = parts[2]
	_shift = Vector3(0.0, 0.0, -3.0)
	layer.sync(world)
	var ship: Hd2dSeaShip = layer.ship_of(npc.uid)
	var start: Vector3 = ship.position
	await _wait(0.3)
	var bow: Vector2 = ship.facing()
	npc.status_condition_4 = true
	layer.sync(world)
	var goal: Vector3 = Hd2dSeaFleetLayer.ship_point(Vector2i(20, 20), 1.0) + _shift
	assert_true(ship.position.is_equal_approx(start), "进港当帧仍在原位，没有一帧跳到泊位")
	await _wait(0.07)
	assert_true(ship.position.is_equal_approx(start), "淡出期间留在原位")
	assert_between(ship.opacity, 0.05, 0.95, "淡出中")
	var seen_at_goal_faded: bool = false
	var elapsed: float = 0.0
	while elapsed < 0.6:
		await get_tree().process_frame
		elapsed += get_process_delta_time()
		if ship.position.is_equal_approx(goal) and ship.opacity < 0.95:
			seen_at_goal_faded = true
		# 原位与泊位之间没有中间位置（不横穿名牌、岸角）
		assert_true(
			ship.position.is_equal_approx(start) or ship.position.is_equal_approx(goal), "只在原位或泊位"
		)
		# 同一 tick 里视图重复同步：目标没变，不打断淡出淡入
		layer.sync(world)
	assert_true(seen_at_goal_faded, "在泊位淡入")
	assert_true(ship.position.is_equal_approx(goal), "结束停在泊位")
	assert_almost_eq(ship.opacity, 1.0, 0.0001, "结束不透明")
	assert_almost_eq(rad_to_deg(absf(ship.facing().angle_to(bow))), 0.0, 1.0, "船头不动")


## 2.5 格内照旧侧滑：全程不透明，有中间位置。
func test_near_berth_still_slides() -> void:
	var parts: Array = _setup()
	var layer: Hd2dSeaFleetLayer = parts[0]
	var world: ListWorld = parts[1]
	var npc: Fleet = parts[2]
	_shift = Vector3(0.0, 0.0, -2.0)
	layer.sync(world)
	var ship: Hd2dSeaShip = layer.ship_of(npc.uid)
	var start: Vector3 = ship.position
	await _wait(0.3)
	npc.status_condition_4 = true
	layer.sync(world)
	var goal: Vector3 = Hd2dSeaFleetLayer.ship_point(Vector2i(20, 20), 1.0) + _shift
	var between: bool = false
	var elapsed: float = 0.0
	while elapsed < 0.4:
		await get_tree().process_frame
		elapsed += get_process_delta_time()
		assert_almost_eq(ship.opacity, 1.0, 0.0001, "侧滑不淡")
		if not ship.position.is_equal_approx(start) and not ship.position.is_equal_approx(goal):
			between = true
	assert_true(between, "补间经过中间位置")
	assert_true(ship.position.is_equal_approx(goal))


## 直接落位的几种照旧：新画出（读档、换视窗进来）就在港里；已停港的船泊位变远（不是进港那一刻）。
func test_snap_cases_unchanged() -> void:
	var parts: Array = _setup()
	var layer: Hd2dSeaFleetLayer = parts[0]
	var world: ListWorld = parts[1]
	var npc: Fleet = parts[2]
	_shift = Vector3(0.0, 0.0, -3.0)
	npc.status_condition_4 = true
	layer.sync(world)
	var ship: Hd2dSeaShip = layer.ship_of(npc.uid)
	var goal: Vector3 = Hd2dSeaFleetLayer.ship_point(Vector2i(20, 20), 1.0) + _shift
	assert_true(ship.position.is_equal_approx(goal), "新画出的停港船直接在泊位")
	assert_almost_eq(ship.opacity, 1.0, 0.0001)
	await _wait(0.1)
	_shift = Vector3(3.0, 0.0, 0.0)
	layer.sync(world)
	goal = Hd2dSeaFleetLayer.ship_point(Vector2i(20, 20), 1.0) + _shift
	assert_true(ship.position.is_equal_approx(goal), "已停港的船泊位变远：直接落位")
	assert_almost_eq(ship.opacity, 1.0, 0.0001)


## 淡出中途目标又变（出港）：打断后恢复不透明，不留半透明的船。
func test_interrupted_fade_restores_opacity() -> void:
	var parts: Array = _setup()
	var layer: Hd2dSeaFleetLayer = parts[0]
	var world: ListWorld = parts[1]
	var npc: Fleet = parts[2]
	_shift = Vector3(0.0, 0.0, -3.0)
	layer.sync(world)
	var ship: Hd2dSeaShip = layer.ship_of(npc.uid)
	await _wait(0.3)
	npc.status_condition_4 = true
	layer.sync(world)
	await _wait(0.07)
	npc.status_condition_4 = false
	npc.world_x = 21
	layer.sync(world)
	assert_almost_eq(ship.opacity, 1.0, 0.0001, "打断后不透明")
	await _wait(0.4)
	assert_almost_eq(ship.opacity, 1.0, 0.0001)


## 整船淡：船下所有几何体（船模或占位剪影）一起设 transparency。
func test_ship_opacity_reaches_every_geometry() -> void:
	var ship: Hd2dSeaShip = Hd2dSeaShip.new()
	add_child_autofree(ship)
	ship.show_placeholder(Color.WHITE)
	ship.opacity = 0.25
	var parts: Array[Node] = ship.find_children("*", "GeometryInstance3D", true, false)
	assert_gt(parts.size(), 0)
	for node: Node in parts:
		assert_almost_eq((node as GeometryInstance3D).transparency, 0.75, 0.0001)
	ship.opacity = 1.0
	for node: Node in parts:
		assert_almost_eq((node as GeometryInstance3D).transparency, 0.0, 0.0001)


## 目标圈跟船一起淡：叠层按 ring_alpha 画。
func test_target_ring_follows_ship_opacity() -> void:
	var code: String = (
		(load("res://game/views/hd2d/sea/hd2d_sea_wayfinding.gd") as GDScript).source_code
	)
	assert_string_contains(code, "overlay.ring_alpha = ship.opacity")


func _data() -> GameData:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty() or not DirAccess.dir_exists_absolute(directory):
		pending("真实内容须设置 NEWKOUKAI2_DATA；缺数据不计为通过")
		return null
	return GameData.load_from(directory)


## 卡塔赫纳真实地图：NPC 从西南驶来（航向东北）进港，泊位离上一步船位超过 2.5 格，由舰队层走淡出淡入。
## 顺带输出泊位落到名牌上方的原因：a 别的船占了近处泊位，b 按东北航向近处船体压岸。
func test_cartagena_far_berth_fades() -> void:
	var data: GameData = _data()
	if data == null:
		return
	var port: PortDef = data.port(CARTAGENA)
	var map: WorldMapDef = data.world_map()
	var cell: Vector2i = Vector2i(port.world_x, port.world_y)
	var ports: Hd2dPortMarkerLayer = Hd2dPortMarkerLayer.new()
	add_child_autofree(ports)
	ports.configure(Hd2dSceneDesc.new().scene(&"sea"), 1.0, null)
	ports.build(data)
	var heading: int = 1
	# 上一步：港口西南邻近、2×2 都是水的格（NPC 只会走到可航行格上；RC-453 起站在不可航行格上的舰队不画）
	var from: Vector2i = cell - Vector2i(MoveRules.VECTORS[heading])
	for near: Vector2i in [
		Vector2i(-1, 1), Vector2i(-2, 1), Vector2i(-1, 2), Vector2i(-2, 2), Vector2i(-3, 2)
	]:
		if MoveRules.passable(map, cell + near):
			from = cell + near
			break
	var lines: PackedStringArray = PackedStringArray()
	var far: Array[float] = []
	for length: float in [2.0, 2.5, 3.0]:
		ports._berths.clear()
		var alone: Vector2i = ports.berth(cell, map, length, 1, heading)
		ports._berths.clear()
		var loose: Vector2i = ports.berth(cell, map, length, -1, -1)
		var reach: float = Hd2dSeaFleetLayer.ship_point(alone, 1.0).distance_to(
			Hd2dSeaFleetLayer.ship_point(from, 1.0)
		)
		far.append(reach)
		lines.append(
			(
				"船长 %.1f：港口格 %s，上一步 %s；单船按东北航向泊位 %s（离上一步 %.2f 格）；不查航向与占位时 %s（%s）"
				% [
					length,
					cell,
					from,
					alone,
					reach,
					loose,
					"b 航向压岸" if loose != alone else "近处无压岸差别"
				]
			)
		)
		# 条件 a：另一艘船（同港、同航向）先停
		ports._berths.clear()
		var first: Vector2i = ports.berth(cell, map, length, 2, heading)
		var second: Vector2i = ports.berth(cell, map, length, 1, heading)
		lines.append("  另一船先停 %s → 本船 %s（%s）" % [first, second, "a 被占" if second != first else ""])
	for line: String in lines:
		gut.p(line)
	ports._berths.clear()
	var length_cells: float = 2.5
	# RC23 实拍：同港另一艘船先停在徽标西侧 (1849, 592)，本船被推到名牌上方（条件 a），离上一步约 4 格。
	ports.berth(cell, map, length_cells, 2, heading)
	var spot: Vector2i = ports.berth(cell, map, length_cells, 1, heading)
	_shift = Vector3.ZERO
	var layer: Hd2dSeaFleetLayer = Hd2dSeaFleetLayer.new()
	add_child_autofree(layer)
	layer.step_seconds = 0.2
	layer.place = func(c: Vector2i, _l: float, _u: int, _h: int) -> Vector3:
		return Hd2dSeaFleetLayer.ship_point(ports.berth(c, map, length_cells, 1, heading), 1.0)
	var state: GameState = GameState.new_game(data, 0)
	var world: ListWorld = ListWorld.new(state, data, EventBus.new())
	var npc: Fleet = Fleet.new()
	npc.uid = 1
	npc.status_condition_0 = true
	npc.world_x = from.x
	npc.world_y = from.y
	npc.fraction_x = 30
	npc.fraction_y = 30
	npc.heading = heading
	world.shown = [npc]
	layer.sync(world)
	var ship: Hd2dSeaShip = layer.ship_of(npc.uid)
	var start: Vector3 = ship.position
	await _wait(0.3)
	npc.world_x = cell.x
	npc.world_y = cell.y
	npc.status_condition_4 = true
	layer.sync(world)
	var goal: Vector3 = Hd2dSeaFleetLayer.ship_point(spot, 1.0)
	assert_gt(start.distance_to(goal), Hd2dSeaFleetLayer.MOVE_REACH, "另一船先停时本船泊位超过 2.5 格")
	assert_true(ship.position.is_equal_approx(start), "卡塔赫纳远泊位：进港当帧不跳")
	await _wait(0.5)
	assert_true(ship.position.is_equal_approx(goal), "淡入后停在泊位")
	assert_almost_eq(ship.opacity, 1.0, 0.0001)
