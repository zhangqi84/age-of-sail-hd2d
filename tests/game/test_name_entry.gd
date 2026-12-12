# 需求：REQ-M13-NAME   验收：ACC-M13-NAME、ACC-X-NAME-ZH
extends HdReleaseTest
# 全部字表为人工合成，断言控件合同，不声称原版字表覆盖。
var tables: Dictionary = {10: ["甲乙丙丁".repeat(31), "天地"], 11: ["海風", "山川"]}


func before_each() -> void:
	await super.before_each()
	# 独立控件以固定设计倍率核响应式折行，不继承其他测试的手机窗口倍率。
	UiScale.configure(1.0, 100)


func test_all_117_selectors_dispatch_without_inventing_visible_buttons() -> void:
	for selector: int in NameSelector.SELECTOR_COUNT:
		var model: NameSelector = NameSelector.new(6, tables)
		var answer: Choice = model.activate(selector)
		if selector in [0, 2]:
			assert_not_null(answer)
		else:
			assert_null(answer)
		if selector >= 91:
			assert_eq(model.page, 1)
		if selector in [3, 4, 8, 9]:
			assert_eq(model.text, "")


func test_capacity_trim_cursor_and_overwrite_6_7_8() -> void:
	for capacity: int in [6, 7, 8]:
		var model: NameSelector = NameSelector.new(capacity, tables)
		for index: int in capacity + 2:
			model.write("甲")
		assert_eq(model.text.length(), capacity)
		assert_eq(model.cursor, capacity - 1)
		model.activate(6)
		assert_eq(model.cursor, capacity - 1)
		model.activate(7)
		assert_eq(model.activate(2).text, "甲".repeat(capacity - 1))
		model.activate(5)
		assert_eq(model.cursor, capacity - 2)
		model.write("乙")
		assert_eq(model.activate(2).text, "甲".repeat(capacity - 2) + "乙")


func test_cancel_empty_page_categories_and_alternative() -> void:
	var model: NameSelector = NameSelector.new(6, tables)
	assert_eq(model.activate(2).value, 3)
	model.activate(7)
	assert_eq(model.activate(2).value, 3)
	model.activate(5)
	model.activate(11)
	model.activate(30)
	assert_eq(model.text.left(1), "海")
	model.activate(1)
	assert_eq(model.page_text(), "山川")
	var answer: Choice = model.activate(0)
	assert_true(answer.cancelled)
	assert_eq(answer.value, 2)
	assert_eq(answer.text, "")
	model.activate(10)
	model.activate(1)
	model.activate(116)
	assert_eq(model.page, 1)
	model.activate(90)
	assert_eq(model.page, 0)


func test_selector_scene_keyboard_controller_and_touch_buttons() -> void:
	GameInputActions.register()
	var entry: NameEntry = NameEntry.new()
	add_child_autofree(entry)
	entry.build(6, tables, func(key: String) -> String: return key)
	var answers: Array[Choice] = []
	entry.answered.connect(func(answer: Choice) -> void: answers.append(answer))
	var key: InputEventKey = InputEventKey.new()
	key.pressed = true
	key.keycode = KEY_ESCAPE
	assert_true(entry.handle_event(key))
	assert_eq(entry.model.selector, 30)
	key.keycode = KEY_0
	entry.handle_event(key)
	assert_eq(entry.model.selector, 10)
	assert_eq(answers.size(), 0)
	# 鼠标/触屏点格只发该按钮selector，不误触发当前光标。
	var mouse: InputEventMouseButton = InputEventMouseButton.new()
	mouse.pressed = true
	mouse.button_index = MOUSE_BUTTON_LEFT
	assert_false(entry.handle_event(mouse))
	var candidate: Button = entry._buttons[30]
	await RealInput.press(self, candidate)
	assert_eq(entry.model.text, "甲")
	entry.model.selector = 2
	var pad: InputEventJoypadButton = InputEventJoypadButton.new()
	pad.pressed = true
	pad.button_index = JOY_BUTTON_A
	assert_true(entry.handle_event(pad))
	assert_eq(answers.size(), 1)
	assert_eq(answers[0].text, "甲")


func test_ship_cells_accept_seven_unicode_reject_eight_or_controls() -> void:
	assert_true(ShipRules.valid_name("船".repeat(7)))
	assert_true(ShipRules.valid_name("A".repeat(7)))
	assert_false(ShipRules.valid_name("船".repeat(8)))
	assert_false(ShipRules.valid_name("甲\n乙"))
	assert_false(ShipRules.valid_name("甲" + String.chr(127)))


func test_save_name_schema_uses_unicode_cells() -> void:
	for pair: Array in [
		["Person", "custom_first_name", 6],
		["Ship", "custom_name", 7],
		["PortLocation", "custom_name", 8]
	]:
		var definition: String = pair[0]
		var field: String = pair[1]
		var cells: int = pair[2]
		var spec: Dictionary = ContentSpecs.DEFINITIONS[definition].properties[field]
		var actual_cells: int = spec.maxLength
		assert_eq(actual_cells, cells)
		assert_true(RecordValidation.check("船".repeat(cells), spec, {}))
		assert_false(RecordValidation.check("甲\n", spec, {}))
		assert_false(RecordValidation.check("船".repeat(cells + 1), spec, {}))


func test_keyboard_direction_and_space_use_visible_focus() -> void:
	var previous_size: Vector2i = get_window().size
	# headless默认64px窗口会合法折成一列；方向测试采用可见的正常窗口。
	get_window().size = Vector2i(800, 600)
	GameInputActions.register()
	var entry: NameEntry = NameEntry.new()
	add_child_autofree(entry)
	entry.build(6, tables, func(key: String) -> String: return key)
	await get_tree().process_frame
	var key: InputEventKey = InputEventKey.new()
	key.pressed = true
	key.keycode = KEY_RIGHT
	key.physical_keycode = KEY_RIGHT
	Input.parse_input_event(key)
	await get_tree().process_frame
	key.pressed = false
	Input.parse_input_event(key)
	await get_tree().process_frame
	assert_eq(entry.model.selector, 11)
	key.pressed = true
	key.keycode = KEY_ESCAPE
	key.physical_keycode = KEY_ESCAPE
	entry.handle_event(key)
	assert_eq(entry.model.selector, 30)
	key.keycode = KEY_SPACE
	key.physical_keycode = KEY_SPACE
	entry.handle_event(key)
	assert_eq(entry.model.text, "甲")
	get_window().size = previous_size


## ACC-M13-NAME：同一可见行内左右导航不跨到宽度不同的其他控制区。
func test_horizontal_neighbors_follow_visible_rows_after_narrow_reflow() -> void:
	var previous_size: Vector2i = get_window().size
	get_window().size = Vector2i(800, 600)
	var entry: NameEntry = NameEntry.new()
	add_child_autofree(entry)
	entry.build(6, tables, func(key: String) -> String: return key)
	await get_tree().process_frame
	await get_tree().process_frame
	var first: Button = entry._buttons[10]
	var second: Button = entry._buttons[11]
	var third: Button = entry._buttons[12]
	assert_same(first.find_valid_focus_neighbor(SIDE_RIGHT), second)
	assert_same(second.find_valid_focus_neighbor(SIDE_LEFT), first)
	assert_same(second.find_valid_focus_neighbor(SIDE_RIGHT), third)
	get_window().size = Vector2i(240, 600)
	await get_tree().process_frame
	await get_tree().process_frame
	# 直接挂在测试节点的控件没有宿主负责resize，显式调用同一个响应式排版入口。
	entry.refresh_ui_scale()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(first.global_position.y, second.global_position.y)
	assert_gt(third.global_position.y, second.global_position.y, "窄屏须真实折行")
	assert_same(first.find_valid_focus_neighbor(SIDE_RIGHT), second)
	assert_true(second.focus_neighbor_right.is_empty(), "折行边缘须清掉旧的越行显式邻居")
	get_window().size = previous_size


## ACC-M13-NAME：字表刷新后跳过不可选字，重新可选时恢复实际相邻字。
func test_horizontal_neighbors_skip_disabled_candidates_and_refresh_pages() -> void:
	var previous_size: Vector2i = get_window().size
	get_window().size = Vector2i(800, 600)
	var mapped: Dictionary = {"unicode": "甲", "selectable": true}
	var blocked: Dictionary = {"unicode": null, "selectable": false}
	var original: Dictionary = {
		"schema": 1,
		"tables":
		[
			{
				"selector": 10,
				"pages": [[mapped, blocked, mapped], [mapped, mapped, mapped]],
				"page_transitions": [{"next": 1, "previous": 0}, {"next": 0, "previous": 0}]
			}
		],
		"common_alternative":
		{"pages": [[mapped]], "page_transitions": [{"next": 0, "previous": 0}]}
	}
	var entry: NameEntry = NameEntry.new()
	add_child_autofree(entry)
	entry.build(6, original, func(key: String) -> String: return key)
	await get_tree().process_frame
	await get_tree().process_frame
	var first: Button = entry._buttons[30]
	var second: Button = entry._buttons[31]
	var third: Button = entry._buttons[32]
	assert_true(second.disabled)
	assert_same(first.find_valid_focus_neighbor(SIDE_RIGHT), third)
	assert_same(third.find_valid_focus_neighbor(SIDE_LEFT), first)
	entry.activate(91)
	assert_false(second.disabled)
	assert_same(first.find_valid_focus_neighbor(SIDE_RIGHT), second)
	assert_same(third.find_valid_focus_neighbor(SIDE_LEFT), second)
	get_window().size = previous_size


func test_escape_zero_and_space_echo_are_consumed_without_repeating_action() -> void:
	GameInputActions.register()
	var entry: NameEntry = NameEntry.new()
	add_child_autofree(entry)
	entry.build(6, tables, func(key: String) -> String: return key)
	for code: Key in [KEY_ESCAPE, KEY_0, KEY_SPACE]:
		entry.model.selector = 30 if code == KEY_SPACE else 10
		var before: int = entry.model.selector
		var key: InputEventKey = InputEventKey.new()
		key.keycode = code
		key.physical_keycode = code
		key.pressed = true
		key.echo = true
		assert_true(entry.handle_event(key))
		assert_eq(entry.model.selector, before)
		assert_eq(entry.model.text, "")
