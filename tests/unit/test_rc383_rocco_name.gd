# 需求：REQ-M02-TEXT   验收：ACC-M02-TEXT
# RC-383（DEC-ORIGINAL-TEXT-FIX 补充，用户 2026-11-24）：SNR1 310B 若昂对洛克说话，原版中文误写成管家“麦克”；
# 简繁显示层改叫洛克，繁体原版文本层保留原文。
extends GutTest

const LINE: StringName = &"dos-zh:SNR1.MES:byte:0000310B"
const SHOWN: Dictionary[StringName, String] = {&"zh_Hans": "噢，洛克，什么事？", &"zh_Hant": "噢，洛克，什麼事？"}


func test_joao_calls_rocco_by_name_in_both_locales() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		pending("本机真实内容包未配置；不能用合成原文代替实际目录")
		return
	var text: TextService = TextService.load_from(directory.path_join("text"))
	for locale: StringName in SHOWN:
		text.set_locale(locale)
		Diagnostics.clear()
		assert_eq(text.plain(TextRef.of(LINE)), SHOWN[locale], locale)
		assert_eq(Diagnostics.history().size(), 0, str(Diagnostics.history()))


func test_original_layer_keeps_source_text() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		pending("本机真实内容包未配置；不能用合成原文代替实际目录")
		return
	var parsed: Variant = JSON.parse_string(
		FileAccess.get_file_as_string(directory.path_join("text/zh_hant_original.json"))
	)
	assert_true(parsed is Dictionary)
	if parsed is Dictionary:
		var document: Dictionary = parsed
		var entries: Dictionary = document["entries"]
		var row: Dictionary = entries[String(LINE)]
		assert_true(str(row["text"]).contains("麥克"), "原版文本层不动")
