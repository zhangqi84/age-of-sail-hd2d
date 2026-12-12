# 验收：无（推进器回归：遇暴风用香油，主导 12-08；l2-cat1/cat3 catalina 第 37 步、l2-cat3 第 49 步同伴船被暴风打沉）
# 只在暴风开始公告（352，发言人“另一口吻”时 353）后、暴风仍在（anomaly 1）时用；有香油用，没有记 storm_no_balm，
# 暴风已结束（360 后 anomaly 0）或换成无风、雾不用。catalina 第 37 步 10 瓶、第 49 步 3 瓶：
# 瓶数 = 该步历史航行天数 ÷ 10（香油最短保护 10 天）向上取整 + 1，天数取 l2-jia3（基本直达、无来回）的 88 天与 11 天。
extends GutTest


func test_storm_begin_only_on_352_353() -> void:
	assert_true(RouteVoyage.storm_begin(TextRef.ui("world.weather_begin", [352])))
	assert_true(RouteVoyage.storm_begin(TextRef.ui("world.weather_begin", [353])), "另一口吻")
	assert_false(RouteVoyage.storm_begin(TextRef.ui("world.weather_begin", [354])), "无风")
	assert_false(RouteVoyage.storm_begin(TextRef.ui("world.weather_begin", [356])), "浓雾")
	assert_false(RouteVoyage.storm_begin(TextRef.ui("world.weather_end", [360])), "暴风结束")
	assert_false(RouteVoyage.storm_begin(TextRef.ui("world.weather_warning", [340])), "预兆不算")
	assert_false(RouteVoyage.storm_begin(null))


func test_use_balm_when_storm_and_bottles() -> void:
	assert_eq(RouteVoyage.balm_decision(1, 3), &"use")
	assert_eq(RouteVoyage.balm_decision(1, 1), &"use")


func test_no_balm_logs_none() -> void:
	assert_eq(RouteVoyage.balm_decision(1, 0), &"none")


func test_storm_over_does_nothing() -> void:
	assert_eq(RouteVoyage.balm_decision(0, 3), &"", "暴风已结束不白耗")
	assert_eq(RouteVoyage.balm_decision(2, 3), &"", "无风不用")
	assert_eq(RouteVoyage.balm_decision(0, 0), &"", "没暴风也不记 storm_no_balm")
