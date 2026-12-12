# 需求：REQ-M13-INPUT   验收：ACC-M13-INPUT、ACC-X-DEVICE
extends GutTest


## 海上奇异事件插图的替身：任何 ID 都给一张 2×2 贴图。
class PictureArt:
	extends ArtResolver

	func resolve(_id: StringName, _art_set: StringName = &"classic") -> Resource:
		return ImageTexture.create_from_image(Image.create(2, 2, false, Image.FORMAT_RGBA8))


var _original_window_size: Vector2i


func before_each() -> void:
	GameInputActions.register()
	_original_window_size = get_window().size
	get_window().size = Vector2i(1280, 720)
	await get_tree().process_frame
	await get_tree().process_frame


func after_each() -> void:
	get_window().size = _original_window_size
	UiScale.configure(1.0, 100)
	await get_tree().process_frame


class AlternativeSeaView:
	extends SeaViewBase
	var info_requests: int = 0

	func request_info() -> void:
		info_requests += 1


func _label(ref: TextRef) -> String:
	return String(ref.id)


func _table() -> TableMenuSpec:
	var spec: TableMenuSpec = TableMenuSpec.new()
	spec.columns = [TextRef.ui("name"), TextRef.ui("value")]
	for index: int in 20:
		spec.options.append(MenuOption.make(index, TextRef.ui("row"), index != 0))
		spec.cells.append([TextRef.ui("name"), TextRef.ui("value")])
	return spec


func _assert_cells_dimmed(panel: ListPanel) -> void:
	panel.fit_area(Vector2(480, 600))
	assert_true(panel.buttons[0].disabled)
	assert_false(panel.buttons[1].disabled)
	var disabled_cells: Control = panel.buttons[0].get_child(0) as Control
	var enabled_cells: Control = panel.buttons[1].get_child(0) as Control
	for index: int in disabled_cells.get_child_count():
		var disabled_label: Label = disabled_cells.get_child(index) as Label
		var enabled_label: Label = enabled_cells.get_child(index) as Label
		assert_eq(disabled_label.get_theme_color("font_color"), UiSkinHd.DISABLED)
		assert_ne(enabled_label.get_theme_color("font_color"), UiSkinHd.DISABLED, "可用行不是禁用灰")
		assert_eq(disabled_cells.modulate, Color.WHITE, "不用乘暗把灰字改为另一种颜色")


func test_disabled_list_and_item_cells_are_visibly_dimmed() -> void:
	var list: ListPanel = ListPanel.new()
	add_child_autofree(list)
	list.build(_table(), _label)
	_assert_cells_dimmed(list)
	var items: ItemPicker = ItemPicker.new()
	add_child_autofree(items)
	items.build(_table(), _label)
	_assert_cells_dimmed(items)


func test_item_details_reduce_page_capacity_and_keep_wheel_scroll() -> void:
	var plain: ItemPicker = ItemPicker.new()
	var details: ItemPicker = ItemPicker.new()
	add_child_autofree(plain)
	add_child_autofree(details)
	plain.build(_table(), _label)
	var spec: ItemMenuSpec = ItemMenuSpec.new()
	var source: TableMenuSpec = _table()
	spec.options = source.options
	spec.cells = source.cells
	spec.columns = source.columns
	for index: int in 4:
		spec.fields.append({"label": TextRef.ui("caption"), "value": TextRef.ui("details")})
	details.build(spec, _label)
	await get_tree().process_frame
	plain.fit_area(Vector2(480, 600))
	details.fit_area(Vector2(480, 600))
	assert_lt(details.rows_per_page, plain.rows_per_page)
	var wheel: InputEventMouseButton = InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	wheel.position = (details.get_child(0) as Control).get_global_rect().get_center()
	assert_false(details.handle_event(wheel), "详情区滚轮交给实际ScrollContainer，不吞掉")
	assert_eq(details.page, 0)


func test_information_window_has_one_close_action() -> void:
	var host: GameUi = GameUi.new()
	host.text_service = TextService.new()
	add_child_autofree(host)
	_show_information(host)
	for frame: int in 3:
		await get_tree().process_frame
	var actions: int = 0
	# 复合菜单的唯一返回是固定页脚，不再挤进内层列表。
	for column: Control in [host._list, host._menu_column]:
		for child: Node in column.get_children():
			if child is Button:
				actions += 1
	assert_eq(actions, 1, "InfoWindow只保留一个关闭按钮")
	var back: Button = host._facility_back
	assert_not_null(back, "真实固定关闭页脚")
	var answers: Array[Choice] = []
	host.answered.connect(func(choice: Choice) -> void: answers.append(choice))
	assert_true(answers.is_empty(), "打开信息窗不能提前回答")
	if back != null:
		assert_same(back.get_parent(), host._menu_column)
		assert_gte(back.size.y, UiScale.target())
		assert_true(host._panel.get_global_rect().grow(0.05).encloses(back.get_global_rect()))
		assert_true(
			get_viewport().get_visible_rect().grow(0.05).encloses(back.get_global_rect()),
			"原生关闭按钮完整位于实际视口内"
		)
		for down: bool in [true, false]:
			var mouse: InputEventMouseButton = InputEventMouseButton.new()
			mouse.button_index = MOUSE_BUTTON_LEFT
			mouse.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
			mouse.position = back.get_global_rect().get_center()
			mouse.global_position = mouse.position
			mouse.pressed = down
			get_viewport().push_input(mouse, true)
			await get_tree().process_frame
	assert_eq(answers.size(), 1, "真实点击唯一关闭按钮只回答一次")
	if not answers.is_empty():
		assert_true(answers[0].cancelled)
		assert_eq(answers[0].value, 0, "关闭只取消，不携带选值")
	assert_false(host.active)


func _show_information(host: GameUi) -> void:
	var spec: InfoPanelSpec = InfoPanelSpec.new()
	spec.title = TextRef.ui("information")
	spec.fields = [{"value": TextRef.ui("value")}]
	await host.choose(spec)


func test_information_coordinator_accepts_alternative_sea_view() -> void:
	var host: GameUi = GameUi.new()
	var box: GameTextBox = GameTextBox.new()
	var coordinator: GameUiCoordinator = GameUiCoordinator.new()
	var view: AlternativeSeaView = AlternativeSeaView.new()
	add_child_autofree(host)
	add_child_autofree(box)
	add_child_autofree(coordinator)
	add_child_autofree(view)
	coordinator.ui = host
	coordinator.text_box = box
	coordinator.view = view
	coordinator._request_information()
	assert_eq(view.info_requests, 1, "公开SeaViewBase入口，不能依赖classic.controls")
	host.active = true
	coordinator._request_information()
	assert_eq(view.info_requests, 1)
	host.active = false
	box.active = true
	coordinator._request_information()
	assert_eq(view.info_requests, 1)


## #326：海上 Shift+=（美式键盘的 +）按原版侧栏第11行打开MENU28，提交command，不再诊断。
func test_shift_equals_submits_menu28_command_at_sea() -> void:
	Diagnostics.clear()
	var controls: TravelInput = TravelInput.new()
	controls.sea = true
	add_child_autofree(controls)
	watch_signals(controls)
	var key: InputEventKey = InputEventKey.new()
	key.keycode = KEY_EQUAL
	key.shift_pressed = true
	key.pressed = true
	controls.waiting = true
	controls._unhandled_input(key)
	assert_signal_emitted_with_parameters(controls, "answered", [&"command", 0])
	var codes: Array[StringName] = []
	for entry: Dictionary in Diagnostics.history():
		codes.append(entry.code)
	assert_does_not_have(codes, &"voyage.menu28_unwired")
