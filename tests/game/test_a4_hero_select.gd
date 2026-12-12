# 验收：无（A4 新-02 选主角定稿帧：主线侧重并进资料卡、人物在左时版式对调、左下提示条）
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


# A4 新-02：主线侧重并进资料卡，三格里只点亮本主角的侧重；没有独立介绍卡。
func test_card_shows_story_focus_for_current_hero() -> void:
	var profiles: Array[HeroProfile] = _profiles(6)
	profiles[0].focus.assign([&"adventure"])
	profiles[1].focus.assign([&"trade", &"battle"])
	view.set_profiles(profiles)
	var answer: Array[Choice] = []
	_choose(answer)
	await wait_process_frames(2)
	assert_false(view.is_intro_open(), "没有独立介绍卡")
	assert_true(view._focus_label.visible)
	assert_eq(_lit(), [true, false, false] as Array[bool])
	_press(&"app_right")
	assert_eq(_lit(), [false, true, true] as Array[bool], "换人即换")
	_press(&"app_right")
	assert_false(view._focus_cells[0].visible, "没有侧重资料的主角（扩展包）不占位")
	assert_true(answer.is_empty())


# A4 新-02：人物在画面左侧的主角（奥托、恩斯特）资料卡在右；底栏固定在底部居中，切人时头像不跳（主导 11-15）。
func test_card_switches_side_but_tray_stays_put() -> void:
	var profiles: Array[HeroProfile] = _profiles(6)
	profiles[2].figure_left = true
	view.set_profiles(profiles)
	var answer: Array[Choice] = []
	_choose(answer)
	await wait_process_frames(2)
	var middle: float = get_viewport().get_visible_rect().get_center().x
	assert_lt(view._info_panel.get_global_rect().end.x, middle, "人物在右：卡在左")
	var tray: Rect2 = view._grid_panel.get_global_rect()
	var face: Rect2 = view._cells[2].get_global_rect()
	assert_almost_eq(tray.get_center().x, middle, 1.0, "底栏水平居中")
	view._cells[2].grab_focus()
	await wait_process_frames(1)
	assert_gt(view._info_panel.get_global_rect().position.x, middle, "人物在左：卡在右")
	assert_eq(view._grid_panel.get_global_rect(), tray, "底栏不动")
	assert_eq(view._cells[2].get_global_rect(), face, "头像不跳，双击确认不落空")
	assert_true(tray.encloses(view._cells[5].get_global_rect()), "头像都在底栏里")
	assert_lt(view._cells[5].get_global_rect().end.x, view._accept.get_global_rect().position.x)


# 定稿帧没有齿轮：选主角在场时收起右上角设置齿轮，离开再放回。
func test_gear_hides_while_view_is_open() -> void:
	var gear: Button = Button.new()
	add_child_autofree(gear)
	view.gear = func() -> Control: return gear
	var answer: Array[Choice] = []
	_choose(answer)
	await wait_process_frames(2)
	assert_false(gear.visible)
	await RealInput.press(self, view._back)
	await wait_process_frames(1)
	assert_true(gear.visible)


# A4 新-02：左下提示条按设备换键帽；资料卡单开时只剩“返回”。
func test_hint_strip_lists_select_confirm_back() -> void:
	var answer: Array[Choice] = []
	_choose(answer)
	await wait_process_frames(2)
	assert_true(view._hints.visible)
	assert_eq(view._hints.items().size(), 3)
	view._hints.set_device(&"controller")
	assert_eq(str(view._hints.items()[1][0]), "a", "手柄显示 A 键")
	assert_lt(
		view._grid_panel.get_global_rect().end.y,
		view._hints.get_global_rect().position.y + 1.0,
		"提示条在底栏下面"
	)


func _lit() -> Array[bool]:
	var result: Array[bool] = []
	for cell: Label in view._focus_cells:
		result.append(cell.get_meta(&"lit", false))
	return result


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
