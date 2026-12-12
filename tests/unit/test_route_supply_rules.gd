# 验收：无（推进器回归：饿死防线决策，主导 12-08；l2-jia11 catalina 第 36 步三次在海上饿到船员 0）
# must_resupply：剩余可航天数 ≤ 到最近可补给港的规划天数 × 5/3 ＋ RESUPPLY_MARGIN 就改道补给。
# 5/3 来自 l2-jia10、l2-jia11 共 144 段直达航段的实际/规划天数比 P95 1.64。
# 口径（主导 12-08 收窄）：防线只用于拦截途中追目标与港外等目标（_intercept_action）；普通航段恢复 jia11 原做法，
# 剩余可航天数 <= RESUPPLY_MARGIN + 3 才查补给（l2-sail9 al 第 28 步、otto 第 16 步因 5/3 余量过早改道而分叉）。
extends GutTest


func test_plenty_of_days_keeps_going() -> void:
	# 最近港 300 格、航速 15：规划 20 天，×5/3 取 34，再加余量 2 → 36。
	assert_false(RouteVoyage.must_resupply(48, 300, 15), "可航 48 天，够")
	assert_false(RouteVoyage.must_resupply(37, 300, 15), "37 天仍在线上")


func test_divert_at_slack_line() -> void:
	assert_true(RouteVoyage.must_resupply(36, 300, 15), "恰在防线上：改道")
	assert_true(RouteVoyage.must_resupply(20, 300, 15), "只够规划天数、没留余量：改道")


func test_in_port_and_bad_pace() -> void:
	assert_true(RouteVoyage.must_resupply(2, 0, 15), "就在港边也留 RESUPPLY_MARGIN 天")
	assert_false(RouteVoyage.must_resupply(3, 0, 15), "就在港边，3 天够")
	assert_true(RouteVoyage.must_resupply(5, 10, 0), "航速 0 按 1 算，不除零")


func test_normal_leg_checks_only_at_five_days() -> void:
	assert_false(RouteVoyage.leg_needs_check(21), "al 第 28 步：普通航段剩 21 天不改道")
	assert_false(RouteVoyage.leg_needs_check(6), "剩 6 天仍不查")
	assert_true(RouteVoyage.leg_needs_check(5), "剩 RESUPPLY_MARGIN + 3 天才查")
	assert_true(RouteVoyage.leg_needs_check(0))
