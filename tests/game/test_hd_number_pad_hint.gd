# 需求：REQ-M13-INPUT   验收：ACC-M13-INPUT
# APP-8：HD 数量面板底部写操作提示（手柄在用时用 ui:input.number_<手柄标识>，线 6 #457）；
# 没给文字时隐藏；不是 HD 数量面板时不做任何事。
extends GutTest


func test_pad_hint_sits_under_slider_and_toggles() -> void:
	var list: VBoxContainer = VBoxContainer.new()
	add_child_autofree(list)
	var number: SpinBox = SpinBox.new()
	number.max_value = 99
	list.add_child(number)
	HdNumberInput.build(list, number, ArtResolver.new(), 1.5)
	var hint: Label = list.get_node_or_null(^"PadHint") as Label
	assert_not_null(hint)
	assert_false(hint.visible, "默认隐藏")
	var slider_index: int = -1
	for child: Node in list.get_children():
		if child is HSlider:
			slider_index = child.get_index()
	assert_gt(hint.get_index(), slider_index, "在滑条下方")
	HdNumberInput.pad_hint(list, "←→ ±1 · LB/RB ±10")
	assert_true(hint.visible)
	assert_eq(hint.text, "←→ ±1 · LB/RB ±10")
	HdNumberInput.pad_hint(list, "")
	assert_false(hint.visible, "换回键盘鼠标时隐藏")


func test_pad_hint_ignores_lists_without_panel() -> void:
	var list: VBoxContainer = VBoxContainer.new()
	add_child_autofree(list)
	HdNumberInput.pad_hint(list, "x")
	assert_eq(list.get_child_count(), 0)
