# 验收：无（RC-120：读档列表高亮第 1 档，鼠标停在第 3 行附近，按 Return 后读进第 3 档）
# 鼠标没真的移动时，悬停不能改键盘焦点：远程桌面补发的原地移动、列表刷新或滚动后行换到光标下，
# 都不算在用鼠标；键盘/手柄按键后要鼠标移开 4 像素以上，悬停才重新接管焦点。
extends GutTest


func after_each() -> void:
	UiScale.configure(1.0, 100)


func _motion(point: Vector2) -> InputEventMouseMotion:
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	return motion


func _key(code: Key) -> InputEventKey:
	var key: InputEventKey = InputEventKey.new()
	key.keycode = code
	key.physical_keycode = code
	key.pressed = true
	return key


func _rows(count: int) -> Array:
	UiScale.configure(1.0, 100)
	var theme: Theme = Theme.new()
	theme.default_font = FontResolver.new().resolve(&"zh_Hans")
	UiSkin.apply(theme, ArtResolver.new())
	var panel: PanelContainer = PanelContainer.new()
	panel.theme = theme
	panel.size = Vector2(500, 400)
	add_child_autofree(panel)
	var scroll: ScrollContainer = ScrollContainer.new()
	panel.add_child(scroll)
	var column: VBoxContainer = VBoxContainer.new()
	scroll.add_child(column)
	var buttons: Array[Button] = []
	for index: int in count:
		var button: Button = Button.new()
		button.text = "存档 %d" % (index + 1)
		button.custom_minimum_size = Vector2(300, 60)
		column.add_child(button)
		buttons.append(button)
	var controller: FrameScrollController = FrameScrollController.new()
	panel.add_child(controller)
	controller.bind(scroll, column, panel, ArtResolver.new(), func() -> bool: return true)
	return [controller, buttons]


func test_stationary_mouse_does_not_steal_keyboard_focus() -> void:
	var made: Array = _rows(4)
	var controller: FrameScrollController = made[0]
	var buttons: Array[Button] = made[1]
	await wait_process_frames(5)
	controller.refresh()
	buttons[0].grab_focus()
	var rest: Vector2 = get_viewport().get_mouse_position()
	# 光标停在第 3 行：远程桌面补发原地移动，引擎随后报鼠标进入第 3 行。
	controller._input(_motion(rest))
	controller._input(_motion(rest + Vector2(1, 1)))
	buttons[2].mouse_entered.emit()
	assert_eq(get_viewport().gui_get_focus_owner(), buttons[0], "鼠标没动，高亮的第 1 档仍是读档对象")
	# 真的移动鼠标后，悬停照常移动选中态。
	controller._input(_motion(rest + Vector2(0, 30)))
	buttons[2].mouse_entered.emit()
	assert_eq(get_viewport().gui_get_focus_owner(), buttons[2], "鼠标移动后悬停移动唯一选中态")


func test_keyboard_after_mouse_locks_hover_until_mouse_moves() -> void:
	var made: Array = _rows(4)
	var controller: FrameScrollController = made[0]
	var buttons: Array[Button] = made[1]
	await wait_process_frames(5)
	controller.refresh()
	var rest: Vector2 = get_viewport().get_mouse_position()
	controller._input(_motion(rest + Vector2(0, 40)))
	buttons[2].mouse_entered.emit()
	assert_eq(get_viewport().gui_get_focus_owner(), buttons[2])
	# 鼠标停在第 3 行，键盘把高亮移回第 1 行；之后列表刷新、原地移动都不能把焦点拉回第 3 行。
	controller._input(_key(KEY_UP))
	buttons[0].grab_focus()
	controller.refresh()
	controller._input(_motion(get_viewport().get_mouse_position()))
	buttons[2].mouse_entered.emit()
	assert_eq(get_viewport().gui_get_focus_owner(), buttons[0], "键盘选中的行不被静止鼠标改掉")
	controller._input(_motion(get_viewport().get_mouse_position() + Vector2(6, 0)))
	buttons[3].mouse_entered.emit()
	assert_eq(get_viewport().gui_get_focus_owner(), buttons[3], "鼠标移开后恢复悬停选中")


## RC-026 的补充（主导 10-31）：鼠标停在第 3 行上，键盘把焦点移到第 1 行后，鼠标不动或只抖动不到 4 像素
## 都不能抢回焦点；在行内真的移动 4 像素以上时（行内移动不再发 mouse_entered），鼠标下的行才取得焦点。
func test_hovered_row_takes_focus_only_after_real_motion() -> void:
	var made: Array = _rows(4)
	var controller: FrameScrollController = made[0]
	var buttons: Array[Button] = made[1]
	await wait_process_frames(5)
	controller.refresh()
	var rest: Vector2 = get_viewport().get_mouse_position()
	controller._input(_motion(rest + Vector2(0, 40)))
	buttons[2].mouse_entered.emit()
	assert_eq(get_viewport().gui_get_focus_owner(), buttons[2], "移动进来的悬停照常给焦点")
	# 键盘把高亮移到第 1 行；鼠标原地或 3 像素以内的移动都不抢回焦点。
	controller._input(_key(KEY_UP))
	buttons[0].grab_focus()
	var mouse: Vector2 = get_viewport().get_mouse_position()
	controller._input(_motion(mouse))
	controller._input(_motion(mouse + Vector2(3, 0)))
	assert_eq(get_viewport().gui_get_focus_owner(), buttons[0], "鼠标没真动，键盘焦点不被抢回")
	# 在第 3 行内真的移动 4 像素以上（不会再发 mouse_entered），鼠标下的行取得焦点。
	controller._input(_motion(mouse + Vector2(12, 0)))
	assert_eq(get_viewport().gui_get_focus_owner(), buttons[2], "鼠标真动后鼠标下的行取得焦点")
	# 鼠标离开所有行后再动，不改焦点。
	buttons[0].grab_focus()
	controller._input(_key(KEY_UP))
	buttons[2].mouse_exited.emit()
	controller._input(_motion(mouse + Vector2(40, 0)))
	assert_eq(get_viewport().gui_get_focus_owner(), buttons[0], "鼠标不在行上时移动不改焦点")
