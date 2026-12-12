# 需求：REQ-M13-INPUT   验收：ACC-M13-INPUT、ACC-X-DEVICE
extends HdReleaseTest


func label(ref: TextRef) -> String:
	return String(ref.id)


func spec(count: int) -> TableMenuSpec:
	var menu: TableMenuSpec = TableMenuSpec.new()
	menu.columns = [TextRef.ui("first"), TextRef.ui("second")]
	for index: int in count:
		menu.options.append(MenuOption.make(index + 100, TextRef.ui("row"), index != 0))
		menu.cells.append([TextRef.ui("long_name"), TextRef.ui("value")])
	return menu


## ACC-M13-INPUT-C25
func test_disabled_rows_and_paging_preserve_values() -> void:
	var panel: ListPanel = ListPanel.new()
	add_child_autofree(panel)
	panel.build(spec(30), label)
	panel.fit_area(Vector2(420, 320))
	assert_gt(panel.buttons.size(), 1)
	if panel.buttons.size() < 2:
		return
	assert_true(panel.buttons[0].disabled)
	assert_same(get_viewport().gui_get_focus_owner(), panel.buttons[1])
	var result: Array[Choice] = []
	panel.answered.connect(func(choice: Choice) -> void: result.append(choice))
	await RealInput.press(self, panel.buttons[1])
	assert_eq(result[0].value, 101)
	panel.turn_page(1)
	assert_eq(panel.page, 1)
	assert_same(get_viewport().gui_get_focus_owner(), panel.buttons[0])


## ACC-M13-INPUT-C26
func test_empty_and_readonly_table_do_not_select_rows() -> void:
	var panel: ListPanel = ListPanel.new()
	add_child_autofree(panel)
	panel.build(spec(0), label)
	panel.fit_area(Vector2(420, 320))
	assert_true(panel.buttons.is_empty())
	var menu: TableMenuSpec = spec(1)
	menu.selectable = false
	panel.build(menu, label)
	panel.fit_area(Vector2(420, 320))
	assert_eq(panel.buttons.size(), 1)
	if not panel.buttons.is_empty():
		var answers: Array[Choice] = []
		panel.answered.connect(func(choice: Choice) -> void: answers.append(choice))
		await RealInput.press(self, panel.buttons[0])
		assert_true(answers.is_empty())
		assert_false(panel.selected_text.text.is_empty())


## ACC-M07-SUMMARY-C27
func test_information_skill_activity_changes_appearance_not_selection() -> void:
	var panel: InfoWindow = InfoWindow.new()
	add_child_autofree(panel)
	var info: InfoPanelSpec = InfoPanelSpec.new()
	info.fields = [
		{"value": TextRef.ui("known"), "active": true},
		{"value": TextRef.ui("unknown"), "active": false}
	]
	panel.build_info(info, label)
	panel.fit_area(Vector2(480, 600))
	assert_eq(panel.buttons.size(), 2)
	var inactive_cells: Control = panel.buttons[1].get_child(0) as Control
	var inactive: Label = inactive_cells.get_child(0) as Label
	assert_eq(inactive.get_theme_color("font_color"), UiSkinHd.DISABLED)
	assert_false(panel.buttons[1].disabled)
	var answers: Array[Choice] = []
	panel.answered.connect(func(choice: Choice) -> void: answers.append(choice))
	await RealInput.press(self, panel.buttons[1])
	assert_true(answers.is_empty())
