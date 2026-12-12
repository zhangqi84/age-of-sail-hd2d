# 验收：无（推进器回归：剧情海战整备推迟与港内整备的决策表，主导 12-08 定；l2-jia10 catalina 第 36 步满员远追耗尽现金）
# defer_prep：步首是否推迟整备。读回的是整备档就沿用已整备，不推迟；否则估算航程 > 满员可达格数才推迟。
# prep_now：推迟后在港内是否整备。只在估算航程 ≤ 满员可达格数（或目标正追主角）时整备；
# 不再因“最后一次靠港”远也整备（那会满员远追，第 36 步 15 号港距离 282、可达约 105 时整备，之后花掉约 31000）。
extends GutTest


func test_defer_only_when_target_beyond_full_crew_reach() -> void:
	assert_true(RouteVoyage.defer_prep(1152, 119, false), "catalina 第 36 步：远超可达，推迟")
	assert_false(RouteVoyage.defer_prep(119, 119, false), "恰好可达：照旧步首整备")
	assert_false(RouteVoyage.defer_prep(80, 300, false), "可达：照旧步首整备")
	assert_false(RouteVoyage.defer_prep(-1, 0, false), "目标不在海上：不推迟")
	assert_false(RouteVoyage.defer_prep(RouteVoyage.PURSUING, 0, false), "目标正追主角：不推迟")


func test_prep_save_keeps_prepared_state() -> void:
	assert_false(RouteVoyage.defer_prep(1339, 105, true), "读回整备档：不重算推迟（第 36 步第 3 次尝试曾被重新推迟并解雇）")


func test_prep_only_within_full_crew_reach() -> void:
	assert_true(RouteVoyage.prep_now(111, 300), "joao 第 60 步一类：近处整备")
	assert_true(RouteVoyage.prep_now(105, 105), "恰好可达：整备")
	assert_false(RouteVoyage.prep_now(282, 105), "可达之外：不整备，按骨干船员继续靠近")
	assert_false(RouteVoyage.prep_now(596, 119), "远处最后一次靠港也不整备")
	assert_false(RouteVoyage.prep_now(-1, 300), "目标不在海上：不整备")
	assert_true(RouteVoyage.prep_now(RouteVoyage.PURSUING, 0), "目标正追主角：整备")


func _loaded(saved_at: int, day: int, tick: int) -> SaveLoadResult:
	var result: SaveLoadResult = SaveLoadResult.new()
	result.data = SaveData.new()
	result.data.saved_at_unix = saved_at
	result.state = GameState.new()
	result.state.calendar = Calendar.new()
	result.state.calendar.day = day
	result.state.calendar.tick = tick
	return result


## 整备档标识＝存档时间（秒）＋完整游戏日历：同一游戏日不同时刻的两份档不相同，同一份档读两次相同。
func test_save_mark_tells_same_day_saves_apart() -> void:
	var step_start: String = RouteDriver._save_mark(_loaded(1000, 13, 25))
	var prepped: String = RouteDriver._save_mark(_loaded(1000, 13, 40))
	assert_ne(step_start, prepped, "同日不同时刻（同一秒存）也不误认")
	assert_eq(prepped, RouteDriver._save_mark(_loaded(1000, 13, 40)), "同一份档标识稳定")
	assert_eq(RouteDriver._save_mark(SaveLoadResult.failure(FAILED, &"x")), "", "读档失败没有标识")
