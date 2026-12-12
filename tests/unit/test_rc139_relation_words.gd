# 验收：无（RC-139 文案，用户 2026-11-15 定主公情报关系数值前加状态词）
# 状态词“敌对 n／中立 n／友好 n”，n 为关系值本身（11-16 改），简繁都有。
extends GutTest


func test_relation_words_in_both_locales() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		pending("本机真实内容包未配置；不能用合成原文代替实际目录")
		return
	var text: TextService = TextService.load_from(directory.path_join("text"))
	text._load_directory("res://content/text/ui", true)
	var expected: Dictionary = {
		&"zh_Hans": ["敌对", "友好", "中立"],
		&"zh_Hant": ["敵對", "友好", "中立"],
	}
	for locale: StringName in expected:
		text.set_locale(locale)
		Diagnostics.clear()
		var words: Array = expected[locale]
		var hostile: String = text.plain(TextRef.ui("info.relation_hostile", [20]))
		var friendly: String = text.plain(TextRef.ui("info.relation_friendly", [35]))
		var neutral: String = text.plain(TextRef.ui("info.relation_neutral_value", [90]))
		assert_true(hostile.begins_with(str(words[0])) and hostile.ends_with("20"), hostile)
		assert_true(friendly.begins_with(str(words[1])) and friendly.ends_with("35"), friendly)
		assert_true(neutral.begins_with(str(words[2])) and neutral.ends_with("90"), neutral)
		assert_eq(Diagnostics.history().size(), 0, str(Diagnostics.history()))
