# 现代帮助仅依赖文案和输入映射，不持有会话、交互或随机流。
class_name ModernHelp
extends PanelContainer
signal closed
signal ui_sound(kind: StringName)
const PAGES: Array[String] = ["controls", "save", "time_failure", "settings", "credits", "licenses"]
## 随游戏分发的第三方许可全文，由 tools/export/build_notices.py 生成并经 include_filter 打进数据包。
const LICENSES_PATH: String = "res://THIRD_PARTY_LICENSES.txt"
var page: int = 0
var _text: TextService
var _body: RichTextLabel
var _title: Label
var _previous: Button
var _next: Button
var _done: Button
var _layout: StringName
var _licenses: String


func open(text: TextService, layout: StringName) -> void:
	GameInputActions.ensure()
	_text = text
	_layout = layout
	page = 0
	if _body == null:
		_build()
	_refresh()
	show()
	_done.grab_focus()


func _label(key: String, args: Array = []) -> String:
	return _text.plain(TextRef.ui("help." + key, args))


func _build() -> void:
	var column: VBoxContainer = VBoxContainer.new()
	add_child(column)
	_title = Label.new()
	column.add_child(_title)
	_body = RichTextLabel.new()
	_body.bbcode_enabled = false
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.custom_minimum_size = UiScale.size(240, 120)
	column.add_child(_body)
	var buttons: HBoxContainer = HBoxContainer.new()
	UiScale.control_constant(buttons, &"separation", UiSkin.SELECTION_SPACING)
	column.add_child(UiSkin.selection_row(buttons))
	_previous = Button.new()
	_next = Button.new()
	_done = Button.new()
	for button: Button in [_previous, _next, _done]:
		MenuFocus.follow_pointer(button)
		button.focus_entered.connect(func() -> void: ui_sound.emit(&"cursor"))
		button.custom_minimum_size.y = UiScale.target()
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		buttons.add_child(button)
	_previous.pressed.connect(func() -> void: turn_page(-1))
	_next.pressed.connect(func() -> void: turn_page(1))
	_done.pressed.connect(_close)


func controls_text() -> String:
	var lines: PackedStringArray = []
	for action: StringName in [
		&"app_confirm",
		&"app_cancel",
		&"app_menu",
		&"app_page_up",
		&"app_page_down",
		&"app_sidebar_1",
		&"app_fleet",
		&"app_sidebar_2",
		&"app_destination",
		&"app_stop",
		&"app_preferences"
	]:
		lines.append(
			_label(
				String(action),
				[
					GameInputBindings.binding_text(action, "keyboard", _text),
					GameInputBindings.binding_text(action, "gamepad", _text)
				]
			)
		)
	# APP-18：八方向与全屏。方向键位按原版小键盘（北起顺时针），全屏是系统键、只有键盘、不能改绑。
	lines.append(_label("directions"))
	lines.append(
		_label(
			"app_fullscreen", [GameInputBindings.binding_text(&"app_fullscreen", "keyboard", _text)]
		)
	)
	lines.append(_label("number_pad"))
	lines.append(_label("pointer"))
	lines.append(_label("sea", [GameInputBindings.binding_text(&"app_info", "keyboard", _text)]))
	return "\n".join(lines)


func licenses_text() -> String:
	if not _licenses.is_empty():
		return _licenses
	var parts: PackedStringArray = [_label("licenses")]
	if PackFiles.exists(LICENSES_PATH):
		parts.append(PackFiles.read_text(LICENSES_PATH))
	else:
		parts.append(_label("licenses_missing"))
	parts.append(EngineLicenses.text())
	_licenses = "\n".join(parts)
	return _licenses


func turn_page(direction: int) -> void:
	var previous: int = page
	page = clampi(page + direction, 0, PAGES.size() - 1)
	ui_sound.emit(&"cursor" if previous != page else &"reject")
	_refresh()


func _refresh() -> void:
	_title.text = _label("title", [page + 1, PAGES.size()])
	match PAGES[page]:
		"controls":
			_body.text = controls_text()
		"licenses":
			_body.text = licenses_text()
		_:
			_body.text = _label(PAGES[page])
	_body.scroll_to_line(0)
	_previous.text = _label("previous")
	_next.text = _label("next")
	_done.text = _label("close")
	_previous.disabled = page == 0
	_next.disabled = page == PAGES.size() - 1
	_body.add_theme_font_size_override(
		"normal_font_size", UiScale.font_size(20 if _layout == &"classic" else 22)
	)


func fit_area(area: Rect2) -> void:
	var margin: float = UiScale.px(16)
	position = area.position + Vector2.ONE * margin
	size = area.size - Vector2.ONE * margin * 2.0


func _close() -> void:
	ui_sound.emit(&"cancel")
	hide()
	closed.emit()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventMouse or event is InputEventScreenTouch or event is InputEventScreenDrag:
		return
	for action: StringName in [
		&"app_cancel",
		&"app_confirm",
		&"app_up",
		&"app_down",
		&"app_left",
		&"app_right",
		&"app_page_up",
		&"app_page_down"
	]:
		if GameInputActions.matches(event, action):
			get_viewport().set_input_as_handled()
			if GameInputActions.pressed(event, action, true):
				_unhandled_input(event)
			return
	for action: StringName in [
		&"ui_accept",
		&"ui_cancel",
		&"ui_up",
		&"ui_down",
		&"ui_left",
		&"ui_right",
		&"ui_page_up",
		&"ui_page_down"
	]:
		if GameInputActions.matches(event, action):
			get_viewport().set_input_as_handled()
			return


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if GameInputActions.pressed(event, &"app_cancel"):
		_close()
	elif GameInputActions.pressed(event, &"app_page_up"):
		turn_page(-1)
	elif GameInputActions.pressed(event, &"app_page_down"):
		turn_page(1)
	elif not event is InputEventMouse and GameInputActions.pressed(event, &"app_confirm"):
		var focus: Control = get_viewport().gui_get_focus_owner()
		if focus is Button and is_ancestor_of(focus) and not (focus as Button).disabled:
			(focus as Button).pressed.emit()
	elif GameInputActions.pressed(event, &"app_up") or GameInputActions.pressed(event, &"app_down"):
		var step: float = float(UiScale.font_size(20 if _layout == &"classic" else 22))
		_body.get_v_scroll_bar().value += (
			-step if GameInputActions.pressed(event, &"app_up") else step
		)
	elif (
		GameInputActions.pressed(event, &"app_left")
		or GameInputActions.pressed(event, &"app_right")
	):
		var available: Array[Button] = []
		for button: Button in [_previous, _next, _done]:
			if not button.disabled:
				available.append(button)
		var current: int = available.find(get_viewport().gui_get_focus_owner())
		var direction: int = -1 if GameInputActions.pressed(event, &"app_left") else 1
		available[posmod(current + direction, available.size())].grab_focus()
	else:
		return
	get_viewport().set_input_as_handled()
