# 验收：无（RC38 鼠标按压、跨栏切换及同帧响应回归）
extends HdReleaseTest

var ui: GameUi
var saved: Array = []
var replies: Array[Choice] = []


func before_each() -> void:
	screen = Vector2i(1920, 1080)
	await super.before_each()
	saved = [
		HdMenuLayout.art, HdMenuLayout.anchor, HdMenuLayout.bottom_align, HdMenuLayout.hide_back
	]
	HdMenuLayout.art = ArtResolver.new()
	HdMenuLayout.bottom_align = false
	HdMenuLayout.hide_back = false
	HdMenuLayout.anchor = Rect2()
	ui = GameUi.new()
	add_child_autofree(ui)
	ui.text_service = TextService.load_from("res://content/text")
	replies.clear()
	ui.answered.connect(func(answer: Choice) -> void: replies.append(answer))


func after_each() -> void:
	if ui.active:
		ui.release_for_quit()
	ui.facility_view.hide()
	HdMenuLayout.art = saved[0]
	HdMenuLayout.anchor = saved[1]
	HdMenuLayout.bottom_align = saved[2]
	HdMenuLayout.hide_back = saved[3]
	await super.after_each()


func _menu(id: StringName) -> MenuSpec:
	var menu: MenuSpec = MenuSpec.make(id)
	menu.title = TextRef.ui("common.yes")
	for i: int in 3:
		menu.options.append(MenuOption.make(10 + i, TextRef.ui("common.yes"), i != 2))
	return menu


func _mouse(at: Vector2, down: bool) -> void:
	var e: InputEventMouseButton = InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	e.pressed = down
	e.position = at
	e.global_position = at
	get_viewport().push_input(e, true)


func test_press_precedes_release_without_changing_hit_rect() -> void:
	ui.choose(_menu(&"combat.information"))
	var choice: HdChoiceView = A3Screens.of(ui).choice
	assert_true(choice.visible)
	await wait_process_frames(4)
	var row: Button = choice.rows()[0]
	var rect: Rect2 = row.get_global_rect()
	_mouse(rect.get_center(), true)
	assert_true(row.has_meta(&"menu_depressed"))
	assert_eq(row.get_global_rect(), rect)
	assert_true(replies.is_empty())
	_mouse(rect.get_center(), false)
	assert_false(row.has_meta(&"menu_depressed"))
	assert_false(ui.active)
	assert_eq(replies.size(), 1)


func test_facility_parent_switch_rechecks_enabled_and_restores_child() -> void:
	var menu: MenuSpec = _menu(&"facility.bank")
	var answers: Array[int] = []
	ui.facility_view._art = HdMenuLayout.art
	ui.facility_view.facility = &"bank"
	ui.facility_view.show()
	var run: Callable = func() -> void:
		for n: int in 3:
			var pick: Choice = await ui.choose(menu)
			if pick.cancelled:
				return
			answers.append(pick.value)
			await ui.input_number(TextRef.ui("common.yes"), 0, 30)
	run.call()
	await wait_process_frames(5)
	var first: Vector2 = ui._buttons[0].get_global_rect().get_center()
	var target: Vector2 = ui._buttons[1].get_global_rect().get_center()
	var locked: Vector2 = ui._buttons[2].get_global_rect().get_center()
	ui.submit(Choice.answer(10))
	assert_eq(ui._kind, &"number")
	await wait_process_frames(4)
	assert_true(ui.facility_view.has_node(HdNumberGhost.NAME))
	_mouse(locked, true)
	_mouse(locked, false)
	assert_eq(answers, [10])
	_mouse(target, true)
	assert_eq(answers, [10])
	_mouse(target, false)
	await wait_process_frames(1)
	assert_eq(answers, [10, 11])
	assert_eq(replies.size(), 3)
	if replies.size() == 3:
		assert_true(replies[1].cancelled)
	assert_eq(ui._kind, &"number")
	await wait_process_frames(4)
	_mouse(first, true)
	_mouse(first, false)
	await wait_process_frames(1)
	assert_eq(answers, [10, 11, 10])
	ui.cancel()


func test_hold_drag_and_right_click_do_not_submit_a_row() -> void:
	ui.choose(_menu(&"combat.information"))
	await wait_process_frames(4)
	var row: Button = A3Screens.of(ui).choice.rows()[0]
	var point: Vector2 = row.get_global_rect().get_center()
	_mouse(point, true)
	var drag: InputEventMouseMotion = InputEventMouseMotion.new()
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	drag.position = point + Vector2(0, 100)
	get_viewport().push_input(drag, true)
	assert_false(row.has_meta(MenuPress.DOWN))
	_mouse(drag.position, false)
	assert_true(replies.is_empty())
	var back: InputEventMouseButton = InputEventMouseButton.new()
	back.button_index = MOUSE_BUTTON_RIGHT
	back.pressed = true
	get_viewport().push_input(back, true)
	assert_false(ui.active)
	assert_eq(replies.size(), 1)
	assert_true(replies[0].cancelled)


func test_parent_rejects_changed_or_disabled_choice() -> void:
	var parent: MenuSpec = _menu(&"facility.bank")
	var run: Callable = func() -> void:
		await ui.input_number(TextRef.ui("common.yes"), 0, 30)
		parent.options[1].enabled = false
		await ui.choose(parent)
	run.call()
	ui.navigation.select_parent(parent.id, 11)
	await wait_process_frames(2)
	assert_eq(replies.size(), 1)
	assert_true(ui.active)
	assert_eq(ui.menu_id, parent.id)
	ui.cancel()


func test_native_button_pops_back_when_hidden() -> void:
	var button: Button = Button.new()
	button.size = Vector2(150, 60)
	button.position = Vector2(800, 400)
	ui.add_child(button)
	await wait_process_frames(2)
	assert_true(button.button_down.has_connections())
	var move: InputEventMouseMotion = InputEventMouseMotion.new()
	move.position = button.get_global_rect().get_center()
	move.global_position = move.position
	get_viewport().push_input(move, true)
	_mouse(move.position, true)
	assert_true(button.has_meta(MenuPress.DOWN))
	button.hide()
	assert_false(button.has_meta(MenuPress.DOWN))
	_mouse(move.position, false)
	assert_true(replies.is_empty())
