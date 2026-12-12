# 需求：REQ-M02-TEXT   验收：ACC-M02-TEXT
# RC-104（DEC-ORIGINAL-TEXT-FIX）：SNR0 委托进度追问选“是”走放弃分支，原版中文有 15 句把问句译反（线 2 按 E9 分支核过全部候选）；
# 简繁显示层改回“要放弃吗”原意，繁体原版文本层保留原文。真实内容包只断言含“放弃”，不复制原文。
extends GutTest

const PROMPTS: Array[StringName] = [
	&"dos-zh:SNR0.MES:byte:000004C3",
	&"dos-zh:SNR0.MES:byte:0000051B",
	&"dos-zh:SNR0.MES:byte:000005FC",
	&"dos-zh:SNR0.MES:byte:00000699",
	&"dos-zh:SNR0.MES:byte:000007B8",
	&"dos-zh:SNR0.MES:byte:000016EC",
	&"dos-zh:SNR0.MES:byte:000018C0",
	&"dos-zh:SNR0.MES:byte:00001A7C",
	&"dos-zh:SNR0.MES:byte:00001E2A",
	&"dos-zh:SNR0.MES:byte:00001E5C",
	&"dos-zh:SNR0.MES:byte:00001E8E",
	&"dos-zh:SNR0.MES:byte:00001EC0",
	&"dos-zh:SNR0.MES:byte:00001EF0",
	&"dos-zh:SNR0.MES:byte:00001F22",
	&"dos-zh:SNR0.MES:byte:00001F52",
]


func test_progress_prompts_ask_whether_to_abandon_in_both_locales() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		pending("本机真实内容包未配置；不能用合成原文代替实际目录")
		return
	var text: TextService = TextService.load_from(directory.path_join("text"))
	for locale: StringName in [&"zh_Hans", &"zh_Hant"]:
		text.set_locale(locale)
		Diagnostics.clear()
		var word: String = "放弃" if locale == &"zh_Hans" else "放棄"
		for id: StringName in PROMPTS:
			var shown: String = text.plain(TextRef.of(id, [30, 5]))
			assert_true(shown.contains(word), "%s %s：%s" % [locale, id, shown])
			assert_false(shown.contains("拒绝") or shown.contains("拒絕"), shown)
		assert_eq(Diagnostics.history().size(), 0, str(Diagnostics.history()))
