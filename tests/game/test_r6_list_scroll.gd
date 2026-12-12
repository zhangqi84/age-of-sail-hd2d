# 需求：REQ-M13-INPUT 验收：ACC-M13-INPUT、ACC-M07-SUMMARY、ACC-X-SAVE-RECOVER、ACC-X-DEVICE
# #299：表格、只读信息与存档槽均使用真实整行滚动；保留业务选择值和旧分页视图。
extends HdReleaseTest

var _original_window_size: Vector2i


func before_each() -> void:
	await super.before_each()
	GameInputActions.register()
	_original_window_size = get_window().size
	get_window().size = Vector2i(1280, 720)
	await wait_process_frames(2)


func after_each() -> void:
	get_window().size = _original_window_size
	UiScale.configure(1.0, 100)
	await wait_process_frames(2)
	await super.after_each()


func _label(ref: TextRef) -> String:
	return String(ref.id)


func _table() -> TableMenuSpec:
	var spec: TableMenuSpec = TableMenuSpec.new()
	spec.columns = [TextRef.ui("name")]
	for index: int in 18:
		spec.options.append(MenuOption.make(700 + index, TextRef.ui("row"), index != 2))
		spec.cells.append([TextRef.ui("row")])
	return spec


func _row_scroll(panel: Control) -> ScrollContainer:
	var viewport: ScrollContainer = (
		panel.get_node_or_null("RowsFrame/RowsScroll") as ScrollContainer
	)
	assert_not_null(viewport, "整行列表必须有真实RowsScroll，而非销毁重建当前页")
	return viewport


func test_table_uses_shared_controller_and_keeps_original_values_after_page_turn() -> void:
	var panel: ListPanel = ListPanel.new()
	add_child_autofree(panel)
	panel.build(_table(), _label)
	panel.fit_area(Vector2(480, 360))
	await wait_process_frames(5)
	var viewport: ScrollContainer = _row_scroll(panel)
	if viewport == null:
		return
	assert_eq(viewport.vertical_scroll_mode, ScrollContainer.SCROLL_MODE_SHOW_NEVER)
	var rows: VBoxContainer = viewport.get_child(0) as VBoxContainer
	assert_eq(rows.get_child_count(), 18, "所有业务行常驻同一滚动内容")
	var controller: FrameScrollController = panel.get_node_or_null("RowsFrame/FrameScroll")
	assert_not_null(controller)
	if controller == null:
		return
	assert_true(controller.down.visible)
	assert_false(controller.up.visible and not controller.up.disabled)
	var answers: Array[Choice] = []
	panel.answered.connect(func(choice: Choice) -> void: answers.append(choice))
	panel.turn_page(1)
	await wait_process_frames(3)
	await RealInput.press(self, panel.buttons[0])
	assert_eq(answers[0].value, 700 + panel.page * panel.rows_per_page)
	var last: Button = rows.get_child(17) as Button
	last.grab_focus()
	await wait_process_frames(3)
	assert_true(viewport.get_global_rect().grow(0.05).encloses(last.get_global_rect()))
	for row: Control in controller.rows():
		if row.modulate.a > 0:
			assert_true(viewport.get_global_rect().grow(0.05).encloses(row.get_global_rect()))


func test_save_slots_use_same_whole_row_scroll_without_changing_slot_choice() -> void:
	var panel: SaveSlotList = SaveSlotList.new()
	add_child_autofree(panel)
	var spec: SaveMenuSpec = SaveMenuSpec.new()
	for index: int in 18:
		spec.options.append(MenuOption.make(900 + index, TextRef.ui("slot"), index != 0))
		spec.slots.append(SaveSlotStatus.new())
	panel.build(spec, _label)
	await wait_process_frames(5)
	var viewport: ScrollContainer = _row_scroll(panel)
	if viewport == null:
		return
	assert_eq(viewport.vertical_scroll_mode, ScrollContainer.SCROLL_MODE_SHOW_NEVER)
	assert_eq(viewport.get_child(0).get_child_count(), 18)
	var answers: Array[Choice] = []
	panel.answered.connect(func(choice: Choice) -> void: answers.append(choice))
	panel.turn_page(1)
	# 没排进大面板的列表很窄，首行被上翻铆扣热区盖住，点第二行。
	await RealInput.press(self, panel.buttons[1])
	assert_eq(answers[0].value, 901 + panel.page * panel.rows_per_page)
	assert_not_null(panel.get_node_or_null("RowsFrame/FrameScroll"))


func test_info_activity_uses_absolute_row_index_beyond_first_page() -> void:
	var panel: InfoWindow = InfoWindow.new()
	add_child_autofree(panel)
	var spec: InfoPanelSpec = InfoPanelSpec.new()
	for index: int in 18:
		spec.fields.append({"value": TextRef.ui("field"), "active": index != 17})
	panel.build_info(spec, _label)
	panel.fit_area(Vector2(480, 360))
	await wait_process_frames(5)
	var viewport: ScrollContainer = _row_scroll(panel)
	if viewport == null:
		return
	var rows: VBoxContainer = viewport.get_child(0) as VBoxContainer
	assert_eq(rows.get_child_count(), 18)
	var inactive: Button = rows.get_child(17) as Button
	var label: Label = inactive.get_child(0).get_child(0) as Label
	assert_eq(label.get_theme_color("font_color"), UiSkinHd.DISABLED)
	assert_false(inactive.disabled, "只读信息的弱化行仍可焦点阅读")


func test_same_frame_hidden_focus_confirmation_reveals_before_one_answer() -> void:
	for saving: bool in [false, true]:
		var panel: Control = SaveSlotList.new() if saving else ListPanel.new()
		add_child(panel)
		if saving:
			var slots: SaveMenuSpec = SaveMenuSpec.new()
			for index: int in 18:
				slots.options.append(MenuOption.make(700 + index, TextRef.ui("slot")))
				slots.slots.append(SaveSlotStatus.new())
			(panel as SaveSlotList).build(slots, _label)
		else:
			(panel as ListPanel).build(_table(), _label)
			(panel as ListPanel).fit_area(Vector2(480, 360))
		await wait_process_frames(5)
		var viewport: ScrollContainer = _row_scroll(panel)
		if viewport == null:
			panel.free()
			continue
		var rows: VBoxContainer = viewport.get_child(0) as VBoxContainer
		var answers: Array[Choice] = []
		panel.connect("answered", func(choice: Choice) -> void: answers.append(choice))
		var last: Button = rows.get_child(17) as Button
		last.grab_focus()
		var confirm: InputEventAction = InputEventAction.new()
		confirm.action = &"app_confirm"
		confirm.pressed = true
		var handled: bool = panel.call("handle_event", confirm)
		assert_true(handled)
		assert_eq(answers.size(), 0, "同帧focus尾行不能在实际露出前提前提交")
		await wait_process_frames(4)
		assert_eq(answers.size(), 1, "完整露出后只完成这一次确认")
		if not answers.is_empty():
			assert_eq(answers[0].value, 717)
		panel.free()


func test_pending_hidden_confirmation_cannot_survive_page_change_or_destruction() -> void:
	for destroy: bool in [false, true]:
		var panel: ListPanel = ListPanel.new()
		add_child(panel)
		panel.build(_table(), _label)
		panel.fit_area(Vector2(480, 360))
		await wait_process_frames(5)
		var viewport: ScrollContainer = _row_scroll(panel)
		if viewport == null:
			panel.free()
			continue
		var rows: VBoxContainer = viewport.get_child(0) as VBoxContainer
		var answers: Array[Choice] = []
		panel.answered.connect(func(choice: Choice) -> void: answers.append(choice))
		(rows.get_child(17) as Button).grab_focus()
		var confirm: InputEventAction = InputEventAction.new()
		confirm.action = &"app_confirm"
		confirm.pressed = true
		panel.handle_event(confirm)
		if destroy:
			panel.free()
		else:
			panel.turn_page(-999)
		await wait_process_frames(4)
		assert_true(answers.is_empty(), "换页或销毁不能回调旧行确认")
		if not destroy:
			panel.free()


func test_header_and_detail_clear_actual_frame_mechanism_touch_areas() -> void:
	for phone: bool in [false, true]:
		var pixels: Vector2i = Vector2i(2532, 1170) if phone else Vector2i(1280, 720)
		var density: float = 3.0 if phone else 1.0
		UiScale.configure(density, 100, Vector2(pixels))
		var viewport: SubViewport = SubViewport.new()
		viewport.size = pixels
		add_child(viewport)
		for information: bool in [false, true]:
			var base: Theme = Theme.new()
			base.default_font = FontResolver.new().resolve(&"zh_Hans")
			base.default_font_size = UiScale.font_size(24)
			UiSkin.apply(base, ArtResolver.new())
			var shell: PanelContainer = PanelContainer.new()
			shell.theme = base
			viewport.add_child(shell)
			shell.position = UiScale.size(24, 32)
			shell.size = Vector2(
				minf(UiScale.px(640), pixels.x - UiScale.px(48)), pixels.y - UiScale.px(64)
			)
			var panel: ListPanel = InfoWindow.new() if information else ListPanel.new()
			shell.add_child(panel)
			if information:
				var info: InfoPanelSpec = InfoPanelSpec.new()
				for index: int in 18:
					info.fields.append(
						{"label": TextRef.ui("name"), "value": TextRef.ui("ability")}
					)
				(panel as InfoWindow).build_info(info, _label)
			else:
				var table: TableMenuSpec = _table()
				table.columns = [TextRef.ui("name"), TextRef.ui("ability")]
				panel.build(table, _label)
			panel.fit_area(shell.size - UiScale.size(32, 32))
			await wait_process_frames(5)
			var controller: FrameScrollController = panel.get_node("RowsFrame/FrameScroll")
			var header: Control = panel.get_child(0) as Control
			var detail: Control = panel.selected_text.get_parent() as Control
			assert_false(
				header.get_global_rect().intersects(controller.up.get_global_rect()),
				"表头不可进入上框扣图像/44pt热区"
			)
			assert_false(
				detail.get_global_rect().intersects(controller.down.get_global_rect()),
				"详情不可进入下框扣图像/44pt热区"
			)
			assert_gte(controller.up.size.y / density, 44.0)
			assert_gte(controller.down.size.y / density, 44.0)
			assert_true(
				Rect2(Vector2.ZERO, Vector2(pixels)).grow(0.05).encloses(shell.get_global_rect()),
				"留白预算仍须容纳整张面板"
			)
			shell.free()
		viewport.free()


func test_compact_budget_keeps_two_rows_without_overflow_or_mechanism_overlap() -> void:
	UiScale.configure(1.0, 100, Vector2(1280, 720))
	var panel: ListPanel = ListPanel.new()
	add_child_autofree(panel)
	var available: Vector2 = Vector2(420, 320)
	var spec: TableMenuSpec = _table()
	spec.options[0].enabled = false
	panel.build(spec, _label)
	panel.fit_area(available)
	panel.size = available
	await wait_process_frames(5)
	assert_gte(panel.buttons.size(), 2, "实际可用空间足够两行，不能重复扣旧分页导航预算")
	assert_lte(panel.get_combined_minimum_size().y, available.y, "两行不得撑破小窗")
	var controller: FrameScrollController = panel.get_node("RowsFrame/FrameScroll")
	var header: Control = panel.get_child(0) as Control
	var detail: Control = panel.selected_text.get_parent() as Control
	assert_false(
		header.get_global_rect().intersects(controller.up.get_global_rect()),
		(
			"header%s gap%s gap_min%s frame%s up%s margin%s sep%s"
			% [
				header.get_global_rect(),
				panel._top_mechanism_gap.get_global_rect(),
				panel._top_mechanism_gap.custom_minimum_size,
				panel._frame.get_global_rect(),
				controller.up.get_global_rect(),
				panel._frame.get_theme_stylebox("panel").get_content_margin(SIDE_TOP),
				panel.get_theme_constant("separation")
			]
		)
	)
	assert_false(detail.get_global_rect().intersects(controller.down.get_global_rect()))
	assert_gte(controller.up.size.y, 44.0)
	assert_gte(controller.down.size.y, 44.0)
	if panel.buttons.size() < 2:
		return
	assert_true(panel.buttons[0].disabled)
	assert_same(get_viewport().gui_get_focus_owner(), panel.buttons[1])
	var answers: Array[Choice] = []
	panel.answered.connect(func(choice: Choice) -> void: answers.append(choice))
	await RealInput.press(self, panel.buttons[1])
	assert_eq(answers[0].value, 701)


func test_table_and_save_wheel_and_frame_hint_keep_explicit_page_semantics() -> void:
	UiScale.configure(1.0, 100, Vector2(1280, 720))
	for saving: bool in [false, true]:
		var panel: Control = SaveSlotList.new() if saving else ListPanel.new()
		add_child(panel)
		if saving:
			var slots: SaveMenuSpec = SaveMenuSpec.new()
			for index: int in 40:
				slots.options.append(MenuOption.make(700 + index, TextRef.ui("slot")))
				slots.slots.append(SaveSlotStatus.new())
			(panel as SaveSlotList).build(slots, _label)
		else:
			(panel as ListPanel).build(_table(), _label)
			(panel as ListPanel).fit_area(Vector2(480, 360))
		await wait_process_frames(5)
		panel.call("turn_page", 2)
		await wait_process_frames(3)
		var viewport: ScrollContainer = _row_scroll(panel)
		var before: int = viewport.scroll_vertical
		var capacity: int = panel.get("rows_per_page")
		var pitch: int = panel.get("_pitch")
		var answers: Array[Choice] = []
		panel.connect("answered", func(choice: Choice) -> void: answers.append(choice))
		var wheel: InputEventMouseButton = InputEventMouseButton.new()
		wheel.button_index = MOUSE_BUTTON_WHEEL_UP
		wheel.pressed = true
		wheel.position = viewport.get_global_rect().get_center()
		var handled: bool = panel.call("handle_event", wheel)
		assert_true(handled)
		await wait_process_frames(3)
		var page: int = panel.get("page")
		assert_eq(page, 1, "滚轮沿用显式整页约定，不留下旧焦点页号")
		assert_eq(viewport.scroll_vertical, before - capacity * pitch)
		assert_true(answers.is_empty())
		var next: Button = panel.get("_next")
		await RealInput.press(self, next)
		await wait_process_frames(3)
		page = panel.get("page")
		assert_eq(page, 2, "框扣与显式turn_page使用同一页回调")
		assert_true(answers.is_empty())
		panel.free()
