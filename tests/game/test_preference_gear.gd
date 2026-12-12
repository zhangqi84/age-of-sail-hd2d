# 需求：REQ-M13-INPUT   验收：ACC-M13-INPUT
# #424 用户验收：HD 标题画面的“显示偏好”收成齿轮，按下功能不变；悬停或聚焦时显示提示，
# 键盘与手柄可用上下键在标题菜单与齿轮之间选到。10-26 起离开标题画面也保持齿轮（各画面统一），
# 只有海战时不获焦点。
extends HdReleaseTest


func test_gear_mode_shows_icon_and_tip_on_focus() -> void:
	# 单独的视口，GUT 自己的面板挡不到点击。
	var canvas: SubViewport = SubViewport.new()
	canvas.size = Vector2i(1920, 1080)
	add_child_autofree(canvas)
	var host: Control = Control.new()
	canvas.add_child(host)
	host.size = Vector2(1920, 1080)
	var button: Button = Button.new()
	host.add_child(button)
	button.position = Vector2(600, 300)
	var gear: PreferenceGear = PreferenceGear.new(button, ArtResolver.new(), host)
	var pressed: Array[int] = []
	button.pressed.connect(func() -> void: pressed.append(1))
	gear.apply(true, "显示偏好")
	assert_eq(button.text, "", "齿轮不带文字")
	assert_not_null(button.icon)
	assert_eq(button.focus_mode, Control.FOCUS_ALL, "键盘手柄可选到")
	assert_false(gear.tip.visible, "未悬停未聚焦时不显示提示")
	button.grab_focus()
	await get_tree().process_frame
	assert_true(gear.tip.visible, "聚焦时显示提示")
	var tip_label: Label = gear.tip.get_child(0)
	assert_eq(tip_label.text, "显示偏好")
	await RealInput.press(self, button)
	assert_eq(pressed.size(), 1, "按下功能不变")
	assert_false(gear.tip.visible, "点过齿轮后提示收起，不挂在设置页上")
	button.release_focus()
	# 换回键盘：指针移开，再按一个键（RC-278：最近用鼠标时，拿回焦点不挂提示）。
	await RealInput.move(get_tree(), canvas, Vector2(20, 20))
	var key: InputEventKey = InputEventKey.new()
	key.keycode = KEY_SHIFT
	key.physical_keycode = KEY_SHIFT
	key.pressed = true
	canvas.push_input(key)
	await get_tree().process_frame
	button.grab_focus()
	await get_tree().process_frame
	assert_true(gear.tip.visible, "焦点移走再回来，提示照常")
	gear.set_title(false, "显示偏好")
	await get_tree().process_frame
	assert_eq(button.text, "", "离开标题画面仍是齿轮")
	assert_not_null(button.icon)
	assert_eq(button.focus_mode, Control.FOCUS_ALL, "其余画面也能用键盘手柄选到")
	gear.battle = true
	gear.set_title(false, "显示偏好")
	assert_eq(button.text, "", "海战时也是齿轮")
	assert_eq(button.focus_mode, Control.FOCUS_NONE, "海战时不抢指令面板的方向键")
	assert_false(gear.tip.visible)


func test_title_menu_up_down_reaches_gear() -> void:
	var host: GameUi = GameUi.new()
	host.text_service = TextService.new()
	add_child_autofree(host)
	var options: Array[MenuOption] = [
		MenuOption.make(0, TextRef.ui("test")), MenuOption.make(1, TextRef.ui("test"))
	]
	host.choose(MenuSpec.make(&"app.title", options))
	await get_tree().process_frame
	var gear: Button = Button.new()
	gear.focus_mode = Control.FOCUS_ALL
	add_child_autofree(gear)
	host.title_extra = gear
	var first: Button = host._buttons[0]
	first.grab_focus()
	_press(host, KEY_UP)
	assert_true(gear.has_focus(), "首行再按上选到齿轮")
	_press(host, KEY_DOWN)
	assert_true(first.has_focus(), "齿轮按下回到首行")
	host.title_extra = null
	_press(host, KEY_UP)
	assert_false(gear.has_focus(), "未注入时不进入循环")


func _press(host: GameUi, keycode: Key) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = keycode
	event.physical_keycode = keycode
	event.pressed = true
	host._unhandled_input(event)


## #424 用户验收：标题菜单的选项行收窄到最宽一项，在面板里左右对称居中。
func test_title_rows_are_centered_in_panel() -> void:
	var host: GameUi = GameUi.new()
	host.text_service = TextService.new()
	add_child_autofree(host)
	var options: Array[MenuOption] = [
		MenuOption.make(0, TextRef.ui("test")), MenuOption.make(1, TextRef.ui("test"))
	]
	host.choose(MenuSpec.make(&"app.title", options))
	await get_tree().process_frame
	var previous: Rect2 = HdMenuLayout.anchor
	HdMenuLayout.anchor = Rect2(760, 600, 600, 344)
	var width: float = 600.0 * UiScale.factor / 1.5
	HdMenuLayout.center_rows(host)
	var margins: StyleBox = host._scroll.get_theme_stylebox(&"panel")
	var left: float = margins.get_content_margin(SIDE_LEFT)
	assert_eq(left, margins.get_content_margin(SIDE_RIGHT), "左右留白对称")
	var widest: float = 0.0
	for button: Button in host._buttons:
		widest = maxf(widest, button.get_combined_minimum_size().x)
	var inner: float = width - host._panel.get_theme_stylebox(&"panel").get_minimum_size().x
	assert_almost_eq(left * 2.0 + widest, inner, 0.5, "行宽收到最宽一项")
	HdMenuLayout.anchor = previous
