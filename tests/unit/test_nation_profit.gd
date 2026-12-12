# 需求：REQ-M08-NATION   验收：ACC-M08-NATION
extends GutTest


## ACC-M08-NATION-C25
func test_region_gate_weight_and_unsigned_word_sum() -> void:
	assert_true(ResourceLoader.exists("res://core/rules/world/nation_profit.gd"))
	if not ResourceLoader.exists("res://core/rules/world/nation_profit.gd"):
		return
	var rules: GDScript = load("res://core/rules/world/nation_profit.gd")
	var industry: Array[int] = [0, 300, 300, 300, 300, 299, 300, 300]
	var economy: Array[int] = [400, 300, 300, 200, 300, 900, 900, 900]
	var result: int = rules.call("subtotal", industry, economy)
	assert_eq(result, 500, "远东虽达门，但印度失败阻断连续链；欧洲不设工业门")
	industry[2] = 0
	industry[4] = 0
	result = rules.call("subtotal", industry, economy)
	assert_eq(result, 200, "东非必须经西非或中东")
	industry.fill(65535)
	economy.fill(65535)
	result = rules.call("subtotal", industry, economy)
	assert_eq(result, 49146, "区域商无符号且国家每次相加低16，随后存储投影为signed16")
