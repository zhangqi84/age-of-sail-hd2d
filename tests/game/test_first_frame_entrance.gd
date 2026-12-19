# 验收：无（首帧一致性探针的入场补间窄豁免，#1824 复验 FFC 失败的回归，无对应 ACC 条目）
# 用 #1824 复验 gut5.log 里的真实首帧（晚驱动@1920x1080，city.sidebar.menu27，轴线是面板底边 928）：
# 原位展开的面板放行；轴心漂移、越出面板底边的命令钮必须报出来；登记不全或时长超限不放行。
extends GutTest

const AXIS: float = 928.0
const PANEL_FINAL: Rect2 = Rect2(1576.0, 592.0, 320.0, 336.0)
const BUTTON_FINAL: Rect2 = Rect2(1596.0, 610.0, 280.0, 60.0)


func test_real_panel_unfold_passes() -> void:
	var rects: Array[Rect2] = _series(Rect2(1576.0, 876.5, 320.0, 51.5), PANEL_FINAL)
	assert_true(FirstFrameCensus.entrance_track_ok(rects, AXIS), "面板原位展开：底边始终在轴线上")


func test_real_drifting_buttons_are_caught() -> void:
	# 键盘走查与鼠标走查各一条：命令钮首帧在轴线下方（轴心按 global_position 算、逐帧漂移）。
	for first: Rect2 in [Rect2(1596.0, 894.3, 280.0, 9.2), Rect2(1596.0, 903.0, 280.0, 7.6)]:
		var rects: Array[Rect2] = _series(first, BUTTON_FINAL)
		assert_false(FirstFrameCensus.entrance_track_ok(rects, AXIS), "钮越出面板底边：%s" % first)
	# 最低一行（系统）首帧已出屏。
	var lowest: Array[Rect2] = _series(
		Rect2(1596.0, 1132.3, 280.0, 9.2), Rect2(1596.0, 850.0, 280.0, 60.0)
	)
	assert_false(FirstFrameCensus.entrance_track_ok(lowest, AXIS))


func test_correct_button_track_passes_and_rules_hold() -> void:
	# 修好后的钮：以 928 为轴缩放 s，上沿 = 928 − (928 − 610) × s。
	var rects: Array[Rect2] = []
	for scale: float in [0.15, 0.45, 0.7, 0.88, 0.97, 1.0, 1.0]:
		var top: float = AXIS - (AXIS - BUTTON_FINAL.position.y) * scale
		rects.append(Rect2(BUTTON_FINAL.position.x, top, BUTTON_FINAL.size.x, 60.0 * scale))
	assert_true(FirstFrameCensus.entrance_track_ok(rects, AXIS))
	var jump: Array[Rect2] = rects.duplicate()
	jump[0] = Rect2(BUTTON_FINAL.position.x, AXIS - 318.0 * 0.8, 280.0, 48.0)
	assert_false(FirstFrameCensus.entrance_track_ok(jump, AXIS), "⑤ 首帧先画大半截不放行")
	var back: Array[Rect2] = rects.duplicate()
	back[2] = rects[0]
	assert_false(FirstFrameCensus.entrance_track_ok(back, AXIS), "④ 缩放回退不放行")
	var shifted: Array[Rect2] = rects.duplicate()
	shifted[1] = Rect2(rects[1].position + Vector2(3.0, 0.0), rects[1].size)
	assert_false(FirstFrameCensus.entrance_track_ok(shifted, AXIS), "② 横向位移不放行")


func test_registration_must_be_complete() -> void:
	var holder: Control = Control.new()
	add_child_autofree(holder)
	holder.position = Vector2(0.0, AXIS - 10.0)
	holder.size = Vector2(10.0, 10.0)
	var rects: Array[Rect2] = _series(Rect2(1576.0, 876.5, 320.0, 51.5), PANEL_FINAL)
	var good: Dictionary = {"axis": holder, "seconds": 0.15, "why": "A2 城市 05"}
	assert_true(FirstFrameCensus.entrance_ok(good, rects))
	assert_false(FirstFrameCensus.entrance_ok({"axis": holder, "seconds": 0.3, "why": "x"}, rects))
	assert_false(FirstFrameCensus.entrance_ok({"axis": holder, "seconds": 0.15}, rects), "要写依据")
	assert_false(FirstFrameCensus.entrance_ok({"seconds": 0.15, "why": "x"}, rects), "要登记轴线")


func test_track_done_waits_for_entrance_duration_only_when_registered() -> void:
	var plain: Dictionary = {"entrance": {}, "elapsed": 0.01}
	assert_false(FirstFrameCensus._track_done(plain, FirstFrameCensus.SPAN))
	assert_true(FirstFrameCensus._track_done(plain, FirstFrameCensus.SPAN + 1), "普通控件仍严格第 SPAN 帧结束")
	var valid_entrance: Dictionary = {
		"entrance": {"seconds": 0.15, "why": "A2 城市 05"},
		"elapsed": 0.14,
	}
	assert_false(
		FirstFrameCensus._track_done(valid_entrance, FirstFrameCensus.SPAN + 1),
		"快机器 12 帧不足 0.15s 时继续跟到入场时长结束"
	)
	valid_entrance["elapsed"] = 0.21
	assert_false(
		FirstFrameCensus._track_done(valid_entrance, FirstFrameCensus.SPAN + 1), "达到时限后继续守完稳态保持窗"
	)
	valid_entrance["elapsed"] = (
		0.15 + FirstFrameCensus.ENTRANCE_SETTLE_MARGIN + FirstFrameCensus.ENTRANCE_HOLD_SECONDS
	)
	assert_true(FirstFrameCensus._track_done(valid_entrance, FirstFrameCensus.SPAN + 1))
	var over_limit: Dictionary = {
		"entrance": {"seconds": 0.3, "why": "超限"},
		"elapsed": 0.05,
	}
	assert_true(
		FirstFrameCensus._track_done(over_limit, FirstFrameCensus.SPAN + 1), "超上限时长不额外放宽，当场判失败"
	)
	var non_positive: Dictionary = {
		"entrance": {"seconds": 0.0, "why": "非法零时长"},
		"elapsed": 0.05,
	}
	assert_true(FirstFrameCensus._track_done(non_positive, FirstFrameCensus.SPAN + 1), "非正时长不额外放宽")
	var frozen: Dictionary = {
		"entrance": {"seconds": 0.15, "why": "时间停走"},
		"elapsed": 0.0,
		"wall_born": 1000,
		"timed_out": false,
	}
	assert_false(
		FirstFrameCensus._track_done(
			frozen, FirstFrameCensus.SPAN + 1, 1000 + FirstFrameCensus.ENTRANCE_WALL_LIMIT_MSEC - 1
		),
		"未满墙钟上限前继续等"
	)
	var frozen_before: bool = frozen["timed_out"]
	assert_false(frozen_before)
	assert_true(
		FirstFrameCensus._track_done(
			frozen, FirstFrameCensus.SPAN + 1, 1000 + FirstFrameCensus.ENTRANCE_WALL_LIMIT_MSEC
		),
		"游戏时间停走满墙钟上限立即结束并标超时"
	)
	var frozen_after: bool = frozen["timed_out"]
	assert_true(frozen_after)


func test_deadline_and_hold_enforced_across_30_60_1000_fps() -> void:
	var holder: Control = Control.new()
	add_child_autofree(holder)
	holder.position = Vector2(0.0, AXIS - 10.0)
	holder.size = Vector2(10.0, 10.0)
	var good: Dictionary = {"axis": holder, "seconds": 0.15, "why": "A2 城市 05"}
	var min_hold: float = (
		0.15 + FirstFrameCensus.ENTRANCE_SETTLE_MARGIN + FirstFrameCensus.ENTRANCE_HOLD_SECONDS
	)
	for fps: int in [30, 60, 1000]:
		var valid: Dictionary = _simulate_track(0.15, fps, FirstFrameCensus.SPAN + 1, min_hold)
		var valid_rects: Array[Rect2] = valid["rects"]
		var valid_times: Array[float] = valid["times"]
		assert_true(
			FirstFrameCensus.entrance_ok(good, valid_rects, valid_times),
			"%d fps 下 0.15s 正常入场应放行" % fps
		)
		var overtime: Dictionary = _simulate_track(0.30, fps, FirstFrameCensus.SPAN + 1, min_hold)
		var over_rects: Array[Rect2] = overtime["rects"]
		var over_times: Array[float] = overtime["times"]
		assert_false(
			FirstFrameCensus.entrance_ok(good, over_rects, over_times),
			"%d fps 下登记 0.15s 实播 0.30s 必须在时限处抓出" % fps
		)
	# 1000 fps 下极慢漂移（逐帧变化低于 0.01 像素）：跨 50 ms 保持窗累积超容差，不能漏放。
	var slow_drift: Dictionary = _simulate_track(50.0, 1000, FirstFrameCensus.SPAN + 1, min_hold)
	var slow_rects: Array[Rect2] = slow_drift["rects"]
	var slow_times: Array[float] = slow_drift["times"]
	assert_false(
		FirstFrameCensus.entrance_ok(good, slow_rects, slow_times), "1000 fps 下低速持续漂移必须被稳态保持窗抓出"
	)


func test_real_pipeline_catches_bounce_overtime_and_allows_valid_and_static_reuse() -> void:
	# 1) 真实 Control + Tween：正常 0.15s 展开应通过。
	var valid_census: FirstFrameCensus = await _run_panel_tween(0.15, 0.15, false)
	assert_eq(valid_census.lines.size(), 0, "真实 0.15s 展开应无报错：%s" % [valid_census.lines])

	# 2) 真实 Control + Tween：登记 0.15s 实播 0.30s 必须报错（覆盖 30/60/高帧率）。
	var overtime_census: FirstFrameCensus = await _run_panel_tween(0.15, 0.30, false)
	assert_eq(overtime_census.lines.size(), 1, "登记 0.15s 实播 0.30s 必须抓出")

	# 3) 展开 0.1→1.0 再退回 0.1（首尾矩形完全相等）：不能被首尾相等短路漏放。
	var bounce_census: FirstFrameCensus = await _run_panel_tween(0.15, 0.15, true)
	assert_eq(bounce_census.lines.size(), 1, "展开后退回起点（首尾相等）必须抓出")

	# 4) 消失分支同样不能被首尾相等短路漏放。
	var disappear_census: FirstFrameCensus = await _run_disappear_bounce()
	assert_eq(disappear_census.lines.size(), 1, "存活数帧后退回起点再消失必须抓出")
	assert_true(disappear_census.lines[0].contains("存活"), "消失分支应注明存活帧数")

	# 5) 复用静态控件虽带 entrance_tween 但全程静止：不得误报。
	var static_census: FirstFrameCensus = await _run_static_reuse()
	assert_eq(static_census.lines.size(), 0, "全程静止的复用控件不得误报：%s" % [static_census.lines])

	# 6) 登记超上限（0.30s）走完整 _track → _compare 必须抓出。
	var over_limit_census: FirstFrameCensus = await _run_panel_tween(0.30, 0.15, false)
	assert_eq(over_limit_census.lines.size(), 1, "登记 0.30s 超上限走完整链路必须抓出")


func test_frozen_time_scale_reports_explicit_wall_timeout() -> void:
	var host: Control = Control.new()
	add_child_autofree(host)
	var census: FirstFrameCensus = _make_census(host)
	var panel: Control = _make_panel(0.15, 0.1)
	host.add_child(panel)
	var saved_scale: float = Engine.time_scale
	Engine.time_scale = 0.0
	for _i: int in FirstFrameCensus.SPAN + 1:
		await get_tree().process_frame
	assert_true(census._has_pending_entrance(), "游戏时间停走且未满墙钟上限前仍处于等待")
	var id: int = panel.get_instance_id()
	var record: Dictionary = census._live[id]
	record["wall_born"] = Time.get_ticks_msec() - FirstFrameCensus.ENTRANCE_WALL_LIMIT_MSEC - 10
	await get_tree().process_frame
	Engine.time_scale = saved_scale
	_detach_census(census)
	assert_false(census._has_pending_entrance(), "命中墙钟看门狗后结束等待，不死循环")
	assert_eq(census.lines.size(), 1, "墙钟超时必须明确报失败，不能静默放过")
	if not census.lines.is_empty():
		assert_true(census.lines[0].contains("墙钟超时"), "报错应写明墙钟超时：%s" % census.lines[0])


func _make_census(host: Control) -> FirstFrameCensus:
	var census: FirstFrameCensus = FirstFrameCensus.new()
	census.main = host
	census.tree = get_tree()
	census.test = self
	census._sample(true)
	census.tree.process_frame.connect(census._on_frame)
	return census


func _detach_census(census: FirstFrameCensus) -> void:
	if census.tree.process_frame.is_connected(census._on_frame):
		census.tree.process_frame.disconnect(census._on_frame)


func _make_panel(registered_seconds: float, initial_scale: float) -> Control:
	var panel: Control = Control.new()
	panel.name = "TestPanel"
	panel.position = PANEL_FINAL.position
	panel.size = PANEL_FINAL.size
	panel.pivot_offset = Vector2(PANEL_FINAL.size.x * 0.5, PANEL_FINAL.size.y)
	panel.scale = Vector2(1.0, initial_scale)
	panel.set_meta(
		FirstFrameCensus.ENTRANCE_META,
		{"axis": panel, "seconds": registered_seconds, "why": "单测入场补间"}
	)
	return panel


func _run_panel_tween(
	registered_seconds: float, actual_seconds: float, bounce_back: bool
) -> FirstFrameCensus:
	var host: Control = Control.new()
	add_child_autofree(host)
	var census: FirstFrameCensus = _make_census(host)
	var panel: Control = _make_panel(registered_seconds, 0.1)
	host.add_child(panel)
	# 先采第 0 帧起点（0.1），保证回退用例首尾矩形严格相等。
	await get_tree().process_frame
	var tween: Tween = panel.create_tween()
	if bounce_back:
		tween.tween_property(panel, "scale:y", 1.0, actual_seconds * 0.5)
		tween.tween_property(panel, "scale:y", 0.1, actual_seconds * 0.5)
	else:
		tween.tween_property(panel, "scale:y", 1.0, actual_seconds)
	var budget: GameTimeBudget = GameTimeBudget.new(1.5)
	while census._has_pending_entrance() and budget.left():
		await get_tree().process_frame
		budget.spend(get_tree().root)
	_detach_census(census)
	host.queue_free()
	return census


func _run_disappear_bounce() -> FirstFrameCensus:
	var host: Control = Control.new()
	add_child_autofree(host)
	var census: FirstFrameCensus = _make_census(host)
	var panel: Control = _make_panel(0.15, 0.1)
	host.add_child(panel)
	await get_tree().process_frame
	panel.scale = Vector2(1.0, 1.0)
	await get_tree().process_frame
	panel.scale = Vector2(1.0, 0.1)
	await get_tree().process_frame
	panel.visible = false
	await get_tree().process_frame
	_detach_census(census)
	host.queue_free()
	return census


func _run_static_reuse() -> FirstFrameCensus:
	var host: Control = Control.new()
	add_child_autofree(host)
	var census: FirstFrameCensus = _make_census(host)
	var panel: Control = _make_panel(0.15, 1.0)
	host.add_child(panel)
	var budget: GameTimeBudget = GameTimeBudget.new(1.0)
	while (census._has_pending_entrance() or census._checked == 0) and budget.left():
		await get_tree().process_frame
		budget.spend(get_tree().root)
	_detach_census(census)
	host.queue_free()
	return census


func _simulate_track(
	actual_seconds: float, fps: int, min_samples: int, min_elapsed: float
) -> Dictionary:
	var dt: float = 1.0 / float(fps)
	var rects: Array[Rect2] = []
	var times: Array[float] = []
	var index: int = 0
	while true:
		var t: float = float(index) * dt
		var progress: float = clampf(t / actual_seconds, 0.0, 1.0)
		var scale: float = lerpf(0.1, 1.0, progress)
		var height: float = PANEL_FINAL.size.y * scale
		var top: float = AXIS - height
		rects.append(Rect2(PANEL_FINAL.position.x, top, PANEL_FINAL.size.x, height))
		times.append(t)
		index += 1
		if (
			rects.size() >= min_samples
			and t + FirstFrameCensus.ENTRANCE_TIME_EPSILON >= min_elapsed
		):
			break
	return {"rects": rects, "times": times}


## 首帧 first，之后 12 帧都是终值（SPAN 帧内稳定）。
func _series(first: Rect2, final: Rect2) -> Array[Rect2]:
	var rects: Array[Rect2] = [first]
	for frame: int in FirstFrameCensus.SPAN:
		rects.append(final)
	return rects
