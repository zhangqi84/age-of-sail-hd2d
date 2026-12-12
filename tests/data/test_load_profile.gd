# 验收：无（可选加载性能计时器自检）
# #75：分段计时仅在显式诊断开关下记录，不改变内容版本或完整性校验。
extends GutTest


func test_load_profile_is_opt_in_and_keeps_fingerprint() -> void:
	var directory: String = SyntheticData.write_package()
	Diagnostics.clear()
	var normal: GameData = GameData.load_from(directory)
	assert_not_null(normal)
	assert_eq(Diagnostics.history().size(), 0)
	var traced: GameData = GameData.load_from(directory, [], WallClockLoadProfile.new())
	assert_not_null(traced)
	assert_eq(traced.data_version(), normal.data_version())
	var samples: Array[Dictionary] = []
	for item: Dictionary in Diagnostics.history():
		if item.code == &"data.load_profile":
			samples.append(item.data)
	assert_eq(samples.size(), 1)
	if samples.is_empty():
		return
	var sample: Dictionary = samples[0]
	var total: int = sample.total_us
	assert_gt(total, 0)
	var stages: Dictionary = sample.stages_us
	assert_true(stages.has("hash"))
	assert_true(stages.has("initial_validation"))
