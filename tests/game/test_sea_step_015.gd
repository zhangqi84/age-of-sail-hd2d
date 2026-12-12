# 验收：无（用户 2026-11-06：海上每 tick 0.15 秒，原 0.8；11-08 拉长到 0.2 秒；DEC-MOVE-CONTINUOUS 附则 2）
# 只改现实节奏：默认动画速度 0.2 秒，2× 减半，4× 正好到下限，关动画为 0；tick 之间的停顿不让航迹闪，
# 每 tick 的几个事件 HUD 只刷新一次。
extends GutTest


func test_step_seconds_by_animation_speed() -> void:
	assert_almost_eq(SeaViewBase.step_seconds(1.0), 0.2, 1e-6, "默认动画速度")
	assert_almost_eq(SeaViewBase.step_seconds(2.0), 0.1, 1e-6)
	assert_almost_eq(SeaViewBase.step_seconds(4.0), SeaViewBase.STEP_MIN_SECONDS, 1e-6, "4× 到下限")
	assert_eq(SeaViewBase.step_seconds(0.0), 0.0, "关动画不走补间")


func test_sea_view_uses_the_shared_pace() -> void:
	var hd: Hd2dSeaView = Hd2dSeaView.new()
	assert_almost_eq(hd.step_duration(), SeaViewBase.STEP_SECONDS, 1e-6)
	hd.free()


## tick 之间一两帧没有补间：航迹速度比几乎不掉，浪不闪；真停下来才退到 0。
func test_wake_survives_tick_gap_and_fades_when_stopped() -> void:
	var pace: Hd2dSeaStepPace = Hd2dSeaStepPace.new()
	var frame: float = 1.0 / 60.0
	for step: int in 30:
		pace.ease_wake(frame, true)
	assert_eq(pace.wake, 1.0, "走起来到 1")
	pace.ease_wake(frame, false)
	pace.ease_wake(frame, false)
	assert_gt(pace.wake, 0.8, "tick 之间两帧不算停")
	assert_true(pace.ease_wake(frame, true), "速度比变了要交给海面")
	for step: int in 30:
		pace.ease_wake(frame, false)
	assert_eq(pace.wake, 0.0, "停下来退到 0")
	assert_false(pace.ease_wake(frame, false), "没变不用再设")


func test_tick_events_are_the_ones_voyage_sends_every_tick() -> void:
	for kind: StringName in [&"time.tick", &"voyage.moved", &"world.sea_view"]:
		assert_true(kind in GameHud.TICK_EVENTS, String(kind))
	assert_false(&"world.fame_changed" in GameHud.TICK_EVENTS, "其他事件照旧立刻刷新")
