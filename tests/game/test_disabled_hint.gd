# 验收：无（开局引导，用户 10-26 选定；RC1 已知问题 3）
# 灰掉的菜单项：鼠标悬停、点击，键盘上下停在上面，都在旁边弹出“暂时不能用 / 原因 / 下一步”；
# 灰项照旧不回答菜单。没有说明的灰项保持原样（键盘跳过），但点中或按确认也响拒绝音（RC-160）。
# 点击、按键一律经视口分发（发布配置）：列表的指针控制器、确认键映射都在这条路上。
extends HdReleaseTest

var host: GameUi
var sounds: Array[StringName] = []
var _saved_art: ArtResolver


func before_each() -> void:
	await super.before_each()
	_saved_art = HdMenuLayout.art
	HdMenuLayout.art = ArtResolver.new()
	host = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")
	sounds.clear()
	host.ui_sound.connect(func(sound: StringName) -> void: sounds.append(sound))


func after_each() -> void:
	if host.active:
		host.release_for_quit()
	HdMenuLayout.art = _saved_art
	await super.after_each()


func test_hover_and_click_on_locked_option_show_reason() -> void:
	var answer: Array[Choice] = await _open_menu()
	var locked: Button = host._buttons[0]
	assert_true(locked.disabled)
	await move(locked.get_global_rect().get_center())
	await wait_process_frames(2)
	var bubble: DisabledHint = _bubble()
	assert_not_null(bubble)
	assert_true(bubble.visible, "悬停弹出说明")
	assert_eq(bubble._title.text, host.label(TextRef.ui("facility.locked.title", [locked.text])))
	assert_eq(bubble._reason.text, host.label(TextRef.ui("facility.locked.no_ship")))
	assert_eq(bubble._next.text, host.label(TextRef.ui("facility.locked.no_ship_next")))
	var screen: Rect2 = Rect2(Vector2.ZERO, Vector2(get_window().size))
	var area: Rect2 = bubble.get_global_rect()
	var where: String = "说明 %s 灰项 %s" % [area, locked.get_global_rect()]
	assert_true(screen.encloses(area), "说明不出窗口：" + where)
	assert_false(area.intersects(locked.get_global_rect()), "不挡住灰项：" + where)
	await move(Vector2(4, 4))
	assert_false(bubble.visible, "移开就收起")
	await click_control(locked)
	assert_true(bubble.visible, "点灰项也弹出说明")
	assert_eq(sounds.count(&"reject"), 1, "点灰项发一次拒绝音")
	assert_true(answer.is_empty(), "灰项不回答菜单")
	await click_control(host._buttons[1])
	assert_eq(answer.size(), 1, "灰项之后可用项照常可点")


func test_keyboard_stops_on_locked_option_with_hint_but_cannot_choose_it() -> void:
	var answer: Array[Choice] = await _open_menu()
	host._buttons[1].grab_focus()
	await _key(KEY_UP)
	assert_eq(get_viewport().gui_get_focus_owner(), host._buttons[0], "上移停在带说明的灰项")
	await wait_process_frames(2)
	assert_true(_bubble().visible, "获得焦点即弹出说明")
	await _key(KEY_ENTER)
	assert_eq(sounds.count(&"reject"), 1, "停在带说明的灰项上按确认发一次拒绝音")
	assert_true(answer.is_empty(), "确认灰项不回答")
	await _key(KEY_DOWN)
	assert_false(_bubble().visible)
	await _key(KEY_DOWN)
	assert_ne(get_viewport().gui_get_focus_owner(), host._buttons[2], "没有说明的灰项照旧跳过")


## RC-160：没有说明的灰项被鼠标点中也响拒绝音，仍不回答菜单。
func test_locked_option_without_hint_rejects_click() -> void:
	var answer: Array[Choice] = await _open_menu()
	var plain: Button = host._buttons[2]
	assert_true(plain.disabled)
	await click_control(plain)
	assert_eq(sounds.count(&"reject"), 1, "点没有说明的灰项也发拒绝音")
	assert_null(_bubble(), "没有说明就不弹气泡")
	assert_true(answer.is_empty(), "灰项不回答菜单")


## 在灰项上按下、拖开再松手不算点击，不响拒绝音。
func test_press_on_locked_option_and_release_elsewhere_is_silent() -> void:
	var answer: Array[Choice] = await _open_menu()
	var at: Vector2 = host._buttons[2].get_global_rect().get_center()
	await move(at)
	for down: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.position = at if down else host._buttons[0].get_global_rect().get_center()
		event.global_position = event.position
		get_viewport().push_input(event)
		await get_tree().process_frame
	assert_eq(sounds.count(&"reject"), 0)
	assert_true(answer.is_empty())


func _open_menu() -> Array[Choice]:
	var menu: MenuSpec = MenuSpec.make(&"facility.harbor")
	var locked: MenuOption = MenuOption.make(0, TextRef.ui("facility.harbor.sail"), false)
	locked.hint.assign(
		[TextRef.ui("facility.locked.no_ship"), TextRef.ui("facility.locked.no_ship_next")]
	)
	menu.options.append(locked)
	menu.options.append(MenuOption.make(1, TextRef.ui("facility.harbor.moor")))
	menu.options.append(MenuOption.make(2, TextRef.ui("facility.harbor.supply"), false))
	var answer: Array[Choice] = []
	var task: Callable = func() -> void:
		var choice: Choice = await host.choose(menu)
		answer.append(choice)
	task.call()
	await wait_process_frames(6)
	return answer


func _bubble() -> DisabledHint:
	return host._root.get_node_or_null(^"DisabledHint") as DisabledHint


func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		get_viewport().push_input(event)
		await get_tree().process_frame
