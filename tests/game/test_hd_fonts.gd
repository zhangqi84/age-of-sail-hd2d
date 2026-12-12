# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# HD-2D 界面字库（ui-hd2d.md §3）：简繁各有 Medium/Bold，覆盖游戏文字，缺字回退系统字体。
extends GutTest


func test_hd_fonts_resolve_per_locale_and_weight() -> void:
	var resolver: FontResolver = FontResolver.new()
	for locale: StringName in [&"zh_Hans", &"zh_Hant"]:
		for bold: bool in [false, true]:
			var font: Font = resolver.resolve_hd(locale, bold)
			assert_not_null(font, "%s %s" % [locale, bold])
			assert_true(font.has_char("航".unicode_at(0)))
			assert_eq(font.fallbacks.size(), 1, "缺字回退系统字体")
	var hans: Font = resolver.resolve_hd(&"zh_Hans")
	var hant: Font = resolver.resolve_hd(&"zh_Hant")
	assert_ne(hans.resource_path, hant.resource_path, "简体用 SC、繁体用 TC")
	assert_true(hant.has_char("時".unicode_at(0)))
	assert_true(hans.has_char("Ⅱ".unicode_at(0)), "繁体游戏名用罗马数字 Ⅱ")
