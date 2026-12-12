# 需求：REQ-M13-INPUT   验收：ACC-M13-INPUT、ACC-X-DEVICE
# 合成组件输入；真实ScreenTouch注入与鼠标分别记录，不宣称实体设备验收。
extends HdReleaseTest

var host: GameUi
var response: Choice
var old_size: Vector2i


func before_each() -> void:
	await super.before_each()
	old_size = get_tree().root.size
	get_tree().root.size = Vector2i(960, 720)
	UiScale.configure(1.0, 100)
	host = GameUi.new()
	add_child_autofree(host)
	response = null


func after_each() -> void:
	if host.active:
		host.cancel()
	get_tree().root.size = old_size
	UiScale.configure(1.0, 100)
	await get_tree().process_frame
	await super.after_each()


func table(count: int) -> TableMenuSpec:
	var spec: TableMenuSpec = TableMenuSpec.new()
	spec.title = TextRef.ui("test")
	spec.columns = [TextRef.ui("name"), TextRef.ui("value")]
	for index: int in count:
		spec.options.append(MenuOption.make(500 + index, TextRef.ui("row"), true))
		spec.cells.append([TextRef.ui("row_" + str(index)), TextRef.ui("value")])
	return spec


func open(spec: MenuSpec) -> void:
	response = await host.choose(spec)


func settle() -> void:
	for frame: int in 3:
		await get_tree().process_frame


func press(device: StringName, code: int, target: Control = null) -> void:
	for down: bool in [true, false]:
		var event: InputEvent
		if device == &"keyboard":
			var key: InputEventKey = InputEventKey.new()
			key.physical_keycode = code
			key.keycode = code
			key.pressed = down
			event = key
		elif device == &"controller":
			var button: InputEventJoypadButton = InputEventJoypadButton.new()
			button.button_index = code
			button.pressed = down
			event = button
		elif device == &"mouse":
			var mouse: InputEventMouseButton = InputEventMouseButton.new()
			mouse.button_index = code
			mouse.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
			mouse.position = target.get_global_rect().get_center()
			mouse.global_position = mouse.position
			mouse.pressed = down
			event = mouse
		else:
			var touch: InputEventScreenTouch = InputEventScreenTouch.new()
			touch.position = target.get_global_rect().get_center()
			touch.pressed = down
			touch.index = 0
			event = touch
		get_viewport().push_input(event, true)
		await get_tree().process_frame


## ACC-M13-INPUT-C11
func test_all_four_devices_select_preserve_option_id_and_cancel() -> void:
	for device: StringName in [&"keyboard", &"controller", &"mouse", &"touch"]:
		response = null
		var spec: TableMenuSpec = table(3)
		spec.options[0].enabled = false
		spec.options[2].enabled = false
		open(spec)
		await settle()
		var panel: ListPanel = host._table_panel
		assert_true(panel.buttons[0].disabled)
		assert_true(panel.buttons[2].disabled)
		assert_same(get_viewport().gui_get_focus_owner(), panel.buttons[1], String(device))
		var code: int = KEY_SPACE if device == &"keyboard" else JOY_BUTTON_A
		if device in [&"mouse", &"touch"]:
			code = MOUSE_BUTTON_LEFT
		await press(device, code, panel.buttons[1])
		assert_not_null(response, String(device) + "选择必须完成")
		if response != null:
			assert_eq(response.value, 501, String(device))
			assert_false(response.cancelled)
		if host.active:
			host.cancel()
		response = null
		open(table(1))
		await settle()
		if device == &"keyboard":
			await press(device, KEY_ESCAPE)
		elif device == &"controller":
			await press(device, JOY_BUTTON_B)
		else:
			var back: Button = host._facility_back
			if not is_instance_valid(back):
				back = host._hint.get_parent().get_child(host._hint.get_index() - 1) as Button
			assert_not_null(back)
			if back != null:
				assert_gte(back.size.y, UiScale.target())
				assert_true(
					host._panel.get_global_rect().grow(0.05).encloses(back.get_global_rect())
				)
				await press(device, MOUSE_BUTTON_LEFT, back)
		assert_not_null(response, String(device) + "取消必须完成")
		if response != null:
			assert_true(response.cancelled, String(device))
		if host.active:
			host.cancel()


## ACC-M13-INPUT-C12
func test_zero_one_full_page_and_one_more_do_not_drop_rows() -> void:
	var panel: ListPanel = ListPanel.new()
	add_child_autofree(panel)
	panel.build(table(40), host.label)
	panel.fit_area(Vector2(400, 400))
	var capacity: int = panel.rows_per_page
	for count: int in [0, 1, capacity, capacity + 1]:
		panel.build(table(count), host.label)
		panel.fit_area(Vector2(400, 400))
		assert_eq(panel.page_count(), 2 if count > capacity else 1, str(count))
		assert_eq(panel.buttons.size(), mini(count, capacity), str(count))
		panel.turn_page(-1)
		assert_eq(panel.page, 0)
		if count > capacity:
			panel.turn_page(1)
			assert_eq(panel.buttons.size(), 1)
			var answers: Array[Choice] = []
			panel.answered.connect(func(choice: Choice) -> void: answers.append(choice))
			await RealInput.press(self, panel.buttons[0])
			assert_eq(answers[0].value, 500 + capacity)
		panel.turn_page(999)
		assert_eq(panel.page, panel.page_count() - 1)


## ACC-M13-INPUT-C13
func test_info_window_can_browse_long_fields_without_answering() -> void:
	var info: InfoPanelSpec = InfoPanelSpec.new()
	info.title = TextRef.ui("test")
	var long_value: String = "超长人物字段用于窄窗口完整信息读取".repeat(8)
	info.fields = [{"label": TextRef.ui("caption"), "value": TextRef.of(StringName(long_value))}]
	open(info)
	await settle()
	assert_true(host._table_panel is InfoWindow)
	var panel: ListPanel = host._table_panel
	panel.buttons[0].grab_focus()
	await press(&"controller", JOY_BUTTON_A)
	assert_null(response)
	assert_true(host.active)
	assert_string_contains(panel.selected_text.text, long_value)
	await press(&"controller", JOY_BUTTON_B)
	assert_not_null(response)
	if response != null:
		assert_true(response.cancelled)


## ACC-M13-INPUT-C14
func test_menu_subclasses_dispatch_without_replacing_save_slot_list() -> void:
	var menus: Array[MenuSpec] = [
		table(1), ItemMenuSpec.new(), InfoPanelSpec.new(), SaveMenuSpec.new()
	]
	for menu: MenuSpec in menus:
		menu.title = TextRef.ui("test")
		response = null
		open(menu)
		await settle()
		if menu is SaveMenuSpec:
			assert_true(host._slot_list is SaveSlotList)
			assert_null(host._table_panel)
		elif menu is InfoPanelSpec:
			assert_true(host._table_panel is InfoWindow)
			assert_null(host._slot_list)
		elif menu is ItemMenuSpec:
			assert_true(host._table_panel is ItemPicker)
			assert_null(host._slot_list)
		else:
			assert_true(host._table_panel is ListPanel)
			assert_false(host._table_panel is ItemPicker)
			assert_null(host._slot_list)
		host.cancel()
		await settle()


## ACC-M13-INPUT-C15
func test_page_keys_controller_wheel_and_touch_swipe_never_submit_rows() -> void:
	open(table(40))
	await settle()
	var panel: ListPanel = host._table_panel
	assert_gt(panel.page_count(), 2)
	await press(&"keyboard", KEY_PAGEDOWN)
	assert_eq(panel.page, 1)
	await press(&"controller", JOY_BUTTON_RIGHT_SHOULDER)
	assert_eq(panel.page, 2)
	await press(&"mouse", MOUSE_BUTTON_WHEEL_UP, panel)
	assert_eq(panel.page, 1)
	var begin: Vector2 = panel.get_global_rect().get_center() + Vector2(0, 50)
	for down: bool in [true, false]:
		var touch: InputEventScreenTouch = InputEventScreenTouch.new()
		touch.index = 0
		touch.position = begin if down else begin - Vector2(0, 100)
		touch.pressed = down
		get_viewport().push_input(touch, true)
		await get_tree().process_frame
	assert_eq(panel.page, 2)
	assert_null(response, "翻页与触摸滑动均不可误选物品")
	assert_true(host.active)


## ACC-M13-INPUT-C16
func test_disabled_first_last_and_all_rows_are_skipped() -> void:
	var spec: TableMenuSpec = table(4)
	spec.options[0].enabled = false
	spec.options[3].enabled = false
	open(spec)
	await settle()
	var panel: ListPanel = host._table_panel
	await press(&"controller", JOY_BUTTON_DPAD_DOWN)
	assert_same(get_viewport().gui_get_focus_owner(), panel.buttons[2])
	await press(&"keyboard", KEY_DOWN)
	assert_not_same(get_viewport().gui_get_focus_owner(), panel.buttons[0])
	assert_not_same(get_viewport().gui_get_focus_owner(), panel.buttons[3])
	host.cancel()
	response = null
	for option: MenuOption in spec.options:
		option.enabled = false
	open(spec)
	await settle()
	await press(&"keyboard", KEY_SPACE)
	assert_null(response)
	assert_true(host.active)


## ACC-M13-INPUT-C17
func test_item_details_and_actions_share_one_choose_without_extra_answer() -> void:
	var spec: ItemMenuSpec = ItemMenuSpec.new()
	spec.title = TextRef.ui("test")
	spec.options = [MenuOption.make(0, TextRef.ui("equip")), MenuOption.make(1, TextRef.ui("use"))]
	spec.cells = [[TextRef.ui("equip")], [TextRef.ui("use")]]
	spec.fields = [{"label": TextRef.of(&"详情"), "value": TextRef.of(&"物品只读详情")}]
	var requests: Array[MenuSpec] = []
	host.menu_requested.connect(func(menu: MenuSpec) -> void: requests.append(menu))
	open(spec)
	await settle()
	assert_eq(requests.size(), 1, "详情必须随MENU33同一次choose显示")
	assert_same(requests[0], spec)
	assert_true(host._table_panel is ItemPicker)
	var visible_details: bool = false
	for node: Node in host._table_panel.find_children("*", "Label", true, false):
		var caption: Label = node as Label
		if caption.text.contains("物品只读详情"):
			visible_details = caption.is_visible_in_tree()
	assert_true(visible_details)
	assert_null(response)
	assert_true(host.active)
	await press(&"keyboard", KEY_SPACE)
	assert_not_null(response)
	if response != null:
		assert_eq(response.value, 0)
	assert_eq(requests.size(), 1)
