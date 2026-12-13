class_name MenuFocus
extends RefCounted
## 普通菜单建完后的初始焦点（A2 城市 07）：MenuSpec.initial_focus 指定选项值时，焦点改落到那一行；
## 没指定、那行灰掉或不是逐行按钮（表格、存档列表等）时，保持 HdConfirmLayout.focus_default 的结果。


static func finish(ui: GameUi, menu: MenuSpec) -> void:
	ui._finish_build()
	var row: Button = button_for(ui, menu)
	if row != null:
		row.grab_focus()


## initial_focus 对应的那一行按钮；找不到或不可选时返回 null。
static func button_for(ui: GameUi, menu: MenuSpec) -> Button:
	if menu.initial_focus < 0 or is_instance_valid(ui._table_panel):
		return null
	var options: Array[MenuOption] = InfoWindow.buttons_of(menu)
	for index: int in mini(options.size(), ui._buttons.size()):
		if options[index].value == menu.initial_focus:
			var button: Button = ui._buttons[index]
			return null if button.disabled else button
	return null


static func is_hover_motion(event: InputEvent) -> bool:
	return (
		event is InputEventMouseMotion
		and (event as InputEventMouseMotion).button_mask == 0
		and event.device != InputEvent.DEVICE_ID_EMULATION
	)


static func can_hover(button: Button) -> bool:
	return (
		button.is_visible_in_tree()
		and button.mouse_filter != Control.MOUSE_FILTER_IGNORE
		and not button.disabled
		and button.modulate.a > 0
		and not button.has_focus()
	)


## 独立面板只对实际落在按钮上的鼠标移动作出响应，重排、滚轮、拖动、触摸都不改变选项。
## 默认和方向键共用控件焦点。自行维护行号的面板传入对应的选行方法，不触发 pressed。
static func follow_pointer(
	button: Button, allowed: Callable = Callable(), select: Callable = Callable()
) -> void:
	button.gui_input.connect(_motion.bind(button, allowed, select))
	button.mouse_exited.connect(button.remove_meta.bind(&"hover_anchor"))


static func _motion(event: InputEvent, button: Button, allowed: Callable, select: Callable) -> void:
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if not is_hover_motion(event):
		return
	var owner: Control = button.get_viewport().gui_get_focus_owner()
	if owner is LineEdit or owner is TextEdit or (allowed.is_valid() and not allowed.call()):
		return
	# 光标停在原按钮上时，方向键移走焦点后要等鼠标真的移动才接管。
	var point: Vector2 = motion.global_position
	var anchor: Vector2 = button.get_meta(&"hover_anchor", Vector2.INF)
	if not button.has_focus() and point.distance_to(anchor) < FrameScrollController.HOVER_SLOP:
		return
	button.set_meta(&"hover_anchor", point)
	if not can_hover(button):
		return
	if select.is_valid():
		select.call()
	elif button.focus_mode != Control.FOCUS_NONE:
		button.grab_focus()
