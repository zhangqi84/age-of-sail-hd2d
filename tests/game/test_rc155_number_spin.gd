# 验收：无（RC-155 跟进，用户看图：数量输入框右边多出一对小上下箭头、框里有光标竖线）
# HD 数量面板只留“减 数字 加”和滑条：SpinBox 自带的上下箭头不画、不占宽，编辑时显示光标；数字仍可键入。
extends GutTest


func _number() -> SpinBox:
	var list: VBoxContainer = VBoxContainer.new()
	add_child_autofree(list)
	var number: SpinBox = SpinBox.new()
	number.max_value = 100
	list.add_child(number)
	HdNumberInput.build(list, number, ArtResolver.new(), 1.5)
	return number


func test_spin_arrows_are_hidden_and_take_no_width() -> void:
	var number: SpinBox = _number()
	await wait_process_frames(1)
	for key: StringName in [&"up", &"down", &"up_hover", &"down_hover"]:
		var icon: Texture2D = number.get_theme_icon(key)
		assert_true(icon == null or icon.get_width() == 0, "不画 %s 箭头" % key)
	var edit: LineEdit = number.get_line_edit()
	var extra: float = number.size.x - edit.size.x
	assert_lte(extra, 1.0, "箭头区不占宽")


func test_caret_visible_only_while_editing() -> void:
	var edit: LineEdit = _number().get_line_edit()
	assert_eq(edit.get_theme_color(&"caret_color").a, 0.0, "未编辑时不画光标")
	NameText.focus(edit)
	assert_gt(edit.get_theme_color(&"caret_color").a, 0.0, "编辑中显示光标")
	assert_true(edit.editable, "仍可键入数字")
