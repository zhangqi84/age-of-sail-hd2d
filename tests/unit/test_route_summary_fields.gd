# 验收：无（推进器回归：l2-full1 六条 route_* 摘要散列不符——unknown_prompts 无条件加进摘要，主导 12-08）
# 航行版摘要带 unknown_prompts；非航行版 route_* 摘要不带，保持冻结的 expect.digest 不变。
extends GutTest


func test_non_voyage_summary_has_no_unknown_prompts() -> void:
	var result: Dictionary = {"problems": []}
	RouteDriver.add_voyage_fields(result, false, {"confirm:ui:x": 1})
	assert_false(result.has("unknown_prompts"))
	assert_eq(result.size(), 1, "非航行版不加任何键")


func test_voyage_summary_has_unknown_prompts() -> void:
	var result: Dictionary = {"problems": []}
	RouteDriver.add_voyage_fields(result, true, {})
	assert_true(result.has("unknown_prompts"))
	var empty: Dictionary = result["unknown_prompts"]
	assert_true(empty.is_empty())
	var prompts: Dictionary = {"confirm:ui:x": 2}
	RouteDriver.add_voyage_fields(result, true, prompts)
	var kept: Dictionary = result["unknown_prompts"]
	assert_true(kept == prompts)
