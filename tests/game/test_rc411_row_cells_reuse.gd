# 验收：无（RC-411 余项：换菜单长帧里重排分列与纸面换皮的开销；线 8 定位、线 4 分段计时 11-29）
# 分列行每次排版都会重新 dress：单元格标签原地改字、不删了重建；同一帧里列宽只量一次；颜色不变不重设。
# 羊皮纸子菜单换皮把一行的十多项覆盖合成一次通知，取值与逐项覆盖相同。
extends GutTest

var host: GameUi
var art: ArtResolver


func before_each() -> void:
	GameInputActions.register()
	UiScale.configure(1.0, 100, Vector2(1920, 1080))
	art = HdMenuLayout.art
	HdMenuLayout.art = ArtResolver.new()
	host = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")


func after_each() -> void:
	if host.active:
		host.release_for_quit()
	HdMenuLayout.art = art
	await get_tree().process_frame


func test_redress_reuses_cell_labels_and_keeps_text() -> void:
	var list: VBoxContainer = VBoxContainer.new()
	add_child_autofree(list)
	var buttons: Array[Button] = []
	for index: int in 4:
		var button: Button = Button.new()
		button.text = "第 %d 行" % index
		button.disabled = index == 2
		button.set_meta(&"cell_texts", PackedStringArray(["射程 %d" % index, "威力 %d" % (index * 7)]))
		button.set_meta(&"cell_ids", [&"ui:a", &"ui:b"] as Array[StringName])
		list.add_child(button)
		buttons.append(button)
	for button: Button in buttons:
		HdRowCells.dress(button, Color.WHITE, Color.YELLOW, Color.GRAY)
	await wait_process_frames(2)
	var row: Node = buttons[0].get_node_or_null(NodePath(HdRowCells.NODE))
	assert_not_null(row, "分列行已建")
	if row == null:
		return
	var before: Array[int] = []
	for cell: Node in row.get_children():
		before.append(cell.get_instance_id())
	for button: Button in buttons:
		HdRowCells.dress(button, Color.WHITE, Color.YELLOW, Color.GRAY)
	await wait_process_frames(2)
	var after: Array[int] = []
	var texts: Array[String] = []
	for cell: Node in row.get_children():
		after.append(cell.get_instance_id())
		texts.append((cell as Label).text)
	assert_eq(after, before, "重排时单元格原地复用")
	assert_eq(texts, ["射程 0", "威力 0"], "文字照旧")
	buttons[1].set_meta(&"cell_texts", PackedStringArray(["射程 9"]))
	HdRowCells.dress(buttons[1], Color.WHITE, Color.YELLOW, Color.GRAY)
	await wait_process_frames(2)
	var shorter: Node = buttons[1].get_node(NodePath(HdRowCells.NODE))
	assert_eq(shorter.get_child_count(), 1, "列数变少时多出的格去掉")
	assert_eq((shorter.get_child(0) as Label).text, "射程 9", "改字原地生效")
	var gray: Label = buttons[2].get_node(NodePath(HdRowCells.NODE)).get_child(0) as Label
	assert_eq(gray.get_theme_color(&"font_color"), Color.GRAY, "灰行用禁用色")
	var plain: Label = buttons[3].get_node(NodePath(HdRowCells.NODE)).get_child(0) as Label
	assert_eq(plain.get_theme_color(&"font_color"), Color.WHITE, "普通行用常态色")


func test_column_widths_same_frame_reuse_and_next_frame_remeasure() -> void:
	var list: VBoxContainer = VBoxContainer.new()
	add_child_autofree(list)
	var font: Font = ThemeDB.fallback_font
	var row: Button = Button.new()
	row.set_meta(&"cell_texts", PackedStringArray(["甲", "乙乙"]))
	list.add_child(row)
	var first: Array[float] = HdRowCells.column_widths(list, font, 20)
	row.set_meta(&"cell_texts", PackedStringArray(["甲甲甲甲甲甲", "乙乙"]))
	assert_eq(HdRowCells.column_widths(list, font, 20), first, "同一帧内同一列表沿用已量的列宽")
	await get_tree().process_frame
	var wider: Array[float] = HdRowCells.column_widths(list, font, 20)
	assert_gt(wider[0], first[0], "下一帧重新量")
	var other: VBoxContainer = VBoxContainer.new()
	add_child_autofree(other)
	assert_eq(HdRowCells.column_widths(other, font, 20), [] as Array[float], "别的列表不串用")


func test_sub_panel_rows_get_all_overrides() -> void:
	var ui: GameUi = host
	var spec: MenuSpec = MenuSpec.make(
		&"city.sidebar.menu27", [MenuOption.make(0, TextRef.ui("common.yes"))]
	)
	var open: Callable = func() -> void: await ui.choose(spec)
	open.call()
	await wait_process_frames(2)
	var button: Button = ui._buttons[0]
	var dressed: bool = HdSubPanel.dress(ui, HdMenuLayout.art, 1.0, "")
	if not dressed:
		pending("没有纸面切图")
		return
	for state: StringName in HdSubPanel.ROW_STATES:
		assert_true(button.has_theme_stylebox_override(state), "%s 样式已覆盖" % state)
	for ink: StringName in HdSubPanel.INKS:
		assert_eq(button.get_theme_color(ink), ParchmentSkin.INK, "%s 深墨" % ink)
	assert_eq(button.get_theme_color(&"font_disabled_color"), ParchmentSkin.OFF)
	assert_eq(button.get_theme_font_size(&"font_size"), TextFit.font_size(HdSubPanel.ROW_SIZE, 1.0))
