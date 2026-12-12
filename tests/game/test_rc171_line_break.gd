# 验收：无（RC-171 改船名说明断行：标点落到行首、“最多 7 个字”被拆开）
# 导出包要带 ICU 断行数据（include_text_server_data），否则中文只按空格分词、长段逐字硬截；
# 中文与数字之间的半角空格换成不断行空格，数字和前后的字不拆到两行。
extends GutTest

const NBSP: String = DisplayFormat.NO_BREAK_SPACE
const FONT_CONFIG: String = "res://content/fonts/font_config.json"
const HINT: String = "用键盘或输入法输入，最多 7 个字。直接确认就用现在的名字。"


func test_export_includes_line_break_data() -> void:
	var included: bool = ProjectSettings.get_setting(
		"internationalization/locale/include_text_server_data", false
	)
	assert_true(included, "导出包带 ICU 断行规则与中文词典")


func test_spaces_between_digits_and_cjk_do_not_break() -> void:
	assert_eq(DisplayFormat.bind_digit_spaces("最多 7 个字"), "最多" + NBSP + "7" + NBSP + "个字")
	assert_eq(DisplayFormat.bind_digit_spaces("存档 10"), "存档" + NBSP + "10")
	assert_eq(DisplayFormat.bind_digit_spaces("A 7 B"), "A 7 B", "西文之间的空格不动")
	assert_eq(DisplayFormat.bind_digit_spaces("名字 很长"), "名字 很长", "没挨着数字的空格不动")
	var service: TextService = TextService.load_from("res://content/text")
	service.join_units = true
	var hint: String = service.format(TextRef.ui("name.direct_hint", [7])).text
	assert_false(hint.contains(" "), "界面层格式化后没有可断的半角空格：%s" % hint)


## 截图里左栏的宽度（约 10 个字）上下：行首不出现逗号、句号，数字 7 不和前后的字拆开。
func test_hint_wraps_without_leading_comma_or_split_count() -> void:
	var service: TextService = TextService.load_from("res://content/text")
	service.join_units = true
	var hint: String = service.format(TextRef.ui("name.direct_hint", [7])).text
	for path: String in _font_paths():
		var font: FontFile = load(path)
		if font == null:
			continue
		for columns: int in [8, 9, 10, 11, 12]:
			var width: float = _width(font, "用键盘或输入法输入输入输入".left(columns)) + 0.5
			var lines: PackedStringArray = _lines(font, hint, width)
			for index: int in range(1, lines.size()):
				assert_false(
					lines[index].begins_with("，") or lines[index].begins_with("。"),
					"%s 宽 %d 字：第 %d 行以标点开头 %s" % [path, columns, index + 1, lines]
				)
			# 中文字之间照常可断；数字不和前后的字拆开。
			var span: String = "多" + NBSP + "7" + NBSP + "个"
			var together: bool = false
			for line: String in lines:
				together = together or line.contains(span)
			assert_true(together, "%s 宽 %d 字：“多 7 个”在同一行 %s" % [path, columns, lines])


func _font_paths() -> Array[String]:
	var config: Dictionary = JSON.parse_string(PackFiles.read_text(FONT_CONFIG))
	var result: Array[String] = []
	for locale: String in ["zh_Hans", "zh_Hant"]:
		result.append(config[locale])
		var hd: Dictionary = config["hd"][locale]
		for weight: String in hd:
			result.append(hd[weight])
	return result


func _shape(font: FontFile, text: String) -> RID:
	var server: TextServer = TextServerManager.get_primary_interface()
	var shaped: RID = server.create_shaped_text()
	server.shaped_text_add_string(shaped, text, font.get_rids(), 24)
	server.shaped_text_shape(shaped)
	return shaped


func _width(font: FontFile, text: String) -> float:
	var server: TextServer = TextServerManager.get_primary_interface()
	var shaped: RID = _shape(font, text)
	var result: float = server.shaped_text_get_size(shaped).x
	server.free_rid(shaped)
	return result


## 与 Label 自动换行（AUTOWRAP_WORD_SMART）同一组断行标志。
func _lines(font: FontFile, text: String, width: float) -> PackedStringArray:
	var server: TextServer = TextServerManager.get_primary_interface()
	var shaped: RID = _shape(font, text)
	var flags: int = (
		TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	)
	var breaks: PackedInt32Array = server.shaped_text_get_line_breaks(shaped, width, 0, flags)
	server.free_rid(shaped)
	var result: PackedStringArray = []
	for index: int in range(0, breaks.size(), 2):
		result.append(text.substr(breaks[index], breaks[index + 1] - breaks[index]).strip_edges())
	return result
