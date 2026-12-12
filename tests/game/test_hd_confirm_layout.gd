# 验收：无（用户 10-26 定 Q2，主导派单 U5）
# HD 是/否确认：画面居中小窗，底部并排“是 / 否”，不再列“返回”；取消仍走右键或返回键。
extends HdReleaseTest

var original_size: Vector2i


func before_each() -> void:
	await super.before_each()
	original_size = get_window().size
	get_window().size = Vector2i(1920, 1080)


func after_each() -> void:
	get_window().size = original_size
	await super.after_each()


func _host() -> GameUi:
	var host: GameUi = GameUi.new()
	host.text_service = TextService.load_from("res://content/text")
	add_child_autofree(host)
	return host


func _ask(host: GameUi, answers: Array[Choice]) -> void:
	answers.append(await host.confirm(TextRef.ui("title.quit_confirm")))


func test_confirm_is_centered_window_with_side_by_side_yes_no() -> void:
	var host: GameUi = _host()
	var answers: Array[Choice] = []
	_ask(host, answers)
	for frame: int in 3:
		await get_tree().process_frame
	assert_eq(host._buttons.size(), 2)
	var row: Node = host._buttons[0].get_parent()
	assert_true(row is HBoxContainer, "是/否并排在一行")
	assert_same(host._buttons[1].get_parent(), row)
	assert_lt(host._buttons[0].global_position.x, host._buttons[1].global_position.x)
	for button: Button in host._root.find_children("*", "Button", true, false):
		if button.is_visible_in_tree():
			assert_true(button in host._buttons, "不再有“返回”：%s" % button.text)
	var safe: Rect2 = DisplayLayout.safe_rect(get_viewport().get_visible_rect().size)
	var panel: Rect2 = host._panel.get_rect()
	assert_almost_eq(panel.get_center().x, safe.get_center().x, 2.0)
	assert_lt(panel.size.y, safe.size.y * 0.5, "小窗")
	await RealInput.press(self, host._buttons[0])
	await get_tree().process_frame
	assert_eq(answers.size(), 1)
	assert_eq(answers[0].value, 1)


## RC-085：海战设了避让区（本船矩形）时，问句仍在标题条可见，不被滚出视野。
## RC1 旧版式把面板挤到顶部两行高，焦点滚到“是”，问句被滚出去。
func test_battle_avoid_rect_keeps_question_visible() -> void:
	# 游戏里 UiSkinHd.apply 总会设好标题条取图用的 art。
	var art: ArtResolver = HdMenuLayout.art
	HdMenuLayout.art = ArtResolver.new()
	var host: GameUi = _host()
	var safe: Rect2 = DisplayLayout.safe_rect(get_viewport().get_visible_rect().size)
	host.set_avoid_rect(Rect2(safe.get_center() - Vector2(120, 60), Vector2(240, 120)))
	var answers: Array[Choice] = []
	_ask(host, answers)
	for frame: int in 3:
		await get_tree().process_frame
	var panel: Rect2 = host._panel.get_global_rect()
	assert_true(host._title.is_visible_in_tree())
	assert_false(host._scroll.is_ancestor_of(host._title), "问句在标题条，不进滚动区")
	assert_true(panel.grow(1.0).encloses(host._title.get_global_rect()), "问句在面板内")
	for button: Button in host._buttons:
		assert_true(panel.grow(1.0).encloses(button.get_global_rect()), "是/否在面板内")
	host.cancel()
	await get_tree().process_frame
	HdMenuLayout.art = art


func test_cancel_still_answers_without_back_button() -> void:
	var host: GameUi = _host()
	var answers: Array[Choice] = []
	_ask(host, answers)
	for frame: int in 2:
		await get_tree().process_frame
	host.cancel()
	await get_tree().process_frame
	assert_eq(answers.size(), 1)
	assert_true(answers[0].cancelled)


func test_next_menu_does_not_keep_confirm_buttons() -> void:
	var host: GameUi = _host()
	var answers: Array[Choice] = []
	_ask(host, answers)
	await get_tree().process_frame
	await RealInput.press(self, host._buttons[1])
	await get_tree().process_frame
	var menu: MenuSpec = MenuSpec.make(&"fixture.menu")
	menu.options.append(MenuOption.make(0, TextRef.ui("common.yes")))
	host.choose(menu)
	await get_tree().process_frame
	assert_null(host._menu_column.get_node_or_null(^"HdConfirmButtons"))
	host.cancel()


## #667 评审 11（L2 的 C 条）：设施里的是/否小窗，问句写在标题条，不移进对话框。
func test_facility_confirm_keeps_question_in_title() -> void:
	var host: GameUi = _host()
	host.facility_view.open_facility(
		ArtResolver.new(), &"shipyard", 0, "里斯本", "造船厂", "", 0, &"lisbon", "工匠"
	)
	var answers: Array[Choice] = []
	_ask(host, answers)
	for frame: int in 3:
		await get_tree().process_frame
	assert_true(host._title.visible, "问句留在小窗标题条")
	assert_false(host._title.text.is_empty())
	assert_eq(host.facility_view.line.text, "", "对话框不再写问句")
	host.cancel()
	await get_tree().process_frame
