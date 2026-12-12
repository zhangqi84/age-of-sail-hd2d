# 需求：REQ-M06-TRADE、REQ-M08-WEATHER   验收：ACC-M06-TRADE、ACC-M08-WEATHER、ACC-X-RNG-BOUND
extends GutTest


## ACC-M06-TRADE-C10
func test_category_dispatch_and_original_id_effects() -> void:
	var expected: Array[StringName] = [
		&"refuse",
		&"refuse",
		&"refuse",
		&"refuse",
		&"refuse",
		&"refuse",
		&"refuse",
		&"measure",
		&"aid",
		&"emergency",
		&"refuse",
		&"refuse",
		&"map",
		&"refuse",
		&"refuse",
		&"refuse"
	]
	for category: int in expected.size():
		assert_eq(ItemUseRules.action(category), expected[category])
	assert_eq(ItemUseRules.effect(&"original:item:23"), &"watch")
	assert_eq(ItemUseRules.effect(&"original:item:24"), &"far_see")
	assert_eq(ItemUseRules.effect(&"original:item:25"), &"cat")
	for ordinal: int in [26, 27, 28]:
		assert_eq(ItemUseRules.effect(StringName("original:item:%d" % ordinal)), &"far_see")
	assert_eq(ItemUseRules.effect(&"original:item:41"), &"rat_poison")
	assert_eq(ItemUseRules.effect(&"original:item:42"), &"balm")
	assert_eq(ItemUseRules.effect(&"original:item:43"), &"lime_juice")
	assert_eq(ItemUseRules.effect(&"addon:item:42"), &"refuse")
	assert_eq(ItemUseRules.effect(&"original:item:35"), &"refuse")


## ACC-M06-TRADE-C11
## ACC-M07-SUMMARY-C12
func test_watch_and_grade_use_chinese_integer_formulas() -> void:
	var ticks: Array[int] = [0, 1, 2, 3, 71]
	var expected: Array[Vector2i] = [
		Vector2i(0, 0), Vector2i(0, 20), Vector2i(0, 40), Vector2i(1, 0), Vector2i(23, 40)
	]
	for index: int in ticks.size():
		assert_eq(ItemUseRules.watch_time(ticks[index]), expected[index])
	assert_eq(ItemUseRules.grade(0, 5), 0)
	assert_eq(ItemUseRules.grade(3, 34), 4)
	assert_eq(ItemUseRules.grade(0, 35), 4)
	assert_eq(ItemUseRules.grade(6, 10), 0)
	assert_eq(ItemUseRules.grade(6, 40), 3)
	assert_eq(ItemUseRules.grade(6, 41), 4)
	assert_eq(ItemUseRules.grade(4, 99), -1)


## ACC-M06-TRADE-C10
## 无效果物品的拒绝语：类别 7–13 前缀 B155“这东西”、类别 4 前缀 B14F“盾”，均为原字节转录，不再是占位。
func test_refusal_prefixes_are_original_text() -> void:
	var text: TextService = TextService.load_from("res://content/text")
	text.set_locale(&"zh_Hans")
	assert_eq(text.plain(TextRef.ui("item.prefix_object")), "这东西")
	assert_eq(text.plain(TextRef.ui("item.prefix_shield")), "盾")
	text.set_locale(&"zh_Hant")
	assert_eq(text.plain(TextRef.ui("item.prefix_object")), "這東西")
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		return
	var real: TextService = TextService.load_from(directory.path_join("text"))
	real._load_directory("res://content/text/ui", true)
	real.set_locale(&"zh_Hans")
	assert_eq(real.plain(ItemUseRules.refusal(10)), "这东西在这儿用不了。")
	assert_eq(real.plain(ItemUseRules.refusal(4)), "盾在这儿用不了。")


## 类别 4、5 名称：0x3D6D1“盾牌”、0x3D6D6“防御武器”按原字节转录，不再显示“类别 N（非原版文案）”。
func test_shield_categories_use_original_names() -> void:
	var text: TextService = TextService.load_from("res://content/text")
	text.set_locale(&"zh_Hans")
	assert_eq(text.plain(ItemUseRules.category_text(4)), "盾牌")
	assert_eq(text.plain(ItemUseRules.category_text(5)), "防御武器")
	text.set_locale(&"zh_Hant")
	assert_eq(text.plain(ItemUseRules.category_text(5)), "防禦武器")
	var unknown: TextRef = ItemUseRules.category_text(14)
	assert_eq(unknown.id, &"ui:item.category_unverified")
