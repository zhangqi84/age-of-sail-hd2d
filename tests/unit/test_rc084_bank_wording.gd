# 需求：REQ-M02-TEXT   验收：ACC-X-CONTENT
# RC-084（DEC-MODERNIZE，用户 2026-11-15 定“改文字”）：银行存款、欠款为零时的两句提示改成说明现状，简繁同改，规则不动。
extends GutTest

const MESSAGE: String = "dos-zh:MESSAGE.DAT:byte:"


func test_zero_deposit_and_debt_lines_describe_current_state() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		pending("本机真实内容包未配置；不能用合成原文代替实际目录")
		return
	var text: TextService = TextService.load_from(directory.path_join("text"))
	var expected: Dictionary = {
		&"zh_Hans": {"0000127C": "您在本行没有存款。", "000013B8": "您现在没有欠款。"},
		&"zh_Hant": {"0000127C": "您在本行沒有存款․", "000013B8": "您現在沒有欠款․"},
	}
	for locale: StringName in expected:
		text.set_locale(locale)
		var lines: Dictionary = expected[locale]
		for offset: String in lines:
			var line: String = text.plain(TextRef.of(StringName(MESSAGE + offset)))
			var want: String = str(lines[offset])
			assert_eq(line, want, "%s/%s" % [locale, offset])
