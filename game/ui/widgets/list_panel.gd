class_name ListPanel
extends VBoxContainer
signal answered(choice: Choice)
var buttons: Array[Button] = []
var page: int = 0
var rows_per_page: int = 1
var selected_text: Label
var _spec: TableMenuSpec
var _label: Callable
var _rows: VBoxContainer
var _header: HBoxContainer
var _detail: ScrollContainer
var _previous: Button
var _next: Button
var _available_size: Vector2 = Vector2(480, 360)
var _frame: PanelContainer
var _row_scroll: ScrollContainer
var _frame_scroll: FrameScrollController
var _all_buttons: Array[Button] = []
var _confirm_pending: Button
var _changing_page: bool = false
var _pitch: int = 48
var _top_mechanism_gap: Control
var _bottom_mechanism_gap: Control
## RC-178：各列宽度比例（按该列最长文字），表头与各行共用，保证对齐。
var _weights: Array[float] = []


func build(spec: TableMenuSpec, labeler: Callable) -> void:
	_confirm_pending = null
	_spec = spec
	_label = labeler
	page = 0
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	_weights = column_weights(_spec.columns, _spec.cells, _text)
	_header = _columns(_spec.columns)
	add_child(_header)
	_style_header()
	_top_mechanism_gap = Control.new()
	_top_mechanism_gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_top_mechanism_gap)
	_frame = PanelContainer.new()
	_frame.name = "RowsFrame"
	add_child(_frame)
	_row_scroll = ScrollContainer.new()
	_row_scroll.name = "RowsScroll"
	_row_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var gutter: StyleBoxEmpty = StyleBoxEmpty.new()
	gutter.set_content_margin(SIDE_LEFT, UiScale.px(UiSkin.SELECTION_GUTTER))
	gutter.set_content_margin(SIDE_RIGHT, UiScale.px(4))
	_row_scroll.add_theme_stylebox_override("panel", gutter)
	_frame.add_child(_row_scroll)
	_rows = VBoxContainer.new()
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 0)
	_row_scroll.add_child(_rows)
	_frame_scroll = FrameScrollController.new()
	_frame_scroll.name = "FrameScroll"
	_frame.add_child(_frame_scroll)
	_frame_scroll.bind(_row_scroll, _rows, _frame, ArtResolver.new(), _scroll_allowed)
	_frame_scroll.page_handler = turn_page
	_frame_scroll.wheel_pages = true
	_row_scroll.get_v_scroll_bar().value_changed.connect(_sync_scroll_window)
	_previous = _frame_scroll.up
	_next = _frame_scroll.down
	_bottom_mechanism_gap = Control.new()
	_bottom_mechanism_gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bottom_mechanism_gap)
	_detail = ScrollContainer.new()
	_detail.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UiScale.control_minimum(_detail, Vector2(0, 60))
	add_child(_detail)
	RivetScroll.attach(_detail, null)  # 翻页铆扣（UI-15，用户 11-21 再定）。
	selected_text = Label.new()
	selected_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	selected_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiScale.control_font(selected_text, 16)
	_detail.add_child(selected_text)
	# 详情行只为多列行显示整行原文；单列列表（如势力状况的地区）只是重复选中行，收起（#667 评审 05）。
	var multi: bool = false
	for values: Array in _spec.cells:
		multi = multi or values.size() > 1
	_detail.visible = multi
	fit_area(_available_size)


func _text(ref: TextRef) -> String:
	return "" if ref == null else _label.call(ref)


func fit_area(available: Vector2) -> void:
	if _rows != null and _rows.get_child_count() > 0 and available == _available_size:
		return
	_available_size = available
	if _spec == null:
		return
	var fixed_height: float = _fixed_height()
	_pitch = FrameScrollController.row_pitch(UiScale.target(48), 1.0)
	var capacity: int = maxi(1, floori((available.y - fixed_height) / _pitch + 0.001))
	rows_per_page = capacity
	_row_scroll.custom_minimum_size = Vector2(44 * UiScale.device_factor, capacity * _pitch)
	_frame_scroll.layout(UiScale.factor, _pitch)
	page = clampi(page, 0, page_count() - 1)
	_render_page()


## 放下 rows 行所需的整体高度（表头、详情、热区与边框都算上），供外框按行数撑开。
func height_for_rows(rows: int) -> float:
	return _fixed_height() + rows * FrameScrollController.row_pitch(UiScale.target(48), 1.0)


func _fixed_height() -> float:
	# 框扣的真实44pt热区伸出RowsFrame；上下正文各留独立容器，不能靠缩小图像避让。
	var hot: float = maxf(44 * UiScale.device_factor, 44 * UiScale.factor)
	var border: StyleBox = _frame.get_theme_stylebox(&"panel")
	var top_margin: float = border.get_content_margin(SIDE_TOP) if border != null else 0.0
	var bottom_margin: float = border.get_content_margin(SIDE_BOTTOM) if border != null else 0.0
	_top_mechanism_gap.custom_minimum_size.y = maxf(0.0, hot - top_margin)
	_bottom_mechanism_gap.custom_minimum_size.y = maxf(0.0, hot - bottom_margin)
	var mechanism_space: float = (
		_top_mechanism_gap.custom_minimum_size.y + _bottom_mechanism_gap.custom_minimum_size.y
	)
	# 旧160px还包含已移除的分页导航；按真实五个布局子项和四处间距预算，避免重复扣款。
	return (
		_header.get_combined_minimum_size().y
		+ (_detail.get_combined_minimum_size().y if _detail.visible else 0.0)
		+ (border.get_minimum_size().y if border != null else 0.0)
		+ mechanism_space
		+ 4 * get_theme_constant("separation")
		+ _extra_height()
	)


func refresh_ui_scale() -> void:
	var available: Vector2 = _available_size
	_available_size = Vector2(-1, -1)
	fit_area(available)


func page_count() -> int:
	return maxi(1, ceili(float(_spec.options.size()) / rows_per_page))


func turn_page(delta: int) -> void:
	_confirm_pending = null
	_changing_page = true
	page = clampi(page + delta, 0, page_count() - 1)
	_sync_buttons()
	_row_scroll.scroll_vertical = page * rows_per_page * _pitch
	_focus_first()
	_changing_page = false
	_frame_scroll.refresh.call_deferred()


## RC-178：列宽按各列最长文字的比例分（原来等分，水手比例“50%（10人）”被截成“50%（10…”）。
## 宽度按显示格数估：中日韩全角字算 2 格，其余 1 格；空列至少 2 格。
static func column_weights(header: Array, rows: Array, labeler: Callable) -> Array[float]:
	var result: Array[float] = []
	for line: Array in [header] + rows:
		for index: int in line.size():
			var ref: TextRef = line[index] if line[index] is TextRef else null
			var cells: int = display_cells("" if ref == null else str(labeler.call(ref)))
			while result.size() <= index:
				result.append(2.0)
			result[index] = maxf(result[index], float(cells))
	return result


static func display_cells(text: String) -> int:
	var total: int = 0
	for character: String in text:
		total += 2 if character.unicode_at(0) >= 0x2E80 else 1
	return total


func _columns(values: Array) -> HBoxContainer:
	# 现代列表按内容比例分列；仍放不下的截断内容可通过选中详情和tooltip读取完整值。
	var row: HBoxContainer = HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for value: TextRef in values:
		var cell: Label = Label.new()
		if row.get_child_count() < _weights.size():
			cell.size_flags_stretch_ratio = _weights[row.get_child_count()]
		cell.text = _text(value)
		cell.tooltip_text = cell.text
		cell.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UiScale.control_font(cell, 16)
		row.add_child(cell)
	return row


## UI-6：HD 下表头用次要色 #BEAC8C、15 号字（ui-hd2d.md §2）。
func _style_header() -> void:
	if not is_instance_valid(_header):
		return
	for cell: Node in _header.get_children():
		var label: Label = cell as Label
		label.add_theme_color_override(&"font_color", UiSkinHd.SECONDARY)
		UiScale.control_font(label, UiSkinHd.SECONDARY_SIZE)


## UI-6：行文字是子 Label，不随按钮焦点换色；HD 下选中行改深棕字压在金条上，禁止浅字（§1.3）。
## 弱化行（禁用、人物窗未拥有技能）保持禁用灰。
static func ink_cells(button: Button, cells: Control) -> void:
	var recolor: Callable = func() -> void:
		for cell: Node in cells.get_children():
			var label: Label = cell as Label
			if label == null or label.has_meta(&"dimmed"):
				continue
			label.add_theme_color_override(
				&"font_color", UiSkinHd.SELECTED if button.has_focus() else UiSkinHd.CREAM
			)
	button.focus_entered.connect(recolor)
	button.focus_exited.connect(recolor)
	recolor.call()


## 弱化一行的文字（禁用灰），之后的焦点换色不再覆盖。
static func dim_cells(cells: Control) -> void:
	for cell: Node in cells.get_children():
		var label: Label = cell as Label
		if label == null:
			continue
		label.set_meta(&"dimmed", true)
		label.add_theme_color_override(&"font_color", UiSkin.disabled_ink())


func _render_page() -> void:
	for child: Node in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	_all_buttons.clear()
	selected_text.text = ""
	for index: int in _spec.options.size():
		var option: MenuOption = _spec.options[index]
		var button: Button = Button.new()
		button.disabled = _spec.selectable and not option.enabled
		button.focus_mode = Control.FOCUS_NONE if button.disabled else Control.FOCUS_ALL
		UiScale.touch_minimum(button, Vector2(44, 48))
		button.custom_minimum_size.y = _pitch
		var values: Array = _spec.cells[index] if index < _spec.cells.size() else [option.label]
		var cells: HBoxContainer = _columns(values)
		# 只裁文字列；按钮自身保留框外箭头，祖先滚动区另有真实边栏。
		cells.clip_contents = true
		if button.disabled:
			# 子Label不继承Button字色；禁用行使用实际灰字，不把深墨乘暗成另一深色。
			dim_cells(cells)
		ink_cells(button, cells)
		button.add_child(cells)
		cells.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		cells.offset_left = maxf(
			UiScale.px(32), button.get_theme_stylebox("normal").get_content_margin(SIDE_LEFT)
		)
		cells.offset_right = -UiScale.px(8)
		var full: PackedStringArray = []
		for value: TextRef in values:
			full.append(_text(value))
		button.tooltip_text = " | ".join(full)
		button.focus_entered.connect(_focused.bind(button, index))
		button.mouse_entered.connect(func() -> void: selected_text.text = button.tooltip_text)
		button.pressed.connect(
			func() -> void:
				selected_text.text = button.tooltip_text
				if _spec.selectable:
					answered.emit(Choice.answer(option.value))
		)
		button.gui_input.connect(_button_input)
		_rows.add_child(button)
		_all_buttons.append(button)
	if _spec.options.is_empty() and _spec.empty_text != null:
		# F6：空表在行区居中写明原因，不只剩表头。
		var empty: Label = Label.new()
		empty.name = "EmptyText"
		empty.text = _text(_spec.empty_text)
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		empty.custom_minimum_size.y = _pitch
		_rows.add_child(empty)
	# 末页补足同样的视口高度，显式分页始终能把当前首行对齐顶部。
	_rows.custom_minimum_size.y = page_count() * rows_per_page * _pitch
	_sync_buttons()
	_row_scroll.scroll_vertical = page * rows_per_page * _pitch
	_focus_first()
	_frame_scroll.refresh.call_deferred()


func handle_event(event: InputEvent) -> bool:
	if _frame_scroll.handle_event(event):
		return true
	if (
		GameInputActions.pressed(event, &"app_page_up")
		or GameInputActions.pressed(event, &"app_page_down")
	):
		turn_page(-1 if GameInputActions.pressed(event, &"app_page_up") else 1)
		return true
	var available: Array[Button] = []
	for button: Button in _all_buttons:
		if not button.disabled:
			available.append(button)
	# 方向键按住的系统重复也算移动（与引擎焦点导航一致）。
	if (
		GameInputActions.pressed(event, &"app_up", true)
		or GameInputActions.pressed(event, &"app_down", true)
	):
		var delta: int = -1 if GameInputActions.pressed(event, &"app_up", true) else 1
		if not available.is_empty():
			var current: int = available.find(get_viewport().gui_get_focus_owner())
			var next: int = (
				posmod(current + delta, available.size())
				if _all_buttons.size() <= rows_per_page
				else clampi(current + delta, 0, available.size() - 1)
			)
			available[next].grab_focus()
		return true
	if GameInputActions.pressed(event, &"app_confirm") and not event is InputEventMouseButton:
		var focus: Button = get_viewport().gui_get_focus_owner() as Button
		if focus != null and available.has(focus):
			_confirm_button(focus)
			return true
	return false


## 框扣、拖动、整行投影都交给共用控制器；详情段落仍用原生滚动。
func _scroll_allowed() -> bool:
	var node: Node = get_parent()
	while node != null:
		if node is GameUi:
			return (node as GameUi).active
		node = node.get_parent()
	return is_visible_in_tree()


func _sync_buttons() -> void:
	buttons.clear()
	for index: int in range(
		page * rows_per_page, mini((page + 1) * rows_per_page, _all_buttons.size())
	):
		buttons.append(_all_buttons[index])


func _focus_first() -> void:
	for button: Button in buttons:
		if not button.disabled:
			button.grab_focus()
			return
	var owner: Control = get_viewport().gui_get_focus_owner()
	if owner is Button and owner in _all_buttons:
		owner.release_focus()


func _focused(button: Button, index: int) -> void:
	if _confirm_pending != button:
		_confirm_pending = null
	selected_text.text = button.tooltip_text
	page = floori(float(index) / rows_per_page)
	_sync_buttons()
	_frame_scroll.reveal_later(button)


func _sync_scroll_window(_value: float = 0.0) -> void:
	if _changing_page:
		return
	var focus: Control = get_viewport().gui_get_focus_owner()
	if focus is Button and focus in _all_buttons:
		# 焦点的页所有权先于异步reveal/容器重排，不能被中间几何状态改回旧页。
		page = floori(float(_all_buttons.find(focus)) / rows_per_page)
		_sync_buttons()
		return
	page = clampi(
		floori(float(_row_scroll.scroll_vertical) / maxi(1, rows_per_page * _pitch)),
		0,
		page_count() - 1
	)
	_sync_buttons()


func _extra_height() -> float:
	return 0.0


func _scroll_contains(point: Vector2) -> bool:
	if not is_instance_valid(selected_text):
		return false
	var parent: Control = selected_text.get_parent() as Control
	return is_instance_valid(parent) and parent.get_global_rect().has_point(point)


## 一次确认先露出屏外焦点；两帧后按同一焦点和宿主重新核验，不要求再按键。
func _confirm_button(button: Button) -> void:
	_frame_scroll.refresh()
	if _whole_row_visible(button):
		button.pressed.emit()
		return
	if _confirm_pending == button:
		return
	_confirm_pending = button
	_frame_scroll.reveal(button)
	get_tree().process_frame.connect(_confirm_after_first_frame.bind(button), CONNECT_ONE_SHOT)


func _confirm_after_first_frame(button: Button) -> void:
	if not is_inside_tree() or not is_instance_valid(button) or _confirm_pending != button:
		return
	get_tree().process_frame.connect(_confirm_after_second_frame.bind(button), CONNECT_ONE_SHOT)


func _confirm_after_second_frame(button: Button) -> void:
	if _confirm_pending != button:
		return
	_confirm_pending = null
	if (
		not is_inside_tree()
		or not is_instance_valid(button)
		or not _scroll_allowed()
		or button.get_parent() != _rows
		or get_viewport().gui_get_focus_owner() != button
		or button.disabled
	):
		return
	_frame_scroll.refresh()
	if _whole_row_visible(button):
		button.pressed.emit()


func _whole_row_visible(button: Button) -> bool:
	return (
		is_instance_valid(button)
		and button.is_visible_in_tree()
		and button.modulate.a > 0
		and _row_scroll.get_global_rect().grow(0.05).encloses(button.get_global_rect())
	)


func _button_input(event: InputEvent) -> void:
	# 鼠标右键经 app_cancel 动作表；键盘/手柄取消由宿主统一处理，这里只接指针事件。
	if event is InputEventMouseButton and GameInputActions.pressed(event, &"app_cancel"):
		if _spec.cancellable:
			answered.emit(Choice.cancel())
			get_viewport().set_input_as_handled()
