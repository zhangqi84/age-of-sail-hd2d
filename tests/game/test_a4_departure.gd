# 验收：无（A4 新-05/06/07 出航确认卡定稿帧：问句作标题、名姓两栏直接可改、输入框里取消只退出输入框、缺字警示）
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


# A4 新-05：原版问句作标题，全名随输入变；取焦点的一栏显示“已输入／上限”。
func test_card_titles_with_question_and_name_follows_typing() -> void:
	await _open(0)
	var panel: DeparturePanel = view.departure()
	assert_eq(panel._title.text, host.label(TextRef.ui("new_game.hero_confirm")))
	assert_eq(panel._name.text, "主角0・测试")
	assert_false(panel._counts[0].visible, "焦点在“出航”时不显示计数")
	_press(&"app_up")
	_press(&"app_up")
	var first: LineEdit = panel.edits()[0]
	assert_true(panel._counts[0].visible)
	assert_eq(panel._counts[0].text, "3／%d" % panel.limit)
	first.text = "若望"
	first.text_changed.emit(first.text)
	assert_eq(panel._name.text, "若望・测试", "全名随输入变")
	assert_eq(panel._counts[0].text, "2／%d" % panel.limit)
	first.text = ""
	first.text_changed.emit(first.text)
	assert_eq(panel._name.text, "主角0・测试", "空着等于用原名")
	assert_true(panel._rings[0].visible, "取焦点的一栏描金框")
	assert_false(panel._rings[1].visible)


# A4 已定事项（问题 6）：输入框里按取消键只退出输入框，再按一次才是“重选主角”。
func test_cancel_inside_field_only_leaves_the_field() -> void:
	var answers: Array[Choice] = await _open(1)
	var panel: DeparturePanel = view.departure()
	_press(&"app_up")
	assert_eq(get_viewport().gui_get_focus_owner(), panel.edits()[1])
	panel.edits()[1].text = "改过"
	_press(&"app_cancel")
	await wait_process_frames(1)
	assert_true(answers.is_empty(), "第一次取消不关面板")
	assert_true(panel.visible)
	assert_eq(get_viewport().gui_get_focus_owner(), panel.go, "焦点回到“出航”")
	assert_eq(panel.edits()[1].text, "改过", "已输入的字不丢")
	_press(&"app_cancel")
	await wait_process_frames(1)
	assert_eq(answers.size(), 1)
	assert_eq(answers[0].value, 0, "第二次取消才是重选主角")


# A4 新-07：字库里没有的字——该栏描红、框下挂警示纸签、“出航”禁用；改对了恢复。
func test_missing_glyph_warns_under_field_and_disables_go() -> void:
	await _open(0)
	var panel: DeparturePanel = view.departure()
	panel.missing_glyphs = func(text: String) -> String: return "龘" if text.contains("龘") else ""
	var last: LineEdit = panel.edits()[1]
	last.text = "龘"
	last.text_changed.emit(last.text)
	await wait_process_frames(1)
	assert_true(panel.go.disabled)
	assert_string_contains(panel.warning(), "龘")
	assert_true(panel._rings[1].visible, "出错的一栏描红")
	assert_false(panel._status.visible, "警示签占说明行的位置，说明行收起")
	var card: Rect2 = panel._panel.get_global_rect()
	assert_true(card.encloses(panel._warn.get_global_rect()), "警示签不出卡片")
	assert_gt(
		panel._warn.get_global_rect().position.y,
		last.get_global_rect().end.y - 1.0,
		"警示签在框下面，不盖输入框"
	)
	last.text = "测试"
	last.text_changed.emit(last.text)
	await wait_process_frames(1)
	assert_false(panel.go.disabled)
	assert_eq(panel.warning(), "")
	assert_true(panel._status.visible, "改对后说明行回来")


# A4 新-05：左下提示条换成“出航／重选主角”，不随背后画面压暗；卡片在屏幕中间、不出安全区。
func test_hint_strip_and_card_placement_while_confirming() -> void:
	await _open(2)
	var panel: DeparturePanel = view.departure()
	var items: Array = view._hints.items()
	assert_eq(items.size(), 2)
	assert_eq(str(items[0][2]), host.label(TextRef.ui("new_game.depart.go")))
	assert_eq(str(items[1][2]), host.label(TextRef.ui("new_game.depart.reselect")))
	assert_eq(view._hints.modulate, Color.WHITE, "提示条不压暗")
	assert_gt(view._hints.get_index(), panel.get_index(), "提示条在压暗层上面")
	var screen: Rect2 = get_viewport().get_visible_rect()
	var card: Rect2 = panel._panel.get_global_rect()
	assert_true(screen.encloses(card))
	assert_almost_eq(card.get_center().x, screen.get_center().x, 1.0)
	for control: Control in [panel._name, panel.edits()[0], panel.edits()[1], panel.go, panel.back]:
		assert_true(card.encloses(control.get_global_rect()), "卡内控件不出卡片")
	assert_lt(panel.go.get_global_rect().end.x, panel.back.get_global_rect().position.x, "两钮不重叠")
	await RealInput.press(self, view.departure().back)
	await wait_process_frames(1)
	var again: Array[Choice] = []
	_choose(again)
	await wait_process_frames(2)
	assert_false(panel.visible, "规则层回到选主角，卡片收起")
	assert_eq(view._hints.items().size(), 3, "回到选主角后提示条换回")


## 选第 hero 位并打开出航确认卡；返回收集“可以了吗？”回答的数组。
func _open(hero: int) -> Array[Choice]:
	var picked: Array[Choice] = []
	_choose(picked)
	await wait_process_frames(2)
	view._cells[hero].grab_focus()
	_press(&"app_confirm")
	await wait_process_frames(1)
	var answers: Array[Choice] = []
	var task: Callable = func() -> void:
		var choice: Choice = await host.confirm(TextRef.ui("new_game.hero_confirm"))
		answers.append(choice)
	task.call()
	await wait_process_frames(1)
	return answers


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


func _press(action: StringName) -> void:
	var event: InputEventAction = InputEventAction.new()
	event.action = action
	event.pressed = true
	host._unhandled_input(event)
