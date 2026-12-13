# 名单与选择菜单（12-12 审查稿 09、10、16～20、26）。只接指定菜单，选项值及禁用、取消仍归流程。
class_name HdChoiceView
extends UiScreen

## 协调器按当前会话查人物；候选序号、战斗单位号不能当成人物或船只编号。
var person_for: Callable
var _menu: MenuSpec
var _style: HdChoiceRows
var _panel: PanelContainer
var _rows: Array[Button] = []
var _back: Button
var _focus: int = -1
var _scroll: FrameScrollController
var _hints: HdKeyHints
var _side_by_side: bool
var _pending: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_hints = HdKeyHints.new()
	_hints.follows_input = true
	_hints.drawn_caps = true
	_hints.steady = true
	add_child(_hints)
	UiScale.listen(relabel)
	hide()


func present(menu: MenuSpec) -> bool:
	if not HdChoiceRows.accepts(menu) or not HdWidgets.has_cut(HdMenuLayout.art, "parchment.panel"):
		return false
	_menu = menu
	_focus = -1
	for index: int in menu.options.size():
		var option: MenuOption = menu.options[index]
		if (
			option.enabled
			and (_focus < 0 or (menu.initial_focus >= 0 and menu.initial_focus == option.value))
		):
			_focus = index
	show()
	relabel()
	return true


func owns_hints() -> bool:
	return true


func current() -> int:
	return _focus


func rows() -> Array[Button]:
	return _rows


func back_button() -> Button:
	return _back


func relabel() -> void:
	if not visible or _menu == null:
		return
	if is_instance_valid(_panel):
		remove_child(_panel)
		_panel.queue_free()
	_rows.clear()
	_back = null
	_pending = null
	_scroll = null
	var safe: Rect2 = DisplayLayout.safe_rect(get_viewport_rect().size)
	_style = HdChoiceRows.new(host, _menu, person_for, safe)
	var k: float = _style.k
	_side_by_side = _style.short_answers()
	_show_hints(safe)
	_panel = HdWidgets.panel(_style.art, &"m", k)
	# 铆扣钉在纸框外缘，避免遮住标题与居中返回。
	_panel.get_theme_stylebox(&"panel").set_meta(&"rivet_edge", 0.0)
	_panel.name = "ChoicePanel"
	add_child(_panel)
	_panel.custom_minimum_size.x = _style.width
	var body: VBoxContainer = VBoxContainer.new()
	body.add_theme_constant_override(&"separation", roundi(16 * k))
	_panel.add_child(body)
	_style.heading(body)
	var main: HBoxContainer = HBoxContainer.new()
	main.add_theme_constant_override(&"separation", roundi(26 * k))
	body.add_child(main)
	_style.preview(main)
	if _side_by_side:
		main.alignment = BoxContainer.ALIGNMENT_CENTER
		for option: MenuOption in _menu.options:
			var button: Button = HdWidgets.button(
				main, _style.art, host.label(option.label), &"secondary", k, Vector2(266, 72)
			)
			_wire(button, option)
	else:
		_build_list(main)
	if _menu.cancellable:
		HdWidgets.rule(body, _style.art, k)
		_back = HdWidgets.button(
			body,
			_style.art,
			host.label(TextRef.ui("common.back")),
			&"secondary",
			k,
			Vector2(178, 64)
		)
		_back.theme_type_variation = &"HdFramedButton"
		if _style.wide():
			_back.size_flags_horizontal = Control.SIZE_SHRINK_END
		_back.pressed.connect(host.cancel)
		_back.focus_entered.connect(_highlight.bind(_rows.size()))
		if _scroll != null:
			_scroll.footer = _back
		else:
			MenuFocus.follow_pointer(_back, _active)
	_place(safe)
	move_child(_hints, -1)
	if _focus < 0:
		_focus = _rows.size() if _back != null else 0
	if host.active:
		_focus_button()
	else:
		_highlight(_focus)


func _build_list(main: HBoxContainer) -> void:
	var right: VBoxContainer = VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override(&"separation", 0)
	main.add_child(right)
	_style.table_header(right)
	var viewport: ScrollContainer = ScrollContainer.new()
	viewport.name = "Choices"
	viewport.add_theme_stylebox_override(&"panel", StyleBoxEmpty.new())
	right.add_child(viewport)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override(&"separation", roundi(10 * _style.k))
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	viewport.add_child(column)
	for option: MenuOption in _menu.options:
		var row: HdListRow = _style.make_row(option)
		column.add_child(row)
		_wire(row, option)
	if _menu.id in GameUi.PREFERENCE_MENUS:
		var extra: MenuOption = MenuOption.make(-1, TextRef.ui("preferences.menu_entry"))
		var settings: HdListRow = _style.make_row(extra)
		column.add_child(settings)
		host._settings_button = settings
		_wire(settings, extra)
	_scroll = FrameScrollController.new()
	_panel.add_child(_scroll)
	_scroll.bind(viewport, column, _panel, _style.art, _active)
	_scroll.layout(UiScale.factor)


func _wire(button: Button, option: MenuOption) -> void:
	if _side_by_side:
		MenuFocus.follow_pointer(button, _active)
	button.disabled = not option.enabled
	DisabledHint.watch(button, option, host)
	button.focus_entered.connect(_highlight.bind(_rows.size()))
	button.pressed.connect(_answer.bind(button))
	_rows.append(button)


func _active() -> bool:
	return visible and host.active and host.menu_id == _menu.id


func _place(safe: Rect2) -> void:
	var k: float = _style.k
	var region: Rect2 = safe.grow(-16 * k)
	region.end.y = _hints.position.y - 24 * k
	if _scroll != null:
		# 固定标题、表头和返回，列表高度只取完整行；小窗优先把缩略图和留白缩小。
		var pitch: float = _style.row_height + roundi(10 * k)
		# 船图与选项左右并排，两列共用同一段高度。
		var right: Control = _scroll.scroll.get_parent() as Control
		var main: Control = right.get_parent() as Control
		var extra: float = main.get_combined_minimum_size().y - right.get_combined_minimum_size().y
		var available: float = region.size.y - _panel.get_combined_minimum_size().y + extra
		var count: int = clampi(floori((available + roundi(10 * k)) / pitch), 1, _rows.size())
		_scroll.scroll.custom_minimum_size.y = pitch * count - roundi(10 * k)
	_panel.reset_size()
	var rect: Rect2 = Rect2(region.get_center() - _panel.size * 0.5, _panel.size)
	if HdMenuLayout.bottom_align and _style.roster():
		rect = HdSubPanel.beside_sub(host, rect, region)
	_panel.position = rect.position.clamp(region.position, region.end - _panel.size).round()


func _show_hints(safe: Rect2) -> void:
	var select: String = host.label(TextRef.ui("hud.hint.select"))
	var confirm: String = host.label(TextRef.ui("hud.hint.confirm"))
	var back: String = host.label(TextRef.ui("common.back"))
	var axis: String = "←→" if _side_by_side else "↑↓"
	var sets: Dictionary[StringName, Array] = {
		&"mouse": [["mouse_left", host.label(TextRef.ui("hud.hint.left_click")), confirm]],
		&"keyboard": [["", axis, select], ["enter", "Enter", confirm]],
		&"controller": [["", axis, select], ["a", "A", confirm]],
	}
	if _menu.cancellable:
		sets[&"mouse"].append(
			["mouse_right", host.label(TextRef.ui("preferences.hint.right_click")), back]
		)
		sets[&"keyboard"].append(["esc", "Esc", back])
		sets[&"controller"].append(["b", "B", back])
	_hints.set_art(_style.art)
	_hints.show_hints(sets)
	_hints.fit(safe, _style.k)


func _focus_button() -> void:
	if _focus == _rows.size() and _back != null:
		_back.grab_focus()
	elif _focus >= 0 and _focus < _rows.size():
		_rows[_focus].grab_focus()
		if _scroll != null:
			_scroll.reveal_later(_rows[_focus])


func _highlight(index: int) -> void:
	if _focus != index and _active():
		host.ui_sound.emit(&"cursor")
	_focus = index
	for i: int in _rows.size():
		var row: HdListRow = _rows[i] as HdListRow
		if row != null:
			row.selected = i == index
			if row.selected and not row.disabled:
				row.add_theme_stylebox_override(&"focus", StyleBoxEmpty.new())
		else:
			HdWidgets.style_button(
				_rows[i], _style.art, &"primary" if i == index else &"secondary", _style.k
			)


func _step(delta: int) -> void:
	var count: int = _rows.size() + int(_back != null)
	for offset: int in range(1, count + 1):
		var index: int = posmod(_focus + delta * offset, count)
		if (
			index == _rows.size()
			or not _rows[index].disabled
			or _rows[index].has_meta(&"lock_hint")
		):
			if index == _rows.size():
				_back.grab_focus()
			else:
				_rows[index].grab_focus()
			return


func handle_input(event: InputEvent) -> bool:
	if not _active() or event is InputEventMouse:
		return false
	if GameInputActions.pressed(event, &"app_confirm"):
		if _focus >= 0 and _focus < _rows.size():
			_confirm(_rows[_focus])
		elif _back != null:
			host.cancel()
		return true
	for key: StringName in [&"app_up", &"app_down", &"app_left", &"app_right"]:
		if GameInputActions.pressed(event, key, true):
			_step(-1 if key in [&"app_left", &"app_up"] else 1)
			return true
	return false


func _confirm(button: Button) -> void:
	if button.disabled:
		DisabledHint.refuse(button)
		return
	if _scroll != null and not _whole(button):
		if _pending != null:
			return
		_pending = button
		_scroll.reveal_later(button)
		await get_tree().process_frame
		await get_tree().process_frame
		if not is_instance_valid(button) or _pending != button:
			return
		_pending = null
		if not button.has_focus() or not _whole(button):
			return
	_answer(button)


func _whole(button: Button) -> bool:
	return (
		button.modulate.a > 0
		and _scroll.scroll.get_global_rect().grow(0.1).encloses(button.get_global_rect())
	)


func _answer(button: Button) -> void:
	if not _active() or button.disabled or not _rows.has(button):
		return
	if button == host._settings_button:
		host.preferences_requested.emit()
		return
	var option: MenuOption = button.get_meta(&"option")
	host.submit(Choice.answer(option.value))
