# 需求：REQ-M08-EXPLORE   验收：ACC-M08-EXPLORE
# #319：学费公式的低16位截断与60000上限。
extends GutTest


## ACC-M08-EXPLORE-C32
func test_price_keeps_low_word_before_cap() -> void:
	assert_eq(TeachingRules.price(100), 43800)
	assert_eq(TeachingRules.price(50), 60000)
	assert_eq(TeachingRules.price(0), 60000)
	# (2500+200)*100=270000，低16位7856，低于上限。
	assert_eq(TeachingRules.price(7), 7856)
	assert_eq(TeachingRules.price(255), 29600)


## ACC-M08-EXPLORE-C32
func test_with_skill_orders_by_original_bits() -> void:
	var skills: Array[String] = ["survey", "negotiation"]
	assert_eq(
		TeachingRules.with_skill(skills, "gunnery"),
		["negotiation", "gunnery", "survey"] as Array[String]
	)
