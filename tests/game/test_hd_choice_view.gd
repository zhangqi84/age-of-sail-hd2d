# 验收：无（2026-12-12 审查稿 09、10、16～20、26，名单、目标身份、选择和返回的界面回归）
extends HdReleaseTest

var host: GameUi
var view: HdChoiceView
var saved: Array = []
var answers: Array[Choice] = []
var lookups: Array[int] = []


func before_each() -> void:
	await super.before_each()
	saved = [
		HdMenuLayout.art, HdMenuLayout.bottom_align, HdMenuLayout.anchor, HdSubPanel.ship_summary
	]
	HdMenuLayout.art = ArtResolver.new()
	HdMenuLayout.bottom_align = false
	HdMenuLayout.anchor = Rect2()
	HdSubPanel.ship_summary = _ship
	host = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")
	host.answered.connect(func(answer: Choice) -> void: answers.append(answer))
	view = A3Screens.of(host).choice
	view.person_for = _person
	answers.clear()
	lookups.clear()


func after_each() -> void:
	if host.active:
		host.release_for_quit()
	HdMenuLayout.art = saved[0]
	HdMenuLayout.bottom_align = saved[1]
	HdMenuLayout.anchor = saved[2]
	HdSubPanel.ship_summary = saved[3]
	await super.after_each()


func _person(id: int) -> Person:
	lookups.append(id)
	var person: Person = Person.new()
	person.portrait_selector = 0
	return person


func _ship(uid: int, _id: StringName) -> Dictionary:
	lookups.append(uid)
	return {"type_id": 9, "name": "测试旗舰"}


func _menu(id: StringName, count: int) -> MenuSpec:
	var menu: MenuSpec = MenuSpec.make(id)
	for i: int in count:
		menu.options.append(MenuOption.make(i, TextRef.ui("common.yes")))
	return menu


func _show(menu: MenuSpec) -> void:
	host.choose(menu)
	await wait_process_frames(4)
	assert_true(view.visible, str(menu.id))
	assert_false(host._panel.visible)
	assert_true(get_viewport().get_visible_rect().encloses(view._panel.get_global_rect()))
	assert_false(view._panel.get_global_rect().intersects(view._hints.get_global_rect()))


func _press(action: StringName) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventAction = InputEventAction.new()
		event.action = action
		event.pressed = pressed
		Input.parse_input_event(event)
		await wait_process_frames(2)


func test_target_lookup_is_explicit_and_keeps_original_answer() -> void:
	for id: StringName in [&"sea.attack.target", &"voyage.negotiate.target", &"voyage.scout.fleet"]:
		lookups.clear()
		var menu: MenuSpec = _menu(id, 2)
		menu.context["portrait_ids"] = {1: 37}
		await _show(menu)
		assert_eq(lookups, [37], "未知对象不用候选序号查人")
		assert_not_null(view.rows()[1].find_child("DialogMedallion", true, false))
		assert_true(await click_control(view.rows()[1]))
		assert_eq(answers[-1].value, 1)


func test_battle_unit_id_is_distinct_from_ship_uid() -> void:
	var menu: MenuSpec = _menu(&"combat.information.ships", 1)
	menu.options[0].value = 74
	menu.context["ship_uids"] = {74: 29}
	await _show(menu)
	assert_eq(lookups, [29])
	assert_not_null(
		(view.rows()[0].find_children("*", "TextureRect", true, false)[0] as TextureRect).texture
	)
	await _press(&"app_confirm")
	assert_eq(answers[0].value, 74)


func test_rest_disabled_keeps_reason_and_does_not_submit() -> void:
	var menu: MenuSpec = _menu(&"lodge.rest_until", 4)
	menu.title = TextRef.ui("lodge.rest_until.title")
	menu.options[0].enabled = false
	menu.options[0].hint = [TextRef.ui("lodge.rest_until.past")]
	await _show(menu)
	assert_eq(view.current(), 1)
	assert_eq((view.rows()[3] as HdListRow)._trail.text, "00:00")
	assert_true(view.rows()[0].has_meta(&"lock_hint"))
	await _press(&"app_up")
	await _press(&"app_confirm")
	assert_true(answers.is_empty())
	assert_true(host.active)
	assert_true(await click_control(view.back_button()))
	assert_true(answers[0].cancelled)


func test_short_script_has_no_cancel_when_forced() -> void:
	var menu: MenuSpec = _menu(&"dynamic.script.key", 2)
	menu.context["script_choice"] = true
	menu.cancellable = false
	await _show(menu)
	assert_null(view.back_button())
	assert_eq(view.rows()[0].position.y, view.rows()[1].position.y)
	assert_lt(view.rows()[0].position.x, view.rows()[1].position.x)
	await _press(&"app_cancel")
	assert_true(answers.is_empty())
	await _press(&"app_right")
	await _press(&"app_confirm")
	assert_eq(answers[0].value, 1)


func test_long_answer_list_scrolls_to_initial_focus_and_keeps_back() -> void:
	var menu: MenuSpec = _menu(&"story.choice", 15)
	menu.initial_focus = 13
	await _show(menu)
	UiScale.configure(1.0, 150, screen)
	UiScale.announce()
	await wait_process_frames(4)
	assert_eq(view.current(), 13)
	assert_true(view._whole(view.rows()[13]))
	assert_false(view._whole(view.rows()[0]))
	assert_true(view._panel.get_global_rect().encloses(view.back_button().get_global_rect()))
	await _press(&"app_confirm")
	assert_eq(answers[0].value, 13)


func test_compact_repair_shows_selected_ship_and_three_components() -> void:
	UiScale.configure(1.0, 150, screen)
	var menu: MenuSpec = _menu(&"world.repair.component", 3)
	menu.context["ship_uid"] = 45
	await _show(menu)
	assert_eq(lookups, [45])
	assert_not_null(view.find_child("SelectedShip", true, false))
	for button: Button in view.rows():
		assert_true(view._whole(button))
	assert_true(await click_control(view.rows()[2]))
	assert_eq(answers[0].value, 2)


func test_port_list_remains_left_of_parent_and_picks_by_id() -> void:
	HdMenuLayout.bottom_align = true
	HdMenuLayout.anchor = Rect2(1200, 128, 360, 800)
	var menu: MenuSpec = _menu(&"fleet.information.people", 4)
	menu.options[1].value = 91
	await _show(menu)
	assert_lt(view._panel.get_global_rect().end.x, 800.0)
	assert_true(await click_control(view.rows()[1]))
	assert_eq(answers[0].value, 91)


func test_missing_art_leaves_host_fallback() -> void:
	HdMenuLayout.art = null
	host.choose(_menu(&"app.sea_options", 4))
	await wait_process_frames(2)
	assert_false(view.visible)
	assert_true(host._panel.visible)
	assert_eq(host._buttons.size(), 5)


func test_long_script_answer_wraps_before_confirm() -> void:
	var menu: MenuSpec = _menu(&"story.choice", 2)
	menu.options[0].label = TextRef.ui("help.directions")
	await _show(menu)
	assert_gt(view.rows()[1].position.y, view.rows()[0].position.y)
	var text: Label = (view.rows()[0] as HdListRow)._name
	assert_gt(text.get_line_count(), 2)
	assert_eq(text.get_line_count(), text.get_visible_line_count())
	assert_true(await click_control(view.rows()[0]))
	assert_eq(answers[0].value, 0)


func test_nation_flag_follows_value_and_device_hints_remain_clickable() -> void:
	UiScale.configure(1.0, 150, screen)
	var menu: MenuSpec = _menu(&"guild.country", 6)
	menu.options.reverse()
	await _show(menu)
	var flag: TextureRect = (
		view.rows()[0].find_children("*", "TextureRect", true, false)[0] as TextureRect
	)
	assert_not_null(flag.texture)
	assert_eq(flag.texture, UiSkinHd.texture(HdMenuLayout.art, "flag.holland"))
	var hint: Control = view._hints.find_child("Back", true, false) as Control
	assert_true(await click_control(hint))
	assert_true(answers[0].cancelled)


func test_equipment_unit_price_follows_option_value() -> void:
	var menu: MenuSpec = _menu(&"fleet.cannon", 1)
	menu.context = {"ship_uid": 12, "unit_prices": {3: 697}}
	menu.options[0].value = 3
	menu.options[0].cells = EquipFlow.stats_cells(FleetShip.new(), 4)
	await _show(menu)
	assert_eq(lookups, [12])
	var labels: Array[Node] = view.rows()[0].find_children("*", "Label", true, false)
	assert_eq((labels[-1] as Label).text, "697")
	assert_true(await click_control(view.rows()[0]))
	assert_eq(answers[0].value, 3)


func test_hover_selects_list_rows_and_short_answers() -> void:
	for id: StringName in [&"sea.attack.target", &"dynamic.script.key"]:
		var menu: MenuSpec = _menu(id, 2)
		menu.context["script_choice"] = id == &"dynamic.script.key"
		await _show(menu)
		var second: Button = view.rows()[1]
		await RealInput.move(get_tree(), get_viewport(), second.get_global_rect().get_center())
		assert_true(second.has_focus(), str(id))
		assert_eq(view.current(), 1, str(id))
		if second is HdListRow:
			assert_true((second as HdListRow).selected)
			assert_false((view.rows()[0] as HdListRow).selected)
		await _press(&"app_confirm")
		assert_eq(answers[-1].value, 1)
