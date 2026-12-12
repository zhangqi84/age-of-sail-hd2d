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


## 首帧 first，之后 12 帧都是终值（SPAN 帧内稳定）。
func _series(first: Rect2, final: Rect2) -> Array[Rect2]:
	var rects: Array[Rect2] = [first]
	for frame: int in FirstFrameCensus.SPAN:
		rects.append(final)
	return rects
