# 需求：REQ-M02-TEXT   验收：ACC-M02-TEXT、ACC-X-CONTENT
# RC-135：数字与紧跟的量词之间插 U+2060，自动换行不把“33”和“岁”拆到两行。
extends GutTest

const WJ: String = DisplayFormat.WORD_JOINER
const FONT_CONFIG: String = "res://content/fonts/font_config.json"


func test_joins_digit_and_unit_once() -> void:
	assert_eq(DisplayFormat.join_units("留给33岁的皮耶特"), "留给33" + WJ + "岁的皮耶特")
	assert_eq(DisplayFormat.join_units("1,000枚金币"), "1,000" + WJ + "枚金币")
	assert_eq(DisplayFormat.join_units("第3名"), "第" + WJ + "3" + WJ + "名")
	assert_eq(DisplayFormat.join_units("19歲"), "19" + WJ + "歲")
	var once: String = DisplayFormat.join_units("5艘船、7门炮")
	assert_eq(DisplayFormat.join_units(once), once, "已插过的不再重复")
	assert_eq(DisplayFormat.join_units("没有数字"), "没有数字")
	assert_eq(DisplayFormat.join_units("33 岁"), "33 岁", "中间隔着空格的不动")


## RC-222：丢弃清单的货物名是一个词，不拆到两行。
func test_join_word_binds_every_character() -> void:
	assert_eq(DisplayFormat.join_word("炮弹"), "炮" + WJ + "弹")
	assert_eq(DisplayFormat.join_word("水"), "水")
	assert_eq(DisplayFormat.join_word(""), "")


func test_controls_follow_inserted_joiners() -> void:
	var service: TextService = TextService.new()
	var formatted: FormattedText = FormattedText.new()
	formatted.text = "3岁时5年"
	for at: int in [0, 1, 2, 3, 5]:
		var control: TextControl = TextControl.new()
		control.at = at
		formatted.controls.append(control)
	service._join_units(formatted)
	assert_eq(formatted.text, "3" + WJ + "岁时5" + WJ + "年")
	var positions: Array[int] = []
	for control: TextControl in formatted.controls:
		positions.append(control.at)
	assert_eq(positions, [0, 2, 3, 4, 7])


## 两套字体都没有 U+2060 的字形：不能画成方块，也不能占宽度。
func test_joiner_is_invisible_in_every_font() -> void:
	for path: String in _font_paths():
		var font: FontFile = load(path)
		assert_not_null(font, path)
		if font == null:
			continue
		var plain: float = _width(font, "留给33岁")
		var joined: float = _width(font, "留给33" + WJ + "岁")
		assert_eq(joined, plain, "%s：连字符不占宽度" % path)
		var server: TextServer = TextServerManager.get_primary_interface()
		var shaped: RID = _shape(font, "33" + WJ + "岁")
		for glyph: Dictionary in server.shaped_text_get_glyphs(shaped):
			var rid: RID = glyph.get("font_rid", RID())
			assert_true(rid.is_valid(), "%s：没有落到缺字方块（字符 %d）" % [path, glyph["start"]])
		server.free_rid(shaped)


## 宽度刚好放到“33”时，没有连字符会在“33|岁”之间断，有了连字符整体移到下一行。
func test_line_break_keeps_number_with_unit() -> void:
	for path: String in _font_paths():
		var font: FontFile = load(path)
		if font == null:
			continue
		var width: float = _width(font, "皮耶特留给33") + 0.5
		assert_eq(_first_line_end(font, "皮耶特留给33岁的", width), 7, "%s：对照组照常在岁前断" % path)
		assert_eq(_first_line_end(font, "皮耶特留给33" + WJ + "岁的", width), 5, "%s：33 跟岁一起换到下一行" % path)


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


func _first_line_end(font: FontFile, text: String, width: float) -> int:
	var server: TextServer = TextServerManager.get_primary_interface()
	var shaped: RID = _shape(font, text)
	var breaks: PackedInt32Array = server.shaped_text_get_line_breaks(shaped, width)
	server.free_rid(shaped)
	return breaks[1] if breaks.size() >= 2 else -1


## 默认关：剧情原生流程等拿格式化结果做比对的服务保持原文；界面层装配时打开。
func test_join_is_opt_in_per_service() -> void:
	var text: TextService = TextService.load_from("res://content/text")
	var ref: TextRef = TextRef.ui("facility.status.date", [1517, 5, 22, 23, 40])
	assert_eq(text.format(ref).text, "1517年5月22日 23:40")
	text.join_units = true
	assert_eq(
		text.format(ref).text,
		DisplayFormat.join_units(DisplayFormat.bind_digit_spaces("1517年5月22日 23:40")),
		"RC-171：日与时刻之间的空格也换成不断行空格"
	)
