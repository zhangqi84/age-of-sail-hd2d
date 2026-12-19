# 验收：无（RC-409 后续，线 7 过目意见：海战地形后台计算在等待超时放手后晚结束，不能碰地形实例）
# 后台计算改成静态、结果写进起任务时绑定的那个字典；超时放手后地形换新的结果槽，
# 晚结束的旧任务写不到已释放的实例，也盖不掉新一次的结果；参数引用留到任务回收（RC-090）。
extends GutTest


func after_each() -> void:
	Hd2dTaskWait.limit_ms = Hd2dTaskWait.LIMIT_MS
	await _wait_late_reaped()
	assert_eq(Hd2dTaskWait.late_count(), 0, "超时放手的任务都回收了")


## 后台模拟任务用 OS.delay_msec 按墙钟睡眠；快机器无头帧率不封顶，按墙钟上限逐帧等待回收。
func _wait_late_reaped(timeout_ms: int = 5000) -> void:
	var deadline: int = Time.get_ticks_msec() + timeout_ms
	while Hd2dTaskWait.late_count() > 0 and Time.get_ticks_msec() < deadline:
		await wait_process_frames(1)


static func _slow_write(out: Dictionary, sleep_ms: int) -> void:
	OS.delay_msec(sleep_ms)
	out.merge({"late": true})


func test_compute_is_static_and_writes_bound_slot() -> void:
	var out: Dictionary = {}
	var classes: PackedByteArray = []
	classes.resize(BattleMap.WIDTH * BattleMap.HEIGHT)
	BattleTerrainJob.compute(out, classes, null, null, Vector2i(2100, 358), 2.5, {})
	assert_true(out.has("palette"), "结果写进绑定的字典")
	assert_true(out.has("shared"))


func test_late_task_after_clear_cannot_touch_new_result() -> void:
	Hd2dTaskWait.limit_ms = 100
	var terrain: BattleTerrain = BattleTerrain.new()
	var old: Dictionary = terrain._result
	terrain._task = WorkerThreadPool.add_task(_slow_write.bind(old, 700))
	var started: int = Time.get_ticks_msec()
	terrain._clear()
	assert_lt(Time.get_ticks_msec() - started, 500, "到上限就放手")
	assert_push_error("HD2D_TASK_WAIT_TIMEOUT")
	assert_eq(terrain._task, -1)
	assert_false(is_same(terrain._result, old), "放手后换新的结果槽")
	terrain._result["fresh"] = 1
	await _wait_late_reaped()
	assert_true(old.has("late"), "旧任务写进它自己的槽")
	assert_eq(terrain._result, {"fresh": 1}, "新结果没被盖掉")
	terrain.free()
	assert_no_new_orphans()


func test_late_task_after_terrain_freed_is_harmless() -> void:
	Hd2dTaskWait.limit_ms = 100
	var terrain: BattleTerrain = BattleTerrain.new()
	add_child(terrain)
	terrain.set_process(false)
	var old: Dictionary = terrain._result
	terrain._task = WorkerThreadPool.add_task(_slow_write.bind(old, 700))
	remove_child(terrain)
	assert_push_error("HD2D_TASK_WAIT_TIMEOUT")
	terrain.free()
	await _wait_late_reaped()
	assert_true(old.has("late"), "地形释放后旧任务照常写完自己的槽")
	assert_no_new_orphans()
