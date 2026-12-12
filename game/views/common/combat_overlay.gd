# #133：战斗共用覆盖层；按钮只呈现spec，不计算规则。
class_name CombatOverlay
extends CanvasLayer
signal selected(action: StringName, value: int)
var root: Control
var panel: PanelContainer
var list: VBoxContainer
var status: Label
var buttons: Array[Button] = []
var labeler: Callable
var waiting: bool = false
var paused: bool = false
var map_navigation: bool = false
var scroll: ScrollContainer
var frame_scroll: FrameScrollController


func _ready() -> void:
	GameInputActions.register()
	layer = 5
	root = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	var background: ColorRect = ColorRect.new()
	background.color = Color("102634")
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(background)
	panel = PanelContainer.new()
	root.add_child(panel)
	scroll = ScrollContainer.new()
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	list = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	frame_scroll = FrameScrollController.new()
	panel.add_child(frame_scroll)
	frame_scroll.bind(
		scroll, list, panel, ArtResolver.new(), func() -> bool: return waiting and not paused
	)
	frame_scroll.layout(UiScale.factor, 0)
	status = Label.new()
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(status)
	get_viewport().size_changed.connect(layout)
	layout()


func layout() -> void:
	var safe: Rect2 = DisplayLayout.safe_rect(get_viewport().get_visible_rect().size)
	var width: float = minf(UiScale.px(248), safe.size.x * 0.45)
	panel.position = Vector2(safe.end.x - width, safe.position.y + UiScale.px(8))
	panel.size = Vector2(width, safe.size.y - UiScale.px(16))
	status.position = safe.position + Vector2(UiScale.px(8), UiScale.px(8))
	status.size = Vector2(safe.size.x - width - UiScale.px(16), UiScale.px(100))
	UiScale.control_font(status, 16)
	frame_scroll.layout(UiScale.factor, 0)


func label(ref: TextRef) -> String:
	return labeler.call(ref) if labeler.is_valid() else String(ref.id)


func begin() -> void:
	for child: Node in list.get_children():
		list.remove_child(child)
		child.queue_free()
	buttons.clear()
	waiting = true
	panel.show()
	frame_scroll.reset_pointer()
	frame_scroll.refresh.call_deferred()


func add_button(text: String, action: StringName, value: int, enabled: bool = true) -> void:
	var button: Button = Button.new()
	button.text = text
	button.disabled = not enabled
	UiScale.touch_minimum(button)
	UiScale.control_font(button, 18)
	button.pressed.connect(
		func() -> void:
			if waiting and not paused:
				selected.emit(action, value)
	)
	list.add_child(button)
	buttons.append(button)
	button.focus_entered.connect(frame_scroll.reveal.bind(button))
	frame_scroll.refresh.call_deferred()


func focus_first() -> void:
	for button: Button in buttons:
		if not button.disabled:
			button.grab_focus()
			return


func finish() -> void:
	waiting = false
	frame_scroll.reset_pointer()
	panel.hide()


func _unhandled_input(event: InputEvent) -> void:
	if not waiting or paused:
		return
	# 键盘0/Esc、手柄B、鼠标右键都经 app_cancel；键盘保留原先的按住重复。
	if GameInputActions.pressed(event, &"app_cancel", event is InputEventKey):
		selected.emit(&"cancel", 0)
		get_viewport().set_input_as_handled()


func _input(event: InputEvent) -> void:
	if (
		not waiting
		or paused
		or event is InputEventMouse
		or event is InputEventScreenTouch
		or event is InputEventScreenDrag
	):
		return
	# 当前映射在原生GUI之前处理；松开也不能漏给旧ui_accept。
	var recognized: bool = false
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
			recognized = true
			break
	if not recognized:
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
		return
	if not event.is_pressed():
		get_viewport().set_input_as_handled()
		return
	if GameInputActions.pressed(event, &"app_cancel", true):
		selected.emit(&"cancel", 0)
	elif (
		GameInputActions.pressed(event, &"app_page_up", true)
		or GameInputActions.pressed(event, &"app_page_down", true)
	):
		frame_scroll.turn_page(-1 if GameInputActions.pressed(event, &"app_page_up", true) else 1)
	elif map_navigation:
		var keys: Dictionary[StringName, int] = {
			&"app_right": 0x1c, &"app_left": 0x1d, &"app_up": 0x1e, &"app_down": 0x1f
		}
		for action: StringName in keys:
			if GameInputActions.pressed(event, action, true):
				selected.emit(&"grid", keys[action])
		if GameInputActions.pressed(event, &"app_confirm", true):
			selected.emit(&"pick", 0)
	elif (
		GameInputActions.pressed(event, &"app_up", true)
		or GameInputActions.pressed(event, &"app_down", true)
		or GameInputActions.pressed(event, &"app_left", true)
		or GameInputActions.pressed(event, &"app_right", true)
	):
		var focused: int = -1
		for index: int in buttons.size():
			if buttons[index].has_focus():
				focused = index
		var delta: int = (
			-1
			if (
				GameInputActions.pressed(event, &"app_up", true)
				or GameInputActions.pressed(event, &"app_left", true)
			)
			else 1
		)
		for offset: int in range(1, buttons.size() + 1):
			var next: int = posmod(focused + offset * delta, buttons.size())
			if not buttons[next].disabled:
				buttons[next].grab_focus()
				frame_scroll.reveal(buttons[next])
				break
	elif GameInputActions.pressed(event, &"app_confirm", true):
		for button: Button in buttons:
			if button.has_focus() and not button.disabled:
				button.pressed.emit()
				break
	else:
		return
	get_viewport().set_input_as_handled()
