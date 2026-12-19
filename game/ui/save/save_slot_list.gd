# #134：纯表现组件；选择仍交给GameInteraction计时及UiPort消费等待。
class_name SaveSlotList
extends VBoxContainer
signal answered(choice: Choice)
## RC-086（RCW-0026）：上次按下的档位（菜单 id → 选项下标）。覆盖、读档确认答“否”后流程重开列表，
## 重建时翻回那一页并选中那一档，不跳回第一页第 1 档。只用一次，重建时取走。
static var _last_pick: Dictionary = {}
var art: ArtResolver
var buttons: Array[Button] = []
var page: int = 0
var rows_per_page: int = 1
var _spec: SaveMenuSpec
var _label: Callable
var _rows: VBoxContainer
var _previous: Button
var _next: Button
var _frame: PanelContainer
var _row_scroll: ScrollContainer
var _frame_scroll: FrameScrollController
var _all_buttons: Array[Button] = []
var _confirm_pending: Button
var _changing_page: bool = false
var _pitch: int = 100
var _available_height: float = 0.0
## 重建后要回到的选项下标；玩家翻页或改选别的档后作废。
var _restore: int = -1


func build(spec: SaveMenuSpec, labeler: Callable) -> void:
	_confirm_pending = null
	art = HdMenuLayout.art if HdMenuLayout.art != null else ArtResolver.new()
	_spec = spec
	_label = labeler
	_restore = spec.initial_focus if spec.initial_focus >= 0 else _last_pick.get(spec.id, -1)
	_last_pick.erase(spec.id)
	if _restore >= spec.options.size():
		_restore = -1
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	page = 0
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
	_frame_scroll.bind(_row_scroll, _rows, _frame, art, _scroll_allowed)
	_frame_scroll.page_handler = turn_page
	_frame_scroll.wheel_pages = true
	_row_scroll.get_v_scroll_bar().value_changed.connect(_sync_scroll_window)
	_previous = _frame_scroll.up
	_next = _frame_scroll.down
	if not get_viewport().size_changed.is_connected(_resize):
		UiScale.listen(_resize)
	_resize()


func _text(ref: TextRef) -> String:
	var result: String = _label.call(ref)
	return result


func _resize() -> void:
	var height: float = (
		_available_height
		if _available_height > 0.0
		else get_viewport().get_visible_rect().size.y - UiScale.px(240)
	)
	# 与纸面布局的行距取整一致，避免最后一行被整行滚动裁掉。
	_pitch = roundi(HdSaveRow.height() * UiScale.factor / 1.5)
	var border: float = _frame.get_theme_stylebox(&"panel").get_minimum_size().y
	rows_per_page = maxi(1, floori((height - border) / _pitch))
	_row_scroll.custom_minimum_size = Vector2(44 * UiScale.device_factor, rows_per_page * _pitch)
	_frame_scroll.layout(UiScale.factor, _pitch)
	page = mini(page, page_count() - 1)
	_render_page()


## 真实宿主扣除标题、提示、边框和固定返回后的内容预算；独立页保原视口回退。
func fit_area(available: Vector2) -> void:
	var height: float = maxf(1.0, available.y)
	if is_equal_approx(height, _available_height):
		return
	_available_height = height
	if _spec != null:
		_resize()


func refresh_ui_scale() -> void:
	if _spec != null:
		_resize()


func page_count() -> int:
	return maxi(1, ceili(float(_spec.options.size()) / rows_per_page))


func turn_page(delta: int) -> void:
	_confirm_pending = null
	_restore = -1
	_changing_page = true
	page = clampi(page + delta, 0, page_count() - 1)
	_sync_buttons()
	_row_scroll.scroll_vertical = page * rows_per_page * _pitch
	_focus_first()
	_changing_page = false
	_frame_scroll.refresh.call_deferred()


func _render_page() -> void:
	for child: Node in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	_all_buttons.clear()
	var numbers: Array[String] = []
	for option: MenuOption in _spec.options:
		numbers.append(HdSaveRow.number_text(option, _label))
	var k: float = UiScale.factor / 1.5
	var number_width: float = HdSaveRow.number_width(numbers, k)
	var ports: Array[String] = []
	for index: int in _spec.options.size():
		ports.append(HdSaveRow.port_text(_spec.options[index], _spec.slots[index], _label))
	var port_width: float = HdSaveRow.number_width(ports, k)
	for index: int in _spec.options.size():
		var option: MenuOption = _spec.options[index]
		var status: SaveSlotStatus = _spec.slots[index]
		var button: Button = Button.new()
		button.text = row_text(option, status)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.autowrap_mode = TextServer.AUTOWRAP_OFF
		button.clip_text = true
		button.disabled = not option.enabled
		UiScale.touch_minimum(button, Vector2(44, 100))
		button.custom_minimum_size.y = _pitch
		button.focus_mode = Control.FOCUS_NONE if button.disabled else Control.FOCUS_ALL
		button.focus_entered.connect(_focused.bind(button, index))
		UiScale.control_font(button, 16)
		button.resized.connect(_fit_row_text.bind(button))
		button.pressed.connect(
			func() -> void:
				if _spec.id != &"":
					_last_pick[_spec.id] = index
				answered.emit(Choice.answer(option.value))
		)
		HdSaveRow.dress(button, option, status, _label, art, k, number_width, port_width)
		button.gui_input.connect(_button_input)
		_rows.add_child(button)
		_all_buttons.append(button)
	_rows.custom_minimum_size.y = page_count() * rows_per_page * _pitch
	var restore: Button = (
		_all_buttons[_restore]
		if _restore >= 0 and _restore < _all_buttons.size() and not _all_buttons[_restore].disabled
		else null
	)
	if restore != null:
		page = floori(float(_restore) / rows_per_page)
	_sync_buttons()
	_row_scroll.scroll_vertical = page * rows_per_page * _pitch
	if restore != null:
		restore.grab_focus()
	else:
		_focus_first()
	_frame_scroll.refresh.call_deferred()


func _fit_row_text(button: Button) -> void:
	if not is_instance_valid(button):
		return
	var font: Font = button.get_theme_font("font")
	var padding: Vector2 = button.get_theme_stylebox("normal").get_minimum_size()
	var available: float = maxf(0.0, button.size.x - padding.x)
	var size: int = UiScale.font_size(16)
	var floor_size: int = ceili(12.0 * UiScale.device_factor)
	while size > floor_size:
		var widest: float = 0.0
		for line: String in button.text.split("\n"):
			widest = maxf(widest, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x)
		if widest <= available:
			break
		size -= 1
	button.add_theme_font_size_override("font_size", size)


func _summary_caption(ref: TextRef, rank_label: TextRef) -> TextRef:
	if ref.id == &"ui:save.summary" and ref.args.size() == 6:
		var arguments: Array = ref.args.duplicate()
		arguments.append(rank_label if rank_label != null else "")
		return TextRef.ui("save.summary_rows", arguments)
	if ref.id == &"ui:save.ending_slot" and ref.args.size() == 1 and ref.args[0] is TextRef:
		var nested: TextRef = ref.args[0]
		return TextRef.ui("save.ending_slot", [_summary_caption(nested, rank_label)])
	return ref


func row_text(option: MenuOption, status: SaveSlotStatus) -> String:
	if not status.valid or status.info == null:
		return _text(option.label)
	var rank_label: TextRef = status.info.get("rank_label")
	var caption: String = _text(_summary_caption(option.label, rank_label))
	var seconds: int = status.info.game_time_seconds
	@warning_ignore("integer_division")
	var hours: String = str(seconds / 3600)
	@warning_ignore("integer_division")
	var duration: String = _text(TextRef.ui("save.duration", [hours, seconds / 60 % 60]))
	var bias: int = Time.get_time_zone_from_system().bias
	var local: Dictionary = Time.get_datetime_dict_from_unix_time(
		status.info.saved_at_unix + bias * 60
	)
	var timestamp: String = _text(
		TextRef.ui("save.timestamp", [local.year, local.month, local.day, local.hour, local.minute])
	)
	return caption + "\n" + _text(TextRef.ui("save.list_time", [duration, timestamp]))


func handle_event(event: InputEvent) -> bool:
	if _frame_scroll.handle_event(event):
		return true
	if (
		GameInputActions.pressed(event, &"app_left")
		or GameInputActions.pressed(event, &"app_page_up")
	):
		turn_page(-1)
		return true
	if (
		GameInputActions.pressed(event, &"app_right")
		or GameInputActions.pressed(event, &"app_page_down")
	):
		turn_page(1)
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
			var index: int = available.find(get_viewport().gui_get_focus_owner())
			var next: int = (
				posmod(index + delta, available.size())
				if _all_buttons.size() <= rows_per_page
				else clampi(index + delta, 0, available.size() - 1)
			)
			available[next].grab_focus()
		return true
	if GameInputActions.pressed(event, &"app_confirm") and not event is InputEventMouseButton:
		var focus: Button = get_viewport().gui_get_focus_owner() as Button
		if focus != null and available.has(focus):
			_confirm_button(focus)
			return true
	return false


## 与ListPanel相同：buttons仅为兼容页视图，所有实际行始终留在共用滚动内容中。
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
	if index != _restore:
		_restore = -1
	page = floori(float(index) / rows_per_page)
	_sync_buttons()
	_frame_scroll.reveal_later(button)


func _sync_scroll_window(_value: float = 0.0) -> void:
	if _changing_page:
		return
	var focus: Control = get_viewport().gui_get_focus_owner()
	if focus is Button and focus in _all_buttons:
		page = floori(float(_all_buttons.find(focus)) / rows_per_page)
		_sync_buttons()
		return
	page = clampi(
		floori(float(_row_scroll.scroll_vertical) / maxi(1, rows_per_page * _pitch)),
		0,
		page_count() - 1
	)
	_sync_buttons()


func _scroll_allowed() -> bool:
	var node: Node = get_parent()
	while node != null:
		if node is GameUi:
			return (node as GameUi).active
		node = node.get_parent()
	return is_visible_in_tree()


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
	# 鼠标右键经 app_cancel 动作表；键盘/手柄取消由宿主统一处理。
	if event is InputEventMouseButton and GameInputActions.pressed(event, &"app_cancel"):
		if _spec.cancellable:
			answered.emit(Choice.cancel())
			get_viewport().set_input_as_handled()
