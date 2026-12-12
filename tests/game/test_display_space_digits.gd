# 验收：无（线 3 2026-11-19 数字与汉字间加空格的显示规则，DisplayFormat.space_digits；目前只用于航海日志）
extends GutTest

const NBSP: String = DisplayFormat.NO_BREAK_SPACE


func _spaced(text: String) -> String:
	return DisplayFormat.space_digits(text).replace(NBSP, " ")


func test_digits_next_to_han_get_a_space() -> void:
	assert_eq(_spaced("我船队带着30天的物资"), "我船队带着 30 天的物资")
	assert_eq(_spaced("单价为金币1,240枚"), "单价为金币 1,240 枚")
	assert_eq(_spaced("第3名"), "第 3 名")
	assert_eq(_spaced("航行2.5天"), "航行 2.5 天")


func test_inserted_space_is_no_break() -> void:
	assert_eq(DisplayFormat.space_digits("30天"), "30" + NBSP + "天")


func test_no_space_next_to_punctuation_or_latin() -> void:
	assert_eq(_spaced("购入量为120。"), "购入量为 120。")
	assert_eq(_spaced("1,240，购入"), "1,240，购入")
	assert_eq(_spaced("（30）"), "（30）")
	assert_eq(_spaced("“30”"), "“30”")
	assert_eq(_spaced("Lv3"), "Lv3")


func test_sign_and_percent_stay_with_number() -> void:
	assert_eq(_spaced("提高30%"), "提高 30%")
	assert_eq(_spaced("士气+5点"), "士气 +5 点")
	assert_eq(_spaced("30%"), "30%")


func test_existing_space_and_fullwidth_digits() -> void:
	assert_eq(_spaced("最多 7 个字"), "最多 7 个字")
	assert_eq(_spaced("带着３０天"), "带着 30 天")


func test_word_joiner_before_unit_is_replaced() -> void:
	var joined: String = "30" + DisplayFormat.WORD_JOINER + "天"
	assert_eq(DisplayFormat.space_digits(joined), "30" + NBSP + "天")
