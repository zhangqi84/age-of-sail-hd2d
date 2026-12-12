# 验收：无（RC-044 RCW-0068：剧情正文开头内嵌“〔姓名〕”，有名牌时写两遍，没名牌时当正文）
extends GutTest


func _box() -> GameTextBox:
	var box: GameTextBox = GameTextBox.new()
	add_child_autofree(box)
	return box


func _line(text: String) -> FormattedText:
	var line: FormattedText = FormattedText.new()
	line.text = text
	return line


func test_signature_becomes_nameplate_and_clears_on_next_page() -> void:
	var box: GameTextBox = _box()
	box._start(_line("〔朋友萨达姆〕是你啊。"))
	assert_eq(box._text.text, "是你啊。")
	assert_eq(box.speaker_name, "朋友萨达姆", "没有名牌时用署名")
	box._start(_line("下一句。"))
	assert_eq(box.speaker_name, "", "下一页没有署名就收起")


func test_existing_nameplate_wins_and_controls_shift() -> void:
	var box: GameTextBox = _box()
	box.set_speaker("蒂迪亚", null)
	var line: FormattedText = _line("〔酒馆出纳蒂迪亚〕你好")
	var control: TextControl = TextControl.new()
	control.at = 10
	line.controls.append(control)
	box._start(line)
	assert_eq(box._text.text, "你好")
	assert_eq(box.speaker_name, "蒂迪亚", "说话人表的名字优先")
	assert_eq(box._text.controls[0].at, 1)
	box._start(_line("下一句。"))
	assert_eq(box.speaker_name, "蒂迪亚", "不是署名来的名牌不收")


func test_facility_and_lone_signature_stay() -> void:
	var box: GameTextBox = _box()
	box.presentation_area = Rect2(0, 0, 100, 100)
	box._start(_line("〔管家〕你好"))
	assert_eq(box._text.text, "〔管家〕你好", "设施名牌归设施画面")
	box.presentation_area = Rect2()
	box._start(_line("〔管家〕"))
	assert_eq(box._text.text, "〔管家〕", "只有署名的句子不剪成空页")
