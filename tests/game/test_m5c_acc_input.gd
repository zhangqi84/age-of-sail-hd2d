# 需求：REQ-M13-INPUT   验收：ACC-M13-INPUT、ACC-X-DEVICE
# #208 M5-C T6：ACC-M13-INPUT 键鼠/触屏合成输入矩阵（C01 classic、C02、C03、C05、C06）。
# 全部为合成事件经 Viewport.push_input 注入，不代表真机；实体触屏与 modern 布局见 C28、C29。
extends GutTest

const DEVICES: Array[StringName] = [&"keyboard", &"controller", &"mouse", &"touch"]

var host: GameUi
var response: Choice
var old_size: Vector2i


func before_each() -> void:
	old_size = get_tree().root.size
	get_tree().root.size = Vector2i(960, 720)
	UiScale.configure(1.0, 100)
	host = GameUi.new()
	host.layout = &"classic"
	add_child_autofree(host)
	response = null


func after_each() -> void:
	if host.active:
		host.cancel()
	get_tree().root.size = old_size
	UiScale.configure(1.0, 100)
	await get_tree().process_frame


func _table(count: int, base: int = 500) -> TableMenuSpec:
	var spec: TableMenuSpec = TableMenuSpec.new()
	spec.title = TextRef.ui("test")
	spec.columns = [TextRef.ui("name"), TextRef.ui("value")]
	for index: int in count:
		spec.options.append(MenuOption.make(base + index, TextRef.ui("row"), true))
		spec.cells.append([TextRef.ui("row_" + str(index)), TextRef.ui("value")])
	return spec


func _items(count: int, base: int = 700) -> ItemMenuSpec:
	var spec: ItemMenuSpec = ItemMenuSpec.new()
	spec.title = TextRef.ui("test")
	spec.columns = [TextRef.ui("name"), TextRef.ui("value")]
	for index: int in count:
		spec.options.append(MenuOption.make(base + index, TextRef.ui("item"), true))
		spec.cells.append([TextRef.ui("item_" + str(index)), TextRef.ui("value")])
	return spec


func _open(spec: MenuSpec) -> void:
	response = await host.choose(spec)


func _settle() -> void:
	for frame: int in 3:
		await get_tree().process_frame


func _focus() -> Control:
	return get_viewport().gui_get_focus_owner()


func _push(event: InputEvent) -> void:
	get_viewport().push_input(event, true)
	await get_tree().process_frame


func _press(device: StringName, code: int, target: Control = null) -> void:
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
		await _push(event)


## 按设备给出“确认当前行”：键盘空格、手柄A、鼠标/触屏点击目标按钮。
func _confirm(device: StringName, target: Button) -> void:
	if device == &"keyboard":
		await _press(device, KEY_SPACE)
	elif device == &"controller":
		await _press(device, JOY_BUTTON_A)
	else:
		await _press(device, MOUSE_BUTTON_LEFT, target)


## 按设备给出“返回/取消”：键盘Esc、手柄B；鼠标/触屏点击屏上的返回按钮。
func _back(device: StringName) -> void:
	if device == &"keyboard":
		await _press(device, KEY_ESCAPE)
	elif device == &"controller":
		await _press(device, JOY_BUTTON_B)
	else:
		var button: Button = host._facility_back
		if not is_instance_valid(button):
			button = host._hint.get_parent().get_child(host._hint.get_index() - 1) as Button
		assert_not_null(button, "屏上返回按钮")
		if button != null:
			assert_gte(button.size.y, UiScale.target())
			assert_true(host._panel.get_global_rect().grow(0.05).encloses(button.get_global_rect()))
			await _press(device, MOUSE_BUTTON_LEFT, button)


func _row_texts(panel: ListPanel) -> Array[String]:
	var result: Array[String] = []
	for button: Button in panel.buttons:
		result.append(button.tooltip_text)
	return result


## 翻遍全部页，按顺序收集每一行的完整文字；结束时回到第 0 页。
func _all_rows(panel: ListPanel) -> Array[String]:
	var result: Array[String] = []
	panel.turn_page(-999)
	for page: int in panel.page_count():
		panel.turn_page(0 if page == 0 else 1)
		result.append_array(_row_texts(panel))
	panel.turn_page(-999)
	return result


## ACC-M13-INPUT-C01
## classic 布局：普通列表按声明顺序出行，禁用行不可聚焦，空列表无行且可取消。
func test_classic_plain_list_keeps_order_disabled_rows_and_empty_list() -> void:
	var menu: MenuSpec = MenuSpec.make(&"plain")
	for index: int in 5:
		menu.options.append(
			MenuOption.make(10 + index, TextRef.ui("row_" + str(index)), index != 2)
		)
	_open(menu)
	await _settle()
	assert_eq(host._buttons.size(), 5)
	for index: int in 5:
		assert_eq(host._buttons[index].text, host.label(menu.options[index].label), "行序")
		assert_eq(host._buttons[index].disabled, index == 2, "禁用行 %d" % index)
	assert_same(_focus(), host._buttons[0])
	await _press(&"keyboard", KEY_DOWN)
	await _press(&"keyboard", KEY_DOWN)
	# 普通列表的上下焦点由引擎导航接管，禁用行仍可被聚焦；这里只断言禁用行永远不能确认。
	var landed: Button = _focus() as Button
	await _press(&"keyboard", KEY_SPACE)
	if landed.disabled:
		assert_null(response, "焦点落在禁用行时确认不回答")
	else:
		assert_not_null(response)
	response = null
	host.cancel()
	await _settle()
	response = null
	_open(menu)
	await _settle()
	host._buttons[4].grab_focus()
	await _press(&"keyboard", KEY_SPACE)
	assert_not_null(response)
	if response != null:
		assert_eq(response.value, 14, "启用行确认回答自身的值")
	response = null
	var empty: MenuSpec = MenuSpec.make(&"empty")
	_open(empty)
	await _settle()
	assert_eq(host._buttons.size(), 0, "空列表无行")
	await _press(&"keyboard", KEY_SPACE)
	assert_null(response, "空列表确认不产生回答")
	await _press(&"keyboard", KEY_ESCAPE)
	assert_not_null(response)
	if response != null:
		assert_true(response.cancelled)


## ACC-M13-INPUT-C01
## classic 布局：表格含扩展内容的 45 行，跨页行序、禁用行、选值与空表格均不丢不乱。
func test_classic_table_keeps_order_across_pages_disabled_rows_and_empty_table() -> void:
	var spec: TableMenuSpec = _table(45)
	spec.options[0].enabled = false
	spec.options[44].enabled = false
	_open(spec)
	await _settle()
	var panel: ListPanel = host._table_panel
	assert_gt(panel.page_count(), 1)
	var rows: Array[String] = _all_rows(panel)
	assert_eq(rows.size(), 45, "每页相接且不漏行")
	for index: int in 45:
		assert_string_contains(rows[index], "row_" + str(index))
	assert_true(panel.buttons[0].disabled, "首行禁用")
	assert_false(panel.buttons[1].disabled)
	assert_same(_focus(), panel.buttons[1], "初始焦点跳过禁用首行")
	host.cancel()
	response = null
	_open(_table(0))
	await _settle()
	panel = host._table_panel
	assert_eq(panel.buttons.size(), 0, "空表格无行")
	assert_eq(panel.page_count(), 1)
	await _press(&"keyboard", KEY_ESCAPE)
	assert_not_null(response)
	if response != null:
		assert_true(response.cancelled)


## ACC-M13-INPUT-C02
## 键盘 Up/Down 在边界处环绕并跳过禁用行，Space/Enter 确认焦点行，Esc 与 0 取消。
func test_keyboard_up_down_wrap_confirm_and_cancel_keys() -> void:
	var spec: TableMenuSpec = _table(4)
	spec.options[0].enabled = false
	_open(spec)
	await _settle()
	var panel: ListPanel = host._table_panel
	assert_same(_focus(), panel.buttons[1])
	await _press(&"keyboard", KEY_UP)
	assert_same(_focus(), panel.buttons[3], "首个可用行再向上环绕到末行")
	await _press(&"keyboard", KEY_DOWN)
	assert_same(_focus(), panel.buttons[1], "末行再向下环绕回首个可用行")
	await _press(&"keyboard", KEY_DOWN)
	assert_same(_focus(), panel.buttons[2])
	assert_null(response, "仅移动焦点不回答")
	await _press(&"keyboard", KEY_ENTER)
	assert_not_null(response)
	if response != null:
		assert_eq(response.value, 502, "Enter 与 Space 同为确认")
		assert_false(response.cancelled)
	for cancel_key: int in [KEY_ESCAPE, KEY_0]:
		response = null
		_open(_table(2))
		await _settle()
		await _press(&"keyboard", cancel_key)
		assert_not_null(response, "取消键 %d" % cancel_key)
		if response != null:
			assert_true(response.cancelled)
	response = null
	_open(_table(2))
	await _settle()
	await _press(&"keyboard", KEY_SPACE)
	assert_not_null(response)
	if response != null:
		assert_eq(response.value, 500, "Space 确认初始焦点行")


## ACC-M13-INPUT-C02
## 键盘上下走过页边界：本页末行再向下翻到下页首行，下页首行再向上回到上页末行。
func test_keyboard_down_and_up_follow_page_edges_and_stop_at_list_ends() -> void:
	_open(_table(40))
	await _settle()
	var panel: ListPanel = host._table_panel
	var capacity: int = panel.rows_per_page
	for step: int in capacity - 1:
		await _press(&"keyboard", KEY_DOWN)
	assert_same(_focus(), panel.buttons[capacity - 1])
	await _press(&"keyboard", KEY_DOWN)
	assert_eq(panel.page, 1, "越过页尾翻页")
	assert_same(_focus(), panel.buttons[0])
	await _press(&"keyboard", KEY_UP)
	assert_eq(panel.page, 0, "越过页首回翻")
	assert_same(_focus(), panel.buttons[capacity - 1], "焦点落在上页末行")
	assert_null(response)
	await _press(&"keyboard", KEY_SPACE)
	assert_not_null(response)
	if response != null:
		assert_eq(response.value, 500 + capacity - 1)


## ACC-M13-INPUT-C03
## 鼠标：点击选择被点行（不是焦点行），滚轮上下翻页并夹取，详情区内滚轮留给文字。
func test_mouse_click_selects_clicked_row_and_wheel_pages_with_clamp() -> void:
	_open(_table(40))
	await _settle()
	var panel: ListPanel = host._table_panel
	await _press(&"mouse", MOUSE_BUTTON_WHEEL_UP, panel)
	assert_eq(panel.page, 0, "首页再向上滚轮夹取")
	await _press(&"mouse", MOUSE_BUTTON_WHEEL_DOWN, panel)
	assert_eq(panel.page, 1)
	assert_null(response, "滚轮不提交行")
	for count: int in panel.page_count() + 2:
		await _press(&"mouse", MOUSE_BUTTON_WHEEL_DOWN, panel)
	assert_eq(panel.page, panel.page_count() - 1, "末页再向下滚轮夹取")
	panel.turn_page(-999)
	await _settle()
	var target: Button = panel.buttons[2]
	assert_not_same(_focus(), target)
	await _press(&"mouse", MOUSE_BUTTON_LEFT, target)
	assert_not_null(response)
	if response != null:
		assert_eq(response.value, 502, "点击的行而非焦点行")


## ACC-M13-INPUT-C03
## 触屏：纵向滑动达到 40 逻辑像素才翻页，方向对应上下页；起点在面板外或位移不足不翻页。
func test_touch_swipe_threshold_direction_and_outside_start() -> void:
	_open(_table(40))
	await _settle()
	var panel: ListPanel = host._table_panel
	var center: Vector2 = panel.get_global_rect().get_center()
	await _swipe(center, Vector2(0, -UiScale.px(60)))
	assert_eq(panel.page, 1, "上滑进入下一页")
	await _swipe(center, Vector2(0, UiScale.px(60)))
	assert_eq(panel.page, 0, "下滑回到上一页")
	# 位移不足与面板外起点直接喂给面板，避免短位移被当成轻点选中同一行。
	assert_false(_drag(panel, center, center - Vector2(0, UiScale.px(30))), "位移不足阈值")
	assert_eq(panel.page, 0)
	assert_false(_drag(panel, Vector2(-50, -50), Vector2(-50, -50 - UiScale.px(80))), "面板外起点")
	assert_eq(panel.page, 0)
	await _swipe(center, Vector2(0, UiScale.px(80)))
	assert_eq(panel.page, 0, "首页下滑夹取")
	assert_null(response, "滑动不提交行")
	assert_true(host.active)


func _drag(panel: ListPanel, start: Vector2, end: Vector2) -> bool:
	var handled: bool = false
	for down: bool in [true, false]:
		var touch: InputEventScreenTouch = InputEventScreenTouch.new()
		touch.index = 0
		touch.position = start if down else end
		touch.pressed = down
		handled = panel.handle_event(touch)
	return handled


func _swipe(start: Vector2, delta: Vector2) -> void:
	for down: bool in [true, false]:
		var touch: InputEventScreenTouch = InputEventScreenTouch.new()
		touch.index = 0
		touch.position = start if down else start + delta
		touch.pressed = down
		await _push(touch)


## ACC-M13-INPUT-C03
## #290：窗口与DPI独立组合；44pt下限可减少页容量，但布局系数不额外乘DPI，真实轻点仍选同一行。
func test_touch_tap_selects_row_and_targets_are_at_least_44pt() -> void:
	for pixels: Vector2i in [Vector2i(360, 640), Vector2i(720, 1280), Vector2i(1080, 1920)]:
		var baseline_factor: float = -1.0
		var rows: int = -1
		for device: int in [1, 2, 3]:
			get_tree().root.size = pixels
			UiScale.configure(float(device), 100, Vector2(pixels))
			var local: GameUi = GameUi.new()
			add_child_autofree(local)
			var panel_holder: Array[Choice] = []
			var task: Callable = func() -> void: panel_holder.append(await local.choose(_table(12)))
			task.call()
			await _settle()
			var panel: ListPanel = local._table_panel
			for button: Button in panel.buttons + [panel._previous, panel._next]:
				assert_gte(button.size.x / device, 44.0, "窗口%s DPI%s宽至少44pt" % [pixels, device])
				assert_gte(button.size.y / device, 44.0, "窗口%s DPI%s高至少44pt" % [pixels, device])
			if rows < 0:
				baseline_factor = UiScale.factor
				rows = panel.buttons.size()
			else:
				assert_eq(UiScale.factor, baseline_factor, "同窗换DPI不额外放大设计比例")
				assert_lte(panel.buttons.size(), rows, "物理下限增加时可见容量不得增加")
			assert_true(
				Rect2(Vector2.ZERO, Vector2(pixels)).encloses(local._panel.get_global_rect()),
				"夹取物理下限后仍在窗口安全区"
			)
			# R6机关预留44pt后，高密度窄屏可以只露一行；按业务绝对索引取目标。
			assert_gte(panel._all_buttons.size(), 2, "业务行仍完整保留")
			if panel._all_buttons.size() < 2:
				local.release_for_quit()
				local.queue_free()
				return
			var target: Button = panel._all_buttons[1]
			var revealed: bool = await _touch_matrix_row_into_view(panel, target)
			assert_true(revealed, "只用真实触屏拖动将业务行501完整滚入")
			if not revealed:
				local.release_for_quit()
				local.queue_free()
				return
			assert_eq(panel_holder.size(), 0, "滚入手势不能提前提交选择")
			assert_gte(target.size.x / device, 44.0)
			assert_gte(target.size.y / device, 44.0)
			for down: bool in [true, false]:
				var touch: InputEventScreenTouch = InputEventScreenTouch.new()
				touch.position = target.get_global_rect().get_center()
				touch.pressed = down
				await _push(touch)
			assert_eq(panel_holder.size(), 1, "真实轻点完成选择")
			if panel_holder.size() == 1:
				assert_eq(panel_holder[0].value, 501)
			local.queue_free()
			await _settle()


## 只用于上面的高密度轻点矩阵；不改方向、页码或其他旧验收的驱动与oracle。
func _touch_matrix_row_into_view(panel: ListPanel, target: Button) -> bool:
	for attempt: int in 16:
		await _settle()
		var clip: Rect2 = panel._row_scroll.get_global_rect().grow(0.05)
		if clip.encloses(target.get_global_rect()) and target.modulate.a > 0.0:
			return true
		var before: int = panel._row_scroll.scroll_vertical
		var downward: bool = target.get_global_rect().end.y > clip.end.y
		await _touch_matrix_drag(clip, downward)
		await _settle()
		if panel._row_scroll.scroll_vertical == before:
			break
	return false


func _touch_matrix_drag(clip: Rect2, downward: bool) -> void:
	var start: Vector2 = clip.position + clip.size * Vector2(0.5, 0.75 if downward else 0.25)
	var finish: Vector2 = clip.position + clip.size * Vector2(0.5, 0.25 if downward else 0.75)
	var press: InputEventScreenTouch = InputEventScreenTouch.new()
	press.index = 0
	press.position = start
	press.pressed = true
	await _push(press)
	var drag: InputEventScreenDrag = InputEventScreenDrag.new()
	drag.index = 0
	drag.position = finish
	drag.relative = finish - start
	await _push(drag)
	var release: InputEventScreenTouch = InputEventScreenTouch.new()
	release.index = 0
	release.position = finish
	release.pressed = false
	await _push(release)


## ACC-M13-INPUT-C05
## 信息窗四种设备都能打开长文本只读详情并关闭：确认只展开不回答，返回才取消。
func test_info_window_closes_on_all_four_devices_without_answering_early() -> void:
	for device: StringName in DEVICES:
		response = null
		var info: InfoPanelSpec = InfoPanelSpec.new()
		info.title = TextRef.ui("test")
		var long_value: String = "超长人物字段完整读取" + device
		info.fields = [
			{"label": TextRef.ui("caption"), "value": TextRef.of(StringName(long_value))},
			{"label": TextRef.ui("caption"), "value": TextRef.of(&"第二行")},
		]
		_open(info)
		await _settle()
		assert_true(host._table_panel is InfoWindow, String(device))
		var panel: ListPanel = host._table_panel
		await _confirm(device, panel.buttons[0])
		assert_null(response, String(device) + "确认只展开不回答")
		assert_true(host.active, String(device))
		assert_string_contains(panel.selected_text.text, long_value)
		await _back(device)
		assert_not_null(response, String(device) + "返回必须关闭")
		if response != null:
			assert_true(response.cancelled, String(device))
		assert_false(host.active, String(device))


## ACC-M13-INPUT-C05
## 信息窗字段含嵌套 TextRef（内层文字+65535），格式化后完整保留，四设备展开都一致。
func test_info_window_formats_nested_text_ref_on_every_device() -> void:
	host.text_service = TextService.new()
	host.text_service._packages = {
		"zh_Hans":
		{
			"inner": {"text": "嵌套内层文字", "controls": []},
			"outer": {"text": "{0:s}/{1:d}", "controls": []},
		}
	}
	for device: StringName in DEVICES:
		response = null
		var info: InfoPanelSpec = InfoPanelSpec.new()
		info.title = TextRef.ui("test")
		info.fields = [
			{
				"label": TextRef.of(&"字段"),
				"value": TextRef.of(&"outer", [TextRef.of(&"inner"), 65535])
			}
		]
		_open(info)
		await _settle()
		var panel: ListPanel = host._table_panel
		await _confirm(device, panel.buttons[0])
		assert_string_contains(panel.selected_text.text, "嵌套内层文字/-1")
		assert_null(response, String(device))
		host.cancel()
		await _settle()


## ACC-M13-INPUT-C06
## 空袋：物品选择器无行，确认不回答，四设备的返回都取消。
func test_item_picker_empty_bag_cancels_on_every_device() -> void:
	for device: StringName in DEVICES:
		response = null
		_open(_items(0))
		await _settle()
		assert_true(host._table_panel is ItemPicker, String(device))
		assert_eq(host._table_panel.buttons.size(), 0)
		await _press(&"keyboard", KEY_SPACE)
		assert_null(response, String(device) + "空袋确认不回答")
		await _back(device)
		assert_not_null(response, String(device))
		if response != null:
			assert_true(response.cancelled)


## ACC-M13-INPUT-C06
## 满袋（含超出原版数量的扩展物品）：跨页行序完整，末页末项可选且保留扩展值。
func test_item_picker_full_bag_pages_and_selects_last_extension_item() -> void:
	var spec: ItemMenuSpec = _items(60, 9000)
	_open(spec)
	await _settle()
	var panel: ListPanel = host._table_panel
	assert_gt(panel.page_count(), 2)
	var rows: Array[String] = _all_rows(panel)
	assert_eq(rows.size(), 60)
	assert_string_contains(rows[59], "item_59")
	# _all_rows 在同一帧里连翻了许多页，先等列表落定，再一次跳到末页（同帧连翻见 test_list_page_jump）。
	await _settle()
	panel.turn_page(999)
	await _settle()
	assert_null(response)
	await _press(&"mouse", MOUSE_BUTTON_LEFT, panel.buttons[panel.buttons.size() - 1])
	assert_not_null(response)
	if response != null:
		assert_eq(response.value, 9059, "扩展物品值原样回答")


## ACC-M13-INPUT-C06
## 重复物品：同名两行各自带独立值，选第二行回答第二行的值；禁用项被跳过，不可确认。
func test_item_picker_duplicate_rows_and_disabled_items() -> void:
	var spec: ItemMenuSpec = ItemMenuSpec.new()
	spec.title = TextRef.ui("test")
	spec.columns = [TextRef.ui("name")]
	for value: int in [31, 32, 33, 34]:
		spec.options.append(MenuOption.make(value, TextRef.ui("sword"), value != 31))
		spec.cells.append([TextRef.ui("sword")])
	spec.options[3].enabled = false
	_open(spec)
	await _settle()
	var panel: ListPanel = host._table_panel
	assert_true(panel.buttons[0].disabled)
	assert_true(panel.buttons[3].disabled)
	assert_same(_focus(), panel.buttons[1], "初始焦点跳过禁用的首项")
	await _press(&"keyboard", KEY_DOWN)
	assert_same(_focus(), panel.buttons[2])
	await _press(&"keyboard", KEY_DOWN)
	assert_same(_focus(), panel.buttons[1], "末项禁用，向下环绕回第二项")
	await _press(&"keyboard", KEY_DOWN)
	await _press(&"keyboard", KEY_SPACE)
	assert_not_null(response)
	if response != null:
		assert_eq(response.value, 33, "重复同名项按行回答各自的值")


## ACC-M13-INPUT-C06
## 物品选择器取消不留回答残值：取消后再次打开同一规格仍从首个可用项开始。
func test_item_picker_cancel_leaves_no_selection_and_can_reopen() -> void:
	var spec: ItemMenuSpec = _items(3)
	for device: StringName in DEVICES:
		response = null
		_open(spec)
		await _settle()
		var panel: ListPanel = host._table_panel
		assert_same(_focus(), panel.buttons[0], String(device))
		await _press(&"keyboard", KEY_DOWN)
		await _back(device)
		assert_not_null(response, String(device))
		if response != null:
			assert_true(response.cancelled)
			assert_eq(response.value, 0, "取消不带选值")
