# 验收：无（RC-139：信息面板行不支持原版文字色，主公情报关系低于 100 的名声值该用颜色 2）
# 信息面板的行可带原版文字色号 ink：数值格按原版色表上色，标签格与不带色号的行照常色。
extends GutTest

const PALETTE: Array[Color] = [Color.BLACK, Color(0, 0.25, 0.82), Color(0.82, 0.25, 0)]

var original_palette: Array[Color] = []


func before_each() -> void:
	original_palette = InfoWindow.palette
	InfoWindow.palette = PALETTE


func after_each() -> void:
	InfoWindow.palette = original_palette


func _label(ref: TextRef) -> String:
	return String(ref.id)


func _cells(panel: InfoWindow, index: int) -> Array[Label]:
	var result: Array[Label] = []
	for cell: Node in (panel.buttons[index].get_child(0) as Control).get_children():
		if cell is Label:
			result.append(cell as Label)
	return result


func test_inked_row_colours_value_only() -> void:
	var panel: InfoWindow = InfoWindow.new()
	add_child_autofree(panel)
	var spec: InfoPanelSpec = InfoPanelSpec.new()
	spec.id = &"fleet.information.lord"
	var plain: Dictionary = InformationText.labeled(
		&"nation", TextRef.of(&"fixture:portugal"), TextRef.of(&"fixture:120")
	)
	var low: Dictionary = InformationText.labeled(
		&"nation", TextRef.of(&"fixture:spain"), TextRef.of(&"fixture:30")
	)
	spec.fields.append(plain)
	spec.fields.append(InformationText.inked(low, 2))
	spec.fields.append(InformationText.inked(plain, 9))
	panel.build_info(spec, _label)
	panel.fit_area(Vector2(480, 360))
	await wait_process_frames(2)
	assert_false(low.has("ink"), "inked 不改原行")
	assert_eq(panel.buttons.size(), 3)
	var inked: Array[Label] = _cells(panel, 1)
	assert_eq(inked.size(), 2, "标签格＋数值格")
	assert_eq(inked[1].get_theme_color(&"font_color"), PALETTE[2], "数值按原版颜色 2")
	assert_ne(inked[0].get_theme_color(&"font_color"), PALETTE[2], "标签不染色")
	var normal: Array[Label] = _cells(panel, 0)
	assert_false(normal[1].has_meta(&"ink"), "不带色号的行照常色")
	assert_ne(normal[1].get_theme_color(&"font_color"), PALETTE[2])
	var outside: Array[Label] = _cells(panel, 2)
	assert_false(outside[1].has_meta(&"ink"), "色表外的色号照常色")
