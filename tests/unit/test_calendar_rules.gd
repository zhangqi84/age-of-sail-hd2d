# 需求：REQ-M04-CLOCK   验收：ACC-M04-CLOCK、ACC-M04-COST
extends GutTest


## ACC-M04-CLOCK-C08
func test_research_calendar_all_636_months() -> void:
	var path: String = "res://core/rules/time/calendar_rules.gd"
	assert_true(ResourceLoader.exists(path), "时间规则尚未实现")
	if not ResourceLoader.exists(path):
		return
	var rules: GDScript = load(path)
	var oracle: Dictionary = JSON.parse_string(
		PackFiles.read_text("res://tests/oracles/time/calendar.json")
	)
	for row: Dictionary in oracle["rows"]:
		var year: int = row.year_offset
		var month: int = row.month
		var days: int = row.days
		var identity: String = row.id
		var actual: int = rules.call("month_days", year, month)
		assert_eq(actual, days, identity)


## ACC-M04-CLOCK-C09、ACC-M04-COST-C08
func test_boundaries_and_costs_preserve_original_clock() -> void:
	var rules: GDScript = load("res://core/rules/time/calendar_rules.gd")
	assert_true(rules.has_method("add_ticks"), "缺少跨日期推进")
	if not rules.has_method("add_ticks"):
		return
	var cal: Calendar = Calendar.new()
	cal.month = 11
	cal.day = 30
	cal.tick = 71
	var boundaries: Array = rules.call("add_ticks", cal, 2)
	assert_eq(cal.to_dict(), {"year_offset": 1, "month": 0, "day": 0, "tick": 1})
	assert_eq(boundaries.size(), 3)
	var rng: GameRng = GameRng.create_main(1)
	rng.set_trace(true)
	var closed: int = rules.call("cost_of", 0, rng, 0, false)
	assert_eq(closed, 0)
	assert_eq(rng.trace().size(), 0)
	var open_cost: int = rules.call("cost_of", 0, rng, 0, true)
	assert_eq(open_cost, 4)  # 独立LCG种子1首样本16838，R3=2。
	assert_eq(rng.trace().size(), 1)
	var rest: int = rules.call("cost_of", 1, rng, 35, true)
	assert_eq(rest, 37)
	assert_eq(rng.trace().size(), 1)
