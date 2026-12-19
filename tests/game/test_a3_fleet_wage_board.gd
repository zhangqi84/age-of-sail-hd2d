# 验收：无（A3 ⑩ 舰队人事·酬金设定一屏，定稿帧 20，界面新增；作答仍是人物 id 与金额）
extends GutTest

var host: GameUi
var art: ArtResolver
var window_size: Vector2i


func before_each() -> void:
	GameInputActions.register()
	window_size = get_window().size
	get_window().size = Vector2i(1280, 720)
	UiScale.configure(1.0, 100, Vector2(1280, 720))
	art = HdMenuLayout.art
	HdMenuLayout.art = ArtResolver.new()
	host = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")


func after_each() -> void:
	if host.active:
		host.release_for_quit()
	HdMenuLayout.art = art
	get_window().size = window_size
	await get_tree().process_frame


func _people() -> FleetPanelSpec:
	var options: Array[MenuOption] = []
	var rows: Array[Dictionary] = []
	var wages: Array[int] = [300, 280, 250]
	for index: int in wages.size():
		options.append(MenuOption.make(10 + index, TextRef.ui("fleet.hero")))
		rows.append({"name": TextRef.ui("fleet.hero"), "wage": wages[index]})
	return FleetPanelSpec.make_panel(
		&"city.sidebar.wage.person", options, FleetPanelSpec.WAGE, rows
	)


func _board() -> FleetWageBoard:
	return A3Screens.of(host).fleet_wage


func test_pick_person_then_amount_in_place_floor_is_current_wage() -> void:
	var answers: Array[Choice] = []
	var ask: Callable = func(menu: MenuSpec) -> void: answers.append(await host.choose(menu))
	ask.call(_people())
	await wait_process_frames(2)
	var board: FleetWageBoard = _board()
	assert_true(board.visible, "酬金设定一屏接管选人")
	assert_true(FleetPanelShell.open)
	assert_eq(board.rows().size(), 3)
	var note: Label = board.shell.find_child("Note", true, false) as Label
	assert_string_contains(note.text, "830", "页脚写每月工资合计")
	board._pick(2)
	await wait_process_frames(2)
	assert_eq(answers[0].value, 12, "选人作答是人物 id")
	assert_true(board.wants_number())
	HdNumberInput.initial = 250
	var number: FleetNumberSpec = A3Screens.of(host).number_spec(
		TextRef.ui("wage.prompt", ["x", 250, 2000]), 0, 2000
	)
	assert_not_null(number, "金额题改由本屏就地作答")
	number.spoken = "恩斯特的薪水定为多少？"
	ask.call(number)
	await wait_process_frames(2)
	assert_eq(board.value(), 250, "金额从现薪起")
	var line: Label = board.shell.find_child("Ask", true, false) as Label
	assert_not_null(line, "会计问薪那句写在面板里（对白框被面板盖住时收起）")
	assert_eq(line.text, number.spoken)
	var detail: Control = board.shell.find_child("Detail", true, false) as Control
	var done: Control = board.shell.done_button()
	assert_lt(detail.get_global_rect().end.y, done.get_global_rect().position.y, "右栏不压页脚与“确定”")
	var zero: InputEventKey = InputEventKey.new()
	zero.keycode = KEY_0
	zero.unicode = 48
	zero.pressed = true
	get_viewport().push_input(zero)
	await wait_process_frames(2)
	assert_true(host.active, "数字 0 不触发取消")
	var edit: LineEdit = board._field.get_line_edit()
	edit.text = "450"
	edit.text_changed.emit(edit.text)
	assert_eq(board.value(), 450)
	edit.text = "250"
	edit.text_changed.emit(edit.text)
	edit.release_focus()
	board._step(-10)
	assert_eq(board.value(), 250, "下限是现薪，圆钮到此为止")
	board._step(50)
	board._step(10)
	assert_eq(board.value(), 310)
	assert_eq(board.totals(), Vector2i(830, 890), "页脚按金额框预算改后合计")
	board._done()
	await wait_process_frames(2)
	assert_eq(answers[1].value, 310, "“确定”交金额")


func test_confirm_without_person_leaves_list() -> void:
	var answers: Array[Choice] = []
	var ask: Callable = func(menu: MenuSpec) -> void: answers.append(await host.choose(menu))
	ask.call(_people())
	await wait_process_frames(2)
	_board()._done()
	await wait_process_frames(2)
	assert_eq(answers.size(), 1)
	assert_true(answers[0].cancelled, "没在调金额时“确定”退出名单")
	assert_false(FleetPanelShell.open)


func test_body_text_not_below_19px_at_1280() -> void:
	var ask: Callable = func(menu: MenuSpec) -> void: await host.choose(menu)
	ask.call(_people())
	await wait_process_frames(2)
	for label: Label in _board().shell.find_children("*", "Label", true, false):
		if label.text.is_empty():
			continue
		assert_gte(label.get_theme_font_size(&"font_size"), 19, "1280 档正文不小于 19 号：%s" % label.text)


func test_pick_moves_highlight_and_detail_to_picked_person() -> void:
	var ask: Callable = func(menu: MenuSpec) -> void: await host.choose(menu)
	var spec: FleetPanelSpec = _people()
	spec.rows[0]["wage"] = 999
	ask.call(spec)
	await wait_process_frames(2)
	var board: FleetWageBoard = _board()
	board._set_focus(2)
	await wait_process_frames(1)
	board._pick(0)
	await wait_process_frames(2)
	var picked: StyleBoxFlat = board.rows()[0].get_theme_stylebox(&"normal") as StyleBoxFlat
	assert_eq(picked.bg_color, FleetPanelShell.PICKED_FILL, "选中的这一位金底（婉拒时也一样）")
	var change: Label = board.shell.find_child("Change", true, false) as Label
	assert_string_contains(change.text, "999", "右栏换成选中的这一位")


# RC-420：按下人物行与松开之间来了界面倍率通知（倍率也变了），这次点击照样作答。
func test_rc420_row_click_survives_scale_announce() -> void:
	var answers: Array[Choice] = []
	var ask: Callable = func(menu: MenuSpec) -> void: answers.append(await host.choose(menu))
	ask.call(_people())
	await wait_process_frames(2)
	await ScaleClick.press_through_announce(self, _board().rows()[2], 125)
	await wait_process_frames(2)
	assert_eq(answers.size(), 1, "按着时来的倍率通知不吞点击")
	if not answers.is_empty():
		assert_eq(answers[0].value, 12)


func test_confirm_wage_step_after_overflow() -> void:
	var answers: Array[Choice] = []
	var ask: Callable = func(menu: MenuSpec) -> void: answers.append(await host.choose(menu))
	ask.call(_people())
	await wait_process_frames(2)
	var board: FleetWageBoard = _board()
	board._pick(2)
	await wait_process_frames(2)
	answers.clear()
	HdNumberInput.initial = 250
	ask.call(A3Screens.of(host).number_spec(TextRef.ui("wage.prompt", ["x", 250, 2000]), 0, 2000))
	await wait_process_frames(2)
	var box: SpinBox = board._field
	var edit: LineEdit = box.get_line_edit()
	var ink: Color = edit.get_theme_color(&"font_color")
	await RealInput.type_digits(box, "9999")
	assert_true(box.has_meta(&"dirty_text"))
	assert_ne(edit.get_theme_color(&"font_color"), ink)
	var steps: Node = board.shell.find_child("Steps", true, false)
	await RealInput.press(self, steps.get_child(0) as Button)
	await wait_process_frames(2)
	assert_false(box.has_meta(&"dirty_text"))
	assert_eq(edit.get_theme_color(&"font_color"), ink)
	await RealInput.press(self, board.shell.done_button())
	assert_eq(answers.size(), 1)
	if answers.size() == 1:
		assert_false(answers[0].cancelled)
		assert_eq(answers[0].value, 1950)
