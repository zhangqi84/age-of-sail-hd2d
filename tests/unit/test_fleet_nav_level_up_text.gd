# 需求：REQ-M07-PEOPLE、REQ-M02-TEXT   验收：ACC-X-CONTENT
# FLEET-13：入港航海升级按中文 MAIN 20E14 同框拼接；真实内容包只断言结构，不复制原文。
extends GutTest


func _render(text: TextService, increments: Array) -> String:
	var args: Array = [InformationText.main(0x479A7), InformationText.main(0x479AC)]
	for index: int in increments.size():
		var offset: int = increments[index]
		var label: TextRef = InformationText.main(offset)
		args.append(
			label if index == increments.size() - 1 else InformationText.main(0x479C2, [label])
		)
	while args.size() < 5:
		args.append("")
	args.append(InformationText.main(0x479C7) if not increments.is_empty() else "")
	return text.plain(TextRef.ui("fleet.nav_level_up", args))


func test_nav_level_up_joins_subject_line_and_raised_abilities() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		pending("本机真实内容包未配置；不能用合成原文代替实际目录")
		return
	var text: TextService = TextService.load_from(directory.path_join("text"))
	text._load_directory("res://content/text/ui", true)
	for locale: StringName in [&"zh_Hans", &"zh_Hant"]:
		text.set_locale(locale)
		Diagnostics.clear()
		var head: String = (
			text.plain(InformationText.main(0x479A7)) + text.plain(InformationText.main(0x479AC))
		)
		var none: String = _render(text, [])
		assert_eq(none, head + "\n", "三项都没涨只有第一行")
		var two: String = _render(text, [0x3D5D9, 0x3D5E0])
		var lines: PackedStringArray = two.split("\n")
		assert_eq(lines[0], head)
		var first: String = text.plain(InformationText.main(0x3D5D9))
		var second: String = text.plain(InformationText.main(0x3D5E0))
		assert_true(lines[1].begins_with(first) and lines[1].contains(second), lines[1])
		assert_eq(lines[1].count("、"), 1, "最后一项后面不留顿号")
		assert_true(lines[1].ends_with(text.plain(InformationText.main(0x479C7))), lines[1])
		assert_eq(Diagnostics.history().size(), 0, str(Diagnostics.history()))
