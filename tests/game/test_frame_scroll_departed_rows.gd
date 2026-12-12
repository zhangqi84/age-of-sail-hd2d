# 验收：无（界面清查二期：首次进交易所“返回”透明，P1）
# 整行滚动控制器把框外的行设成透明、屏蔽鼠标；这一行之后移出列表（如迁成页脚“返回”），
# 下一次刷新必须还原，不能一直透明、点不到。
extends GutTest


func test_row_moved_out_of_column_is_restored() -> void:
	var frame: Control = Control.new()
	frame.size = Vector2(400, 400)
	add_child_autofree(frame)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size = Vector2(300, 120)
	frame.add_child(scroll)
	var column: VBoxContainer = VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(column)
	var rows: Array[Button] = []
	for index: int in 8:
		var row: Button = Button.new()
		row.text = "行 %d" % index
		row.custom_minimum_size = Vector2(200, 40)
		column.add_child(row)
		rows.append(row)
	var controller: FrameScrollController = FrameScrollController.new()
	frame.add_child(controller)
	controller.bind(scroll, column, frame, ArtResolver.new(), func() -> bool: return true)
	await wait_process_frames(3)
	controller.refresh()
	var last: Button = rows.back()
	assert_eq(last.modulate.a, 0.0, "框外的行先被设成透明")
	assert_eq(last.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	last.reparent(frame)
	controller.refresh()
	assert_eq(last.modulate.a, 1.0, "移出列表后还原不透明")
	assert_ne(last.mouse_filter, Control.MOUSE_FILTER_IGNORE, "移出列表后还原鼠标")
	assert_eq(rows[0].modulate.a, 1.0, "框内的行不受影响")
