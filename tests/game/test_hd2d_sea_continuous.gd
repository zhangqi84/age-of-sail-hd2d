# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：主导转用户 2026-11-14：海上点完目的地后“船走起来一卡一卡的”；用户定“松手漂流的时候应该是慢的，但是当我点击
# 目的地后，自动航行和长按方向键的速度应该是一致的”（DEC-AUTOPILOT-PACE）。原来无输入步先原地等“海上速度”的 idle 秒，
# 再用 step 秒补间走一格，画面走 0.2 秒、停 0.5 秒。现在：按住方向键与自动航行每 tick 都是 step；松手漂航补间匀速走完
# 整个周期 step + idle。tick 之间都不停船。流程用最小替身，节奏同 VoyageFlow（同 test_hd2d_sea_responsive）。
extends GutTest

const HD2D_SEA: PackedScene = preload("res://game/scenes/hd2d/sea.tscn")
## 规则每 tick 前进的格内分数（60 为一格）：三分之一格，几个周期内不出合成地图的开阔海面。
const SPEED: int = 20
## 偏速判定的时间窗：每个周期切成几窗（按引擎帧时长累计，不看墙钟）。
const WINDOWS_PER_PERIOD: int = 6

var view: Hd2dSeaView
var fleet: Fleet
var voyage: VoyageControl
var ticks: int = 0
var tick_usec: Array[int] = []
var _running: bool = true
var _fps: int = 0
## 阶梯位移：单数 tick 走横轴、双数 tick 走纵轴（自动航行、海流横漂时 core 常按单轴进位）
var _zigzag: bool = false


func _setup(sea_delay: int) -> void:
	_running = true
	_zigzag = false
	ticks = 0
	tick_usec.clear()
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	assert_true(session.reset_title())
	session.ctx.state.settings.sea_delay = sea_delay
	fleet = session.ctx.state.player_fleet()
	fleet.world_x = 14
	fleet.world_y = 13
	fleet.fraction_x = 0
	fleet.fraction_y = 30
	fleet.heading = 2
	voyage = session.ctx.state.voyage
	voyage.anchored = false
	var world: WorldService = session.ctx.services.world
	world.sea_origin = Vector2i(3, 2)
	var stage: Node3D = HD2D_SEA.instantiate()
	add_child_autofree(stage)
	view = stage.get_node("View")
	view.configure(session, null, 1.0)
	view.enter(session.ctx.state)
	_flow()


func before_each() -> void:
	# 无头运行不限帧率，一帧零点几毫秒；按 60 帧跑，逐帧位移才有意义。
	_fps = Engine.max_fps
	Engine.max_fps = 60


func after_each() -> void:
	Engine.max_fps = _fps
	_running = false
	if view != null:
		view.leave()
	await get_tree().process_frame


func _event() -> GameEvent:
	var message: GameEvent = GameEvent.new()
	message.type = &"voyage.moved"
	message.data = {"heading": fleet.heading, "moved": not voyage.anchored}
	return message


## 最小航海流程：无输入步与按住方向键（改航向），每 tick 规则向东走三分之一格（下锚时不动）。
func _flow() -> void:
	while _running:
		var command: SeaCommand = await view.request_input()
		if not _running:
			return
		if not command.cancelled and command.action != &"move":
			continue
		if not command.cancelled:
			ControlRules.manual(voyage, fleet, command.value)
		if not voyage.anchored and _zigzag and ticks % 2 == 1:
			fleet.fraction_y += SPEED
			if fleet.fraction_y >= 60:
				fleet.world_y += 1
				fleet.fraction_y -= 60
		elif not voyage.anchored:
			fleet.fraction_x += SPEED
			if fleet.fraction_x >= 60:
				fleet.world_x += 1
				fleet.fraction_x -= 60
		ticks += 1
		tick_usec.append(Time.get_ticks_usec())
		view.on_event(_event())


## 记录 seconds 秒内每帧的旗舰画面 x 与帧间隔（无头运行帧很快，按墙钟记）。
func _record(seconds: float) -> Array[Vector2]:
	var samples: Array[Vector2] = []
	var start: int = Time.get_ticks_usec()
	while (Time.get_ticks_usec() - start) / 1e6 < seconds:
		var delta: float = await _frame()
		samples.append(Vector2(view.player.position.x, delta))
	return samples


## 等一帧，返回这一帧引擎给的处理时长（补间按它推进；满载时墙钟不准）。
func _frame() -> float:
	await get_tree().process_frame
	return view.get_process_delta_time()


func _direction_key(direction: int) -> Key:
	GameInputActions.ensure()
	for event: InputEvent in InputMap.action_get_events(GameInputActions.DIRECTIONS[direction]):
		if event is InputEventKey:
			var key: InputEventKey = event
			return key.keycode if key.keycode != KEY_NONE else key.physical_keycode
	return KEY_NONE


func _key(keycode: Key, pressed: bool) -> void:
	var key: InputEventKey = InputEventKey.new()
	key.keycode = keycode
	key.physical_keycode = keycode
	key.pressed = pressed
	view.controls._unhandled_input(key)


## 记三个周期：画面位置逐帧单调前进，tick 之间没有静止帧，逐帧船速 = 每 tick 位移 / period，tick 间隔 = period。
func _check_pace(label: String, period: float) -> void:
	var start: int = ticks
	while ticks < start + 2:
		await _frame()
	tick_usec.clear()
	var samples: Array[Vector2] = await _record(period * 3.0)
	var backward: int = 0
	var speed: float = view.cell_size * SPEED / 60.0 / period
	# 逐帧断言都改成不随掉帧变的判法（主导 2026-11-14：机器忙时帧少四成、个别帧没推进，和被测代码无关）：
	# - 偏速：按引擎帧时长累计成 WINDOWS_PER_PERIOD 分之一周期的窗，比窗内平均船速；
	# - 静止：量连续没动的时长（按帧时长累计），不数静止帧；真停船是整段 idle（周期的一大截），
	#   掉帧最多是一窗加一帧；
	# - tick 间隔：容差加上记到的最长帧时长（tick 只能落在帧上）；
	# - 倒退只看位移方向，和帧时长无关，照旧逐帧。
	var window: float = period / WINDOWS_PER_PERIOD
	var windows: int = 0
	var off_pace: int = 0
	var span: float = 0.0
	var travel: float = 0.0
	var resting: float = 0.0
	var longest_rest: float = 0.0
	var longest_frame: float = 0.0
	for index: int in range(1, samples.size()):
		var moved: float = samples[index].x - samples[index - 1].x
		var delta: float = samples[index].y
		longest_frame = maxf(longest_frame, delta)
		if moved < -1e-5:
			backward += 1
		if absf(moved) < 1e-5:
			resting += delta
			longest_rest = maxf(longest_rest, resting)
		else:
			resting = 0.0
		span += delta
		travel += moved
		if span >= window:
			windows += 1
			var mean: float = travel / span
			if mean > speed * 3.0 or mean < speed / 3.0:
				off_pace += 1
			span = 0.0
			travel = 0.0
	gut.p(
		(
			"%s：%d 帧，最长帧 %.3f 秒，最长静止 %.3f 秒，倒退 %d，%d 窗偏速 %d"
			% [label, samples.size(), longest_frame, longest_rest, backward, windows, off_pace]
		)
	)
	assert_eq(backward, 0, "%s：不倒退" % label)
	assert_lte(longest_rest, window + longest_frame, "%s：tick 之间没有停船" % label)
	assert_gt(windows, 0, "%s：记满了时间窗" % label)
	# 段首按上一段末速度起步（Hermite，限 3 倍），每个 tick 交界最多一窗偏出；三个周期最多 3 窗。
	assert_lte(off_pace, 3, "%s：窗内平均船速没有忽快忽慢" % label)

	var gaps: Array[float] = []
	for index: int in range(1, tick_usec.size()):
		gaps.append((tick_usec[index] - tick_usec[index - 1]) / 1e6)
	gaps.sort()
	assert_false(gaps.is_empty(), "%s：记到了 tick" % label)
	if not gaps.is_empty():
		var middle: float = gaps[gaps.size() / 2]
		var slack: float = maxf(0.05, period * 0.2) + longest_frame
		assert_almost_eq(middle, period, slack, "%s：tick 间隔" % label)
	assert_almost_eq(view._pace.tick, period, 1e-4, "%s：画面周期" % label)


func _close() -> void:
	_running = false
	view.leave()
	await get_tree().process_frame


## 松手漂航（无输入、无目的地）：慢一档，补间匀速走完整个周期 step + idle，tick 之间不停船。
func test_drift_sails_continuously_at_slow_pace() -> void:
	for delay: int in [0, 5, 10]:
		_setup(delay)
		await _check_pace("漂航 海上速度 %d" % delay, view.step_duration() + view.idle_seconds())
		await _close()


## 点了目的地的自动航行与按住方向键同速：每 tick step，不受海上速度影响；目的地到达或取消后切回漂航。
func test_autopilot_matches_held_key_and_drift_resumes() -> void:
	for delay: int in [0, 5, 10]:
		_setup(delay)
		voyage.auto_navigation = true
		await _check_pace("自动航行 海上速度 %d" % delay, view.step_duration())
		voyage.auto_navigation = false
		await _check_pace("取消目的地后 海上速度 %d" % delay, view.step_duration() + view.idle_seconds())
		await _close()
	_setup(5)
	_key(_direction_key(2), true)
	await _check_pace("按住方向键", view.step_duration())
	_key(_direction_key(2), false)
	await _close()


## 规则没动（下锚）的 tick：船停在原地，不抖。
func test_anchored_ticks_do_not_jitter() -> void:
	_setup(1)
	while ticks < 1:
		await _frame()
	voyage.anchored = true
	var start: int = ticks
	while ticks < start + 2:
		await _frame()
	var samples: Array[Vector2] = await _record(0.8)
	for sample: Vector2 in samples:
		assert_almost_eq(sample.x, samples[0].x, 1e-4, "下锚时画面不动")
	assert_gt(ticks, start + 2, "下锚中时间照走")


## 按住到松手：段首速度接上段末速度（Hermite），不突然变慢；起点与终点位置不变、全程单调。
func test_ease_joins_previous_speed() -> void:
	var pace: Hd2dSeaStepPace = Hd2dSeaStepPace.new()
	var at: Vector3 = Vector3.ZERO
	var cell: Vector3 = Vector3(1, 0, 0)
	pace.shape(at, 1.0, 0.2, 0)
	assert_almost_eq(pace.ease(0.5), 0.5, 1e-6, "没有上一段时匀速")
	pace.finished(cell, 0)
	# 下一段（松手后的无输入步，周期 0.7 秒）紧接上一段（按住时 0.2 秒一格）。
	pace.shape(cell, 1.0, 0.7, 10000)
	var slope: float = (pace.ease(0.001) - pace.ease(0.0)) / 0.001
	assert_almost_eq(slope, 3.0, 0.05, "起步斜率接上段末速度（限 3 倍）")
	var last: float = 0.0
	for step: int in range(1, 101):
		var value: float = pace.ease(step / 100.0)
		assert_true(value >= last - 1e-6, "单调")
		last = value
	assert_almost_eq(pace.ease(1.0), 1.0, 1e-6, "终点不变")
	# 中间隔了菜单（停顿超过 CARRY_MAX）就从头匀速。
	pace.finished(cell * 2.0, 0)
	pace.shape(cell * 2.0, 1.0, 0.7, 1000000)
	assert_almost_eq(pace.ease(0.5), 0.5, 1e-6, "长停顿后匀速")


## 这一 tick 没有补间（规则没发移动事件）时，补足剩下的等待，tick 间隔照旧。
func test_idle_wait_covers_tick_without_tween() -> void:
	var pace: Hd2dSeaStepPace = Hd2dSeaStepPace.new()
	assert_eq(pace.idle_wait(0), 0.0, "还没交过命令不等")
	pace.begin_tick(0.7, 1000000)
	assert_almost_eq(pace.idle_wait(1100000), 0.6, 1e-6, "只过了 0.1 秒，再等 0.6 秒")
	assert_eq(pace.idle_wait(2000000), 0.0, "补间已走完整个周期，不再等")
	assert_almost_eq(pace.period(0.2), 0.7, 1e-6)


## 阶梯位移（横、竖相间）时船头不左右摆、航迹不回落（用户 2026-11-14：“船头的浪花一闪一闪”）：
## 船头按近几 tick 的位移混合转向，稳在斜向附近；连续航行期间航迹速度比保持满值。
func test_staircase_course_is_steady_and_wake_holds() -> void:
	_setup(5)
	_zigzag = true
	voyage.auto_navigation = true
	while ticks < 6:
		await _frame()
	var angles: Array[float] = []
	var lowest: float = 1.0
	var longest_frame: float = 0.0
	var start: int = Time.get_ticks_usec()
	while (Time.get_ticks_usec() - start) / 1e6 < view.step_duration() * 6.0:
		longest_frame = maxf(longest_frame, await _frame())
		var facing: Vector2 = view.player.facing()
		angles.append(rad_to_deg(atan2(facing.y, facing.x)))
		lowest = minf(lowest, view._pace.wake)
	angles.sort()
	var spread: float = angles.back() - angles.front()
	gut.p("阶梯位移：船头角 %.1f°–%.1f°，航迹最低 %.3f" % [angles.front(), angles.back(), lowest])
	assert_lte(spread, 30.0, "船头摆动在 30° 以内（逐 tick 对准位移时约 90°）")
	# 掉帧时 tick 交界可能有一帧没有补间，航迹按帧时长回落一帧的量（WAKE_EASE_SECONDS 秒回落到 0）；
	# 真断档是连着几帧，回落远不止一帧。
	var dip: float = longest_frame / Hd2dSeaStepPace.WAKE_EASE_SECONDS
	assert_gte(lowest, 1.0 - dip - 1e-3, "连续航行中航迹速度比不回落（最多一帧）")
	await _close()


## 船首浪、航迹跟画面船位（用户 2026-11-14：“船头的浪花一闪一闪”）：原来 refresh 按规则格设船首浪位置，
## 下一段补间第一步之前海面按格位画一帧，每 tick 在船前闪一下。航行几 tick 后停在两 tick 之间刷新一次，
## 交给海面的船首浪位置要等于画面船位（画面落后规则格，按格就差出去）。
func test_bow_wave_follows_shown_ship_on_refresh() -> void:
	_setup(5)
	voyage.auto_navigation = true
	while ticks < 4:
		await _frame()
	_running = false
	while view._tween != null and view._tween.is_running():
		await _frame()
	view.refresh()
	var shown: Vector2 = Vector2(view.player.position.x, view.player.position.z) / view.cell_size
	var rule: Vector3 = view.ship_point(view._position)
	assert_gt(Vector2(rule.x, rule.z).distance_to(shown), 0.05, "画面船位不在规则格上（夹具前提）")
	assert_almost_eq(view.ground.ship_center.distance_to(shown), 0.0, 1e-3, "刷新后船首浪仍在画面船位")
	view.leave()
	await get_tree().process_frame
