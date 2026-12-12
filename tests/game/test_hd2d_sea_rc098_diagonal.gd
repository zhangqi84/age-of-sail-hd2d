# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：RC-098（用户实机：海上斜向航行时船偶尔斜着平移漂过去，船头与移动方向不一致）；DEC-MOVE-CONTINUOUS。
# 原因：core 按格内分数移动（MoveRules：fraction 0–59，满 60 进一格），斜向时两轴分数一般不同步，跨格不在同一步；
# 视图只按整格补间，船走成横竖相间的阶梯，船头朝斜向、船身却横着或竖着平移。视图改按“整格 + 分数”连续摆放；
# 画面船头跟实际位移方向平滑转（Hd2dSeaShip.TURN_SECONDS），海流横漂、近岸改向时也不横着走（主导 2026-10-28）。
extends GutTest

const HD2D_SEA: PackedScene = preload("res://game/scenes/hd2d/sea.tscn")
const TICKS: int = 24
## 转向平滑留出的时间（秒）：比 Hd2dSeaShip.TURN_SECONDS 多一点，之后每帧位移都要沿画面船头
const SETTLE_SECONDS: float = 0.2
## 等补间、转向走完的帧数上限：只防死循环。按状态与累计帧时退出，不按固定帧数——
## 无头本机一帧可短到 1 毫秒，满载时又可能很长，固定帧数会截断补间或转向
const FRAME_CAP: int = 20000


func _event(data: Dictionary) -> GameEvent:
	var message: GameEvent = GameEvent.new()
	message.type = &"voyage.moved"
	message.data = data
	return message


## 按 MoveRules.attempt 的进位规则推进一 tick（开阔海面，不查地形）。
static func _advance(fleet: Fleet, delta: Vector2i) -> void:
	var fraction: Vector2i = Vector2i(fleet.fraction_x, fleet.fraction_y) + delta
	var cell: Vector2i = Vector2i(fleet.world_x, fleet.world_y)
	for axis: int in 2:
		if fraction[axis] >= Hd2dSeaFleetLayer.FRACTION_UNIT:
			cell[axis] += 1
			fraction[axis] -= Hd2dSeaFleetLayer.FRACTION_UNIT
		elif fraction[axis] < 0:
			cell[axis] -= 1
			fraction[axis] += Hd2dSeaFleetLayer.FRACTION_UNIT
	fleet.world_x = cell.x
	fleet.world_y = cell.y
	fleet.fraction_x = fraction.x
	fleet.fraction_y = fraction.y


func _view(fraction: Vector2i, heading: int) -> Hd2dSeaView:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	assert_true(session.reset_title())
	var fleet: Fleet = session.ctx.state.player_fleet()
	fleet.world_x = 14
	fleet.world_y = 13
	fleet.fraction_x = fraction.x
	fleet.fraction_y = fraction.y
	fleet.heading = heading
	var world: WorldService = session.ctx.services.world
	world.sea_origin = Vector2i(3, 2)
	var stage: Node3D = HD2D_SEA.instantiate()
	add_child_autofree(stage)
	var view: Hd2dSeaView = stage.get_node("View")
	view.configure(session, null, 8.0)
	view.idle_steps = false
	view.enter(session.ctx.state)
	return view


## 规则航向 heading，每 tick 实际位移 delta（分数），航行 TICKS 步：返回 [转向平滑后每帧位移与画面船头的最大夹角（度），
## 原地不动的 tick 数，总位移]。
func _sail(view: Hd2dSeaView, heading: int, delta: Vector2i) -> Array:
	var fleet: Fleet = view.session.ctx.state.player_fleet()
	var start: Vector3 = view.player.position
	var worst: float = 0.0
	var stalls: int = 0
	var elapsed: float = 0.0
	for tick: int in TICKS:
		var before: Vector3 = view.player.position
		_advance(fleet, delta)
		view.on_event(_event({"heading": heading, "moved": true}))
		var last: Vector3 = view.player.position
		for frame: int in FRAME_CAP:
			await get_tree().process_frame
			elapsed += get_process_delta_time()
			var now: Vector3 = view.player.position
			var motion: Vector2 = Vector2(now.x - last.x, now.z - last.z)
			# 换向后画面终点按最近几 tick 的平均过渡（Hd2dSeaStepPace.TRAIL_TICKS）；本用例动画 8 倍速，船头
			# 转向（TURN_SECONDS）跨好几 tick，再留 3 tick 转完再量。
			var settled: bool = elapsed > SETTLE_SECONDS and tick >= Hd2dSeaStepPace.TRAIL_TICKS + 3
			if settled and motion.length() > 1e-4:
				worst = maxf(worst, rad_to_deg(absf(motion.angle_to(view.player.facing()))))
			last = now
			if view._tween == null or not view._tween.is_running():
				break
		if view.player.position.distance_to(before) < 1e-4:
			stalls += 1
	return [worst, stalls, view.player.position - start]


func test_diagonal_sailing_moves_along_bow() -> void:
	# 航向 3（东南）航速 7，起始分数两轴错开：整格补间时每一步都是横竖相间
	var view: Hd2dSeaView = _view(Vector2i(5, 50), 3)
	var result: Array = await _sail(view, 3, MoveRules.VECTORS[3] * 7)
	var worst: float = result[0]
	var stalls: int = result[1]
	var travelled: Vector3 = result[2]
	assert_lt(worst, 1.0, "每帧位移都沿船头；整格补间时有 45° 的横竖平移")
	assert_eq(stalls, 0, "每 tick 都前进，不在格内停住")
	# 画面终点取最近 4 tick 规则位置的平均（船首浪闪烁修正），航行中比规则位置落后 1.5 个 tick 的位移。
	var expected: float = (
		(TICKS - 1.5) * 7 / float(Hd2dSeaFleetLayer.FRACTION_UNIT) * view.cell_size
	)
	assert_almost_eq(travelled.x, expected, 1e-3, "东向走过的距离等于分数之和")
	assert_almost_eq(travelled.z, expected, 1e-3)
	assert_eq(view.player.heading, 3, "规则航向照记")
	view.leave()


func test_current_drift_turns_bow_along_track() -> void:
	# 正东航行、北向海流：位移 (12, −5)，船头转到实际航迹上，不横着漂
	var view: Hd2dSeaView = _view(Vector2i(30, 30), 2)
	var result: Array = await _sail(view, 2, MoveRules.VECTORS[2] * 12 + MoveRules.VECTORS[0] * 5)
	var worst: float = result[0]
	assert_lt(worst, 1.0, "海流横漂时船头跟航迹")
	assert_almost_eq(
		view.player.facing().angle_to(Vector2(12, -5)), 0.0, deg_to_rad(1.0), "船头朝 (12, −5)"
	)
	view.leave()


func test_coast_detour_and_slide_turn_bow_along_track() -> void:
	# 近岸受阻：规则航向正北，MoveRules 改走东北（heading + 1），fleet.heading 不变
	var view: Hd2dSeaView = _view(Vector2i(30, 30), 0)
	var detour: Array = await _sail(view, 0, MoveRules.VECTORS[1] * 10)
	var detour_worst: float = detour[0]
	assert_lt(detour_worst, 1.0, "改向绕行时船头跟实际位移")
	assert_eq(view.player.heading, 0, "规则航向不动")
	# 贴岸滑行：航向东北、北边是岸，只有东向分数在走
	var slide: Array = await _sail(view, 1, Vector2i(10, 0))
	var slide_worst: float = slide[0]
	assert_lt(slide_worst, 1.0, "顺着海岸滑时船头沿海岸")
	view.leave()


func test_bow_turns_to_heading_when_not_moving() -> void:
	var view: Hd2dSeaView = _view(Vector2i(30, 30), 2)
	assert_almost_eq(view.player.facing().angle_to(Vector2(1, 0)), 0.0, 1e-4, "进入海上时船头直接对准航向")
	view.on_event(_event({"heading": 4, "moved": false}))
	var turned: float = 0.0
	for frame: int in FRAME_CAP:
		await get_tree().process_frame
		turned += get_process_delta_time()
		if turned > SETTLE_SECONDS:
			break
	assert_almost_eq(view.player.facing().angle_to(Vector2(0, 1)), 0.0, 1e-4, "原地转到新航向（正南）")
	view.leave()


func test_npc_fleet_moves_continuously_along_bow() -> void:
	var view: Hd2dSeaView = _view(Vector2i(30, 30), 2)
	var state: GameState = view.session.ctx.state
	var npc: Fleet = Fleet.new()
	npc.uid = 999
	npc.slot = 1
	npc.status_condition_0 = true
	npc.world_x = 16
	npc.world_y = 14
	npc.fraction_x = 5
	npc.fraction_y = 50
	npc.heading = 3
	state.fleets.append(npc)
	var world: WorldService = view.session.ctx.services.world
	world.lookout_radius = 6
	view.refresh()
	var ship: Hd2dSeaShip = view.fleets.ship_of(npc.uid)
	assert_not_null(ship, "旗舰旁的舰队可见")
	var worst: float = 0.0
	var stalls: int = 0
	var elapsed: float = 0.0
	for tick: int in TICKS:
		var before: Vector3 = ship.position
		_advance(npc, MoveRules.VECTORS[3] * 7)
		view.refresh()
		var last: Vector3 = ship.position
		for frame: int in FRAME_CAP:
			await get_tree().process_frame
			elapsed += get_process_delta_time()
			var now: Vector3 = ship.position
			var motion: Vector2 = Vector2(now.x - last.x, now.z - last.z)
			# 换向后画面终点按最近几 tick 的平均过渡（Hd2dSeaStepPace.TRAIL_TICKS）；本用例动画 8 倍速，船头
			# 转向（TURN_SECONDS）跨好几 tick，再留 3 tick 转完再量。
			var settled: bool = elapsed > SETTLE_SECONDS and tick >= Hd2dSeaStepPace.TRAIL_TICKS + 3
			if settled and motion.length() > 1e-4:
				worst = maxf(worst, rad_to_deg(absf(motion.angle_to(ship.facing()))))
			last = now
			if frame > 0 and elapsed > (tick + 1) * view.step_duration():
				break
		if ship.position.distance_to(before) < 1e-4:
			stalls += 1
	assert_lt(worst, 1.0, "NPC 舰队每帧位移沿船头")
	assert_eq(stalls, 0, "NPC 每 tick 都前进")
	view.leave()


func test_fraction_offset_is_continuous_across_cell_boundary() -> void:
	var meters: float = 2.0
	var before: Vector3 = (
		Hd2dSeaFleetLayer.ship_point(Vector2i(10, 4), meters)
		+ Hd2dSeaFleetLayer.fraction_offset(59, 30, meters)
	)
	var after: Vector3 = (
		Hd2dSeaFleetLayer.ship_point(Vector2i(11, 4), meters)
		+ Hd2dSeaFleetLayer.fraction_offset(0, 30, meters)
	)
	assert_almost_eq(
		after.x - before.x, meters / Hd2dSeaFleetLayer.FRACTION_UNIT, 1e-5, "跨格只差一个分数单位"
	)
	assert_eq(Hd2dSeaFleetLayer.fraction_offset(30, 30, meters), Vector3.ZERO, "分数 30 落在整格船位")
