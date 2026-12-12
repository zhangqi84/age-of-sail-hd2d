# 验收：无（显示同步探针统计器自检）
extends GutTest

const Probe = preload("res://prototypes/hd2d_spike/display_sync_probe.gd")


func _frames(value: float, count: int = 600) -> Array[float]:
	var result: Array[float] = []
	result.resize(count)
	result.fill(value)
	return result


func test_refresh_lock_and_half_rate_are_flagged() -> void:
	assert_true(_limited(_frames(16.6667), 60.0, true))
	assert_true(_limited(_frames(33.3333), 60.0, true))
	assert_true(_limited(_frames(8.3333), 120.0, true))


func test_partial_lock_is_detected_even_when_median_is_fast() -> void:
	var values: Array[float] = _frames(3.8, 1200)
	values.append_array(_frames(16.6667, 90))
	assert_true(_limited(values, 60.0, true))


func test_fast_frames_and_single_stall_are_not_lock_proof() -> void:
	var values: Array[float] = _frames(3.8)
	values.append(16.6667)
	assert_true(_limited(values, 60.0, false))
	assert_true(_limited(_frames(22.0), 60.0, false))


func test_missing_refresh_or_short_sample_is_unknown() -> void:
	assert_true(_limited(_frames(16.6667), -1.0, null))
	assert_true(_limited(_frames(16.6667, 2), 60.0, null))


func test_analysis_does_not_reorder_or_change_raw_frames() -> void:
	var values: Array[float] = [4.0, 2.0, 3.0]
	var expected: Array[float] = values.duplicate()
	Probe.analyze(values, 60.0)
	assert_eq(values, expected)


func _limited(values: Array[float], refresh: float, expected: Variant) -> bool:
	var result: Dictionary = Probe.analyze(values, refresh)
	return result["display_sync_limited"] == expected
