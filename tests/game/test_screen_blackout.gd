# 验收：无（A3 ⑥ 王宫拦截淡出演出：原版延时计数换现代停顿、整屏遮盖层级、无头不演）
extends GutTest


func test_hold_seconds_keeps_original_ratio_and_caps() -> void:
	assert_almost_eq(
		ScreenBlackout.hold_seconds(HostileEntryRules.PALACE_CAPTURE_DELAY), 0.6, 0.001
	)
	assert_almost_eq(ScreenBlackout.hold_seconds(HostileEntryRules.PALACE_ESCAPE_DELAY), 0.8, 0.001)
	assert_eq(ScreenBlackout.hold_seconds(-5), 0.0)
	assert_eq(ScreenBlackout.hold_seconds(100000), ScreenBlackout.MAX_HOLD)


func test_curtain_covers_dialogue_and_portraits() -> void:
	var blackout: ScreenBlackout = ScreenBlackout.new()
	add_child_autofree(blackout)
	# 设施画面 10、对白框 11、立绘 12 都要盖住；低于战斗转场。
	assert_gt(blackout.layer, 12)
	assert_lt(blackout.layer, SceneCrossfade.LAYER)
	assert_eq(blackout.curtain.color, Color.BLACK)
	assert_eq(blackout.curtain.modulate.a, 0.0)
	assert_eq(blackout.curtain.mouse_filter, Control.MOUSE_FILTER_STOP)


func test_run_fades_in_and_back_out() -> void:
	var blackout: ScreenBlackout = ScreenBlackout.new()
	add_child_autofree(blackout)
	await blackout.run(0.05, 0.05)
	assert_almost_eq(blackout.curtain.modulate.a, 0.0, 0.001)


func test_play_skips_without_speed_or_in_headless() -> void:
	var host: Node = Node.new()
	add_child_autofree(host)
	var started: int = Time.get_ticks_msec()
	await ScreenBlackout.play(host, HostileEntryRules.PALACE_ESCAPE_DELAY, 0.0)
	assert_eq(host.get_child_count(), 0)
	if DisplayServer.get_name() == "headless":
		await ScreenBlackout.play(host, HostileEntryRules.PALACE_ESCAPE_DELAY)
		assert_eq(host.get_child_count(), 0)
	assert_lt(Time.get_ticks_msec() - started, 500)
