# 需求：REQ-M13-INPUT   验收：ACC-M13-INPUT
extends HdReleaseTest
var answers: Array[Choice] = []


## 右键取消经 app_cancel 动作表；单独运行时不能依赖先前用例已注册动作。
func before_all() -> void:
	GameInputActions.ensure()


func _label(ref: TextRef) -> String:
	return String(ref.id)


func test_right_click_on_list_item_info_and_save_buttons_cancels() -> void:
	for panel: ListPanel in [ListPanel.new(), ItemPicker.new(), InfoWindow.new()]:
		add_child_autofree(panel)
		var spec: TableMenuSpec = TableMenuSpec.new()
		spec.options.append(MenuOption.make(1, TextRef.ui("test")))
		spec.cells.append([TextRef.ui("test")])
		panel.build(spec, _label)
		panel.answered.connect(func(choice: Choice) -> void: answers.append(choice))
		await wait_process_frames(2)
		await _right_click(panel.buttons[0])
	assert_eq(answers.size(), 3)
	for choice: Choice in answers:
		assert_true(choice.cancelled)
	var saves: SaveSlotList = SaveSlotList.new()
	add_child_autofree(saves)
	var save_spec: SaveMenuSpec = SaveMenuSpec.new()
	save_spec.options.append(MenuOption.make(0, TextRef.ui("test")))
	save_spec.slots.append(SaveSlotStatus.new())
	saves.build(save_spec, _label)
	saves.answered.connect(func(choice: Choice) -> void: answers.append(choice))
	await wait_process_frames(2)
	await _right_click(saves.buttons[0])
	assert_eq(answers.size(), 4)


func _right_click(button: Button) -> void:
	await RealInput.click(
		get_tree(), get_viewport(), button.get_global_rect().get_center(), MOUSE_BUTTON_RIGHT
	)
