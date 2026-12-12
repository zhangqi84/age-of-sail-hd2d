# 验收：无（RC-178，RCW-0100：水手比例列表第一行“航海 50%，10人”被截断）
# 原文“50%（10人）”显示成“50%（10…”。列宽按各列最长文字的比例分配，表头与各行共用同一比例。
extends GutTest

var original_size: Vector2i


func before_each() -> void:
	original_size = get_window().size
	get_window().size = Vector2i(1282, 720)


func after_each() -> void:
	get_window().size = original_size


func _plain(text: Variant) -> TextRef:
	return TextRef.of(StringName(str(text)))


func _ratio_table() -> TableMenuSpec:
	var table: TableMenuSpec = TableMenuSpec.new()
	table.id = &"fixture.crew_ratio"
	table.title = TextRef.ui("common.confirm")
	table.columns = [_plain("任务"), _plain("比例")]
	var rows: Array = [["航海", "50%（10人）"], ["瞭望", "25%（5人）"], ["其他任务", "25%（6人）"]]
	for index: int in rows.size():
		table.options.append(MenuOption.make(index, _plain(rows[index][0])))
		table.cells.append([_plain(rows[index][0]), _plain(rows[index][1])])
	return table


func test_weights_follow_longest_text() -> void:
	var labeler: Callable = func(ref: TextRef) -> String: return String(ref.id)
	var table: TableMenuSpec = _ratio_table()
	var weights: Array[float] = ListPanel.column_weights(table.columns, table.cells, labeler)
	assert_eq(weights, [8.0, 11.0] as Array[float], "其他任务 8 格，50%（10人）11 格")
	assert_eq(ListPanel.display_cells("50%（10人）"), 11)


## 截图里这行只有约 240 像素宽：把表格放进窄容器，宽度定在等分时放不下、按比例放得下的位置。
func test_ratio_row_not_truncated_in_narrow_panel() -> void:
	var holder: Control = Control.new()
	add_child_autofree(holder)
	var panel: ListPanel = ListPanel.new()
	holder.add_child(panel)
	var labeler: Callable = func(ref: TextRef) -> String: return String(ref.id)
	panel.build(_ratio_table(), labeler)
	panel.size = Vector2(1000, 400)
	await wait_process_frames(3)
	var cells: HBoxContainer = panel._all_buttons[0].get_child(0) as HBoxContainer
	var value: Label = cells.get_child(1) as Label
	var font: Font = value.get_theme_font(&"font")
	var size: int = value.get_theme_font_size(&"font_size")
	var need: float = font.get_string_size(value.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var overhead: float = panel.size.x - cells.size.x
	# 等分时每列 0.9 倍所需宽度（放不下）；按 8:11 分时约 1.04 倍（放得下）。
	panel.size = Vector2(overhead + need * 1.8, 400)
	await wait_process_frames(3)
	assert_gte(
		value.size.x + 0.5, need, "“%s”放得下（列宽 %.0f，需要 %.0f）" % [value.text, value.size.x, need]
	)
	var label: Label = cells.get_child(0) as Label
	var label_need: float = font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	assert_gte(label.size.x + 0.5, label_need, "第一列“航海”也放得下")
