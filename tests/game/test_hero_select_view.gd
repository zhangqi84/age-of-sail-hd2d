# 验收：无（APP-5 / UI-17 选主角画面：docs/art/ui-hd2d.md §6.12 方案 A，new-game-flow.md §2.2）
# 规则层仍是 app.heroes 菜单、hero_confirm、名、姓、name_confirm 五问；画面只替换表现：
# 头像格切换即时更新资料；确认时盖出航确认面板（用户 10-26 方案 A），“出航”一次答完后四问，
# “重选主角”、Esc 回答否；Esc/返回回标题；其他确认照常弹框。
extends HdReleaseTest

var host: GameUi
var view: HeroSelectView
var original_size: Vector2i


func before_each() -> void:
	await super.before_each()
	GameInputActions.register()
	original_size = get_window().size
	get_window().size = Vector2i(1280, 720)
	UiScale.configure(1.0, 100, Vector2(1280, 720))
	host = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")
	view = HeroSelectView.new()
	view.labeler = host.label
	view.host = host
	host.add_child(view)
	view.set_art(ArtResolver.new(), null)
	host.hero_select = view
	view.set_profiles(_profiles(6))


func after_each() -> void:
	if host.active:
		host.release_for_quit()
	get_window().size = original_size
	await get_tree().process_frame
	await super.after_each()


func test_profiles_read_from_state_without_writing() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	assert_true(session.reset_title())
	var before: Dictionary = session.ctx.state.to_dict()
	var profiles: Array[HeroProfile] = HeroProfile.read_all(session, host.label)
	assert_eq(profiles.size(), data.selectable_heroes().size())
	for profile: HeroProfile in profiles:
		assert_false(profile.full_name.is_empty(), "主角全名")
		assert_eq(profile.abilities.size(), HeroProfile.ABILITIES.size())
	assert_eq(session.ctx.state.to_dict(), before, "只读，不写状态")


func test_menu_opens_view_and_arrow_keys_switch_hero() -> void:
	var answer: Array[Choice] = []
	_choose(answer)
	await wait_process_frames(2)
	assert_true(view.visible)
	assert_true(host.is_menu_ready(), "选主角画面打开时菜单视为就绪")
	assert_eq(view.selected_index(), 0)
	_press(&"app_right")
	assert_eq(view.selected_index(), 1, "右移到第二位")
	_press(&"app_left")
	_press(&"app_left")
	assert_eq(view.selected_index(), 5, "一排头像左右循环")
	_press(&"app_left")
	_press(&"app_left")
	assert_eq(view.selected_index(), 3)
	_press(&"app_confirm")
	await wait_process_frames(1)
	assert_eq(answer.size(), 1)
	assert_false(answer[0].cancelled)
	assert_eq(answer[0].value, 3, "回答焦点所在主角的选项值")


func test_down_reaches_confirm_then_back_and_up_returns_to_face() -> void:
	var answer: Array[Choice] = []
	_choose(answer)
	await wait_process_frames(2)
	for step: int in 4:
		_press(&"app_right")
	_press(&"app_down")
	assert_eq(get_viewport().gui_get_focus_owner(), view._accept)
	_press(&"app_down")
	assert_eq(get_viewport().gui_get_focus_owner(), view._back)
	_press(&"app_up")
	assert_eq(get_viewport().gui_get_focus_owner(), view._accept)
	_press(&"app_up")
	assert_eq(get_viewport().gui_get_focus_owner(), view._cells[4], "回到当前头像")
	_press(&"app_down")
	_press(&"app_confirm")
	await wait_process_frames(1)
	assert_eq(answer[0].value, 4)


func test_mouse_single_click_selects_double_click_confirms() -> void:
	var answer: Array[Choice] = []
	_choose(answer)
	await wait_process_frames(2)
	var cell: Button = view._cells[2]
	await RealInput.move(get_tree(), get_viewport(), cell.get_global_rect().get_center())
	assert_eq(view.selected_index(), 0, "悬停其他主角头像不自动切人")
	await _click(cell, false)
	assert_eq(view.selected_index(), 2)
	assert_true(answer.is_empty(), "单击只换主角并锁定")
	await RealInput.move(get_tree(), get_viewport(), view._cells[4].get_global_rect().get_center())
	assert_eq(view.selected_index(), 2, "移向确定按钮途中划过其他头像仍保持锁定")
	await _click(cell, true)
	await wait_process_frames(1)
	assert_eq(answer.size(), 1)
	assert_eq(answer[0].value, 2)


func test_back_returns_to_title_as_cancel() -> void:
	var answer: Array[Choice] = []
	_choose(answer)
	await wait_process_frames(2)
	await RealInput.press(self, view._back)
	await wait_process_frames(1)
	assert_true(answer[0].cancelled, "返回与 Esc 相同，回标题")
	assert_false(view.visible)


func test_hero_confirm_opens_departure_panel_with_prefilled_names() -> void:
	await _open_departure(1)
	var panel: DeparturePanel = view.departure()
	assert_true(view.is_confirming())
	assert_true(panel.visible, "盖上出航确认面板")
	assert_false(host._panel.visible, "不另弹是/否框")
	assert_eq(view.selected_index(), 1, "确认时保持所选主角")
	assert_eq(panel._name.text, "主角1・测试")
	assert_eq(panel.edits()[0].text, "主角1", "名预填")
	assert_eq(panel.edits()[1].text, "测试", "姓预填")
	assert_eq(get_viewport().gui_get_focus_owner(), panel.go, "焦点默认在“出航”（手柄按 A 即出航）")
	_press(&"app_left")
	assert_eq(view.selected_index(), 1, "面板打开时方向键不换主角")


func test_depart_by_controller_answers_all_five_questions_with_defaults() -> void:
	var answers: Array[Choice] = await _open_departure(2)
	_pad(JOY_BUTTON_A)
	await wait_process_frames(1)
	assert_eq(answers[0].value, 1, "手柄 A 即出航，第一次“可以了吗？”答是")
	await _finish_rule_questions(answers)
	assert_eq(answers.size(), 4)
	for index: int in [1, 2]:
		assert_eq(answers[index].value, 3, "没改的名字按空提交，保留原名")
		assert_eq(answers[index].text, "")
	assert_eq(answers[3].value, 1, "第二次“可以了吗？”自动答是")
	assert_false(host._panel.visible, "名、姓输入不弹框")


func test_depart_by_keyboard_after_editing_names() -> void:
	var answers: Array[Choice] = await _open_departure(0)
	var panel: DeparturePanel = view.departure()
	_press(&"app_up")
	_press(&"app_up")
	assert_eq(get_viewport().gui_get_focus_owner(), panel.edits()[0], "上移到名")
	panel.edits()[0].text = "  若望\t"
	panel.edits()[0].text_submitted.emit(panel.edits()[0].text)
	assert_eq(get_viewport().gui_get_focus_owner(), panel.edits()[1], "名里回车到姓")
	panel.edits()[1].text = "法雷尔"
	panel.edits()[1].text_submitted.emit(panel.edits()[1].text)
	assert_eq(get_viewport().gui_get_focus_owner(), panel.go, "姓里回车到“出航”，不直接出航")
	assert_true(answers.is_empty())
	_press(&"app_confirm")
	await wait_process_frames(1)
	await _finish_rule_questions(answers)
	assert_eq(answers[1].value, 1)
	assert_eq(answers[1].text, "若望", "去掉首尾空白与控制字符")
	assert_eq(answers[2].value, 1)
	assert_eq(answers[2].text, "法雷尔")
	assert_eq(answers[3].value, 1)


func test_real_keys_move_inside_departure_panel() -> void:
	var answers: Array[Choice] = await _open_departure(0)
	var panel: DeparturePanel = view.departure()
	host.active = true
	for code: Key in [KEY_UP, KEY_UP]:
		await _key(code)
	assert_eq(get_viewport().gui_get_focus_owner(), panel.edits()[0], "真实方向键上移到名")
	await _key(KEY_ENTER)
	assert_eq(get_viewport().gui_get_focus_owner(), panel.edits()[1], "名里回车到姓")
	await _key(KEY_ENTER)
	assert_eq(get_viewport().gui_get_focus_owner(), panel.go, "姓里回车到“出航”")
	assert_true(answers.is_empty(), "回车不直接出航")
	await _key(KEY_ENTER)
	assert_eq(answers.size(), 1, "焦点在“出航”时回车出航")


func test_depart_by_mouse_click() -> void:
	var answers: Array[Choice] = await _open_departure(3)
	await RealInput.press(self, view.departure().go)
	await wait_process_frames(1)
	await _finish_rule_questions(answers)
	var values: Array = answers.map(func(choice: Choice) -> int: return choice.value)
	assert_eq(values, [1, 3, 3, 1])


func test_reselect_and_escape_answer_no_and_close_panel() -> void:
	var answers: Array[Choice] = await _open_departure(1)
	await RealInput.press(self, view.departure().back)
	await wait_process_frames(1)
	assert_eq(answers[0].value, 0, "重选主角回答否，规则层回到选择")
	assert_false(view.departure().visible)
	var again: Array[Choice] = []
	_confirm(TextRef.ui("new_game.hero_confirm"), again)
	await wait_process_frames(1)
	_pad(JOY_BUTTON_B)
	await wait_process_frames(1)
	assert_true(again[0].cancelled, "Esc/B 与重选主角相同")
	assert_eq(again[0].value, 0)
	var later: Array[Choice] = []
	_confirm(TextRef.ui("new_game.name_confirm"), later)
	await wait_process_frames(1)
	assert_true(host._panel.visible, "没出航时第二次确认不自动回答")
	assert_true(later.is_empty())


func test_name_with_missing_glyph_stays_in_panel() -> void:
	var answers: Array[Choice] = await _open_departure(0)
	var panel: DeparturePanel = view.departure()
	panel.edits()[1].text = ""
	await RealInput.press(self, panel.go)
	await wait_process_frames(1)
	assert_true(answers.is_empty(), "缺字不出航")
	assert_true(panel.visible)
	assert_eq(get_viewport().gui_get_focus_owner(), panel.edits()[1], "焦点回到出错的一栏")
	assert_string_contains(panel.warning(), "")


func test_other_confirm_questions_use_normal_dialog() -> void:
	var answer: Array[Choice] = []
	_confirm(TextRef.ui("common.confirm"), answer)
	await wait_process_frames(1)
	assert_false(view.visible)
	assert_true(host._panel.visible)


func test_other_menus_hide_view() -> void:
	var answer: Array[Choice] = []
	_choose(answer)
	await wait_process_frames(2)
	host.submit(Choice.answer(0))
	var menu: MenuSpec = MenuSpec.make(&"app.title")
	menu.options.append(MenuOption.make(0, TextRef.ui("common.confirm")))
	var other: Array[Choice] = []
	_run_choose(menu, other)
	await wait_process_frames(1)
	assert_false(view.visible)
	assert_true(host._panel.visible)


func test_layout_fits_minimum_and_1080p_windows() -> void:
	var answer: Array[Choice] = []
	_choose(answer)
	for size: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(1280, 800)]:
		get_window().size = size
		UiScale.configure(1.0, 100, Vector2(size))
		view._layout()
		await wait_process_frames(1)
		var screen: Rect2 = Rect2(Vector2.ZERO, Vector2(size))
		var controls: Array[Control] = [
			view._grid_panel, view._info_panel, view._accept, view._back, view._info_title
		]
		for control: Control in controls:
			assert_true(screen.encloses(control.get_global_rect()), "%s 在窗口内：%s" % [size, control])
		assert_false(
			view._grid_panel.get_global_rect().intersects(view._info_panel.get_global_rect()),
			"底栏与资料卡不重叠"
		)
		for cell: Button in view._cells:
			assert_true(
				view._grid_panel.get_global_rect().encloses(cell.get_global_rect()),
				"%s 头像在底栏内" % size
			)


func test_summary_sits_inside_card_below_tag() -> void:
	var answer: Array[Choice] = []
	_choose(answer)
	await wait_process_frames(2)
	assert_false(view._summary.visible, "简介文案未入库时不占位")
	var profiles: Array[HeroProfile] = _profiles(6)
	profiles[0].tag = "测试身份"
	profiles[0].summary = "简介正文。".repeat(30)
	view.set_profiles(profiles)
	await wait_process_frames(1)
	assert_true(view._summary.visible)
	assert_true(view._summary_tag.visible)
	assert_eq(view._summary.max_lines_visible, 4, "正文最多 4 行，超出截断")
	assert_lt(
		view._summary_tag.get_global_rect().position.y,
		view._summary.get_global_rect().position.y,
		"标签在正文之上"
	)
	var area: Rect2 = view._summary.get_global_rect()
	assert_true(view._info_panel.get_global_rect().encloses(area), "简介在资料窗内")
	assert_lt(area.end.y, view._grid_panel.get_global_rect().position.y, "简介在底栏之上")


func _profiles(count: int) -> Array[HeroProfile]:
	var result: Array[HeroProfile] = []
	for index: int in count:
		var profile: HeroProfile = HeroProfile.new()
		profile.value = index
		profile.id = index
		profile.short_name = "主角%d" % index
		profile.full_name = "主角%d・测试" % index
		profile.nation = "葡萄牙"
		profile.age = 18 + index
		profile.port = "里斯本"
		profile.first_name = "主角%d" % index
		profile.last_name = "测试"
		profile.abilities = [["统率", 50 + index], ["剑术", 60], ["航海", 70]]
		result.append(profile)
	return result


func _choose(sink: Array[Choice]) -> void:
	var menu: MenuSpec = MenuSpec.make(HeroSelectView.MENU)
	for index: int in 6:
		menu.options.append(MenuOption.make(index, TextRef.ui("hero.%d" % index)))
	_run_choose(menu, sink)


func _run_choose(menu: MenuSpec, sink: Array[Choice]) -> void:
	var task: Callable = func() -> void:
		var choice: Choice = await host.choose(menu)
		sink.append(choice)
	task.call()


func _confirm(question: TextRef, sink: Array[Choice]) -> void:
	var task: Callable = func() -> void:
		var choice: Choice = await host.confirm(question)
		sink.append(choice)
	task.call()


## 选第 hero 位并打开出航确认面板；返回收集后续回答的数组（首项为第一次“可以了吗？”）。
func _open_departure(hero: int) -> Array[Choice]:
	var picked: Array[Choice] = []
	_choose(picked)
	await wait_process_frames(2)
	view._cells[hero].grab_focus()
	_press(&"app_confirm")
	await wait_process_frames(1)
	var answers: Array[Choice] = []
	_confirm(TextRef.ui("new_game.hero_confirm"), answers)
	await wait_process_frames(1)
	return answers


## 按规则层顺序再问名、姓和第二次“可以了吗？”，回答依次追加进 answers。
func _finish_rule_questions(answers: Array[Choice]) -> void:
	for part: int in 2:
		var choice: Choice = await host.input_name(TextRef.ui("new_game.name.%d" % part), 6)
		answers.append(choice)
	var confirmed: Choice = await host.confirm(TextRef.ui("new_game.name_confirm"))
	answers.append(confirmed)


func _press(action: StringName) -> void:
	var event: InputEventAction = InputEventAction.new()
	event.action = action
	event.pressed = true
	host._unhandled_input(event)


func _key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		get_viewport().push_input(event)
		await wait_process_frames(1)


func _pad(button: JoyButton) -> void:
	var event: InputEventJoypadButton = InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = true
	host._unhandled_input(event)


func _click(cell: Button, double: bool) -> void:
	await RealInput.press(self, cell)
	if not double:
		return
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	event.pressed = true
	event.double_click = true
	event.position = cell.get_global_rect().get_center()
	event.global_position = event.position
	get_viewport().push_input(event)
	await wait_process_frames(2)
