# 验收：无（自舰队情报只读档案、调配与业务卡，含真实返回热区和两档分辨率）
extends HdReleaseTest

var host: GameUi
var art: ArtResolver
var window_size: Vector2i
var device: StringName
var answers: Array[Choice] = []
var old_scale: float
var old_device: float


func before_each() -> void:
	await super.before_each()
	window_size = get_window().size
	art = HdMenuLayout.art
	device = HdKeyHints.last_device
	old_scale = UiScale.user_factor
	old_device = UiScale.device_factor
	HdMenuLayout.art = ArtResolver.new()
	host = GameUi.new()
	add_child_autofree(host)
	host.layer = 100
	host.text_service = TextService.load_from("res://content/text")
	GameInputActions.register()
	answers.clear()


func after_each() -> void:
	if host.active:
		host.release_for_quit()
	HdMenuLayout.art = art
	HdKeyHints.last_device = device
	get_window().size = window_size
	UiScale.configure(old_device, roundi(old_scale * 100), window_size)
	await super.after_each()


func _open(empty: bool = false) -> void:
	var spec: InfoPanelSpec = InfoPanelSpec.new()
	spec.id = &"fleet.information.fleet"
	spec.title = TextRef.ui("archive.admiral")
	spec.person = Person.new()
	spec.person.portrait_selector = 0
	if empty:
		var entries: Dictionary = host.text_service._packages["zh_Hans"]
		var message: TextRef = InformationText.message(0x396)
		entries[String(message.id)] = {"text": "一艘船也没有。", "controls": []}
		spec.fields.append(InformationText.row(&"empty", message))
	else:
		spec.picture = &"original:ship_type:9:card"
		var rows: Dictionary = {
			&"admiral": [],
			&"navigation": [1],
			&"battle": [2],
			&"tacking_crew": [60, 100],
			&"power_guns": [80, 0],
			&"durability_battles": [90, -32768]
		}
		for key: StringName in rows:
			var args: Array = rows[key]
			spec.fields.append(InformationText.row(key, TextRef.ui("archive.admiral", args)))
	await _show(spec)


func _show(spec: MenuSpec) -> void:
	var ask: Callable = func() -> void: answers.append(await host.choose(spec))
	ask.call()
	await wait_process_frames(3)


func test_card_and_hints_fit_all_desktop_sizes() -> void:
	HdKeyHints.last_device = &"mouse"
	for viewport: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		get_window().size = viewport
		for percent: int in [100, 125, 150]:
			UiScale.configure(1.0, percent, viewport)
			if host.active:
				UiScale.announce()
				await wait_process_frames(3)
			else:
				await _open()
			var view: InfoDossierView = host.info_dossier
			assert_true(view.owns_hints())
			assert_not_null(view._board.get_node(^"Portrait"))
			assert_not_null((view._board.get_node(^"Flagship") as TextureRect).texture)
			assert_false(host._panel.visible)
			assert_null(host._table_panel)
			var safe: Rect2 = DisplayLayout.safe_rect(view.get_viewport_rect().size)
			var panel: Panel = view._board.find_children("*", "Panel", false, false)[0] as Panel
			var hints: HdKeyHints = view._board.get_node(^"ArchiveHints")
			assert_eq(str(hints.items()[0][0]), "mouse_right")
			assert_eq(view.get_viewport_rect().size, Vector2(viewport))
			var card: Rect2 = panel.get_global_rect()
			assert_true(safe.encloses(card))
			assert_true(safe.encloses(hints.get_global_rect()))
			assert_false(card.intersects(hints.get_global_rect()))
			var words: Array[String] = []
			for child: Node in view._board.get_children():
				if child is Label:
					var line: Label = child as Label
					words.append(line.text)
					assert_true(card.encloses(line.get_global_rect()), line.text)
					assert_gte(line.get_theme_font_size(&"font_size"), 16)
			for value: String in ["1", "2", "60", "100名", "80", "0门", "90", "-32768"]:
				assert_has(words, value)
	await RealInput.click(
		get_tree(),
		get_viewport(),
		(
			(host.info_dossier._board.get_node(^"ArchiveHints") as HdKeyHints)
			. group_rect(0)
			. get_center()
		)
	)
	_closed()


func _closed() -> void:
	assert_eq(answers.size(), 1)
	if answers.size() == 1:
		assert_true(answers[0].cancelled)
	assert_false(host.active)
	assert_false(host.info_dossier.visible)
	answers.clear()


func test_empty_card_and_back_button() -> void:
	await _open(true)
	var view: InfoDossierView = host.info_dossier
	assert_false(view._board.has_node(^"Flagship"))
	var labels: Array[Node] = view._board.find_children("*", "Label", false, false)
	assert_true(labels.any(func(node: Node) -> bool: return (node as Label).text == "一艘船也没有。"))
	var back: Button = view._board.find_children("*", "Button", false, false)[0] as Button
	await RealInput.click(get_tree(), get_viewport(), back.get_global_rect().get_center())
	_closed()


func test_keyboard_controller_and_right_click() -> void:
	for key: Key in [KEY_ENTER, KEY_ESCAPE]:
		await _open()
		var event: InputEventKey = InputEventKey.new()
		event.keycode = key
		event.pressed = true
		get_viewport().push_input(event)
		_closed()
	for button: JoyButton in [JOY_BUTTON_A, JOY_BUTTON_B]:
		await _open()
		var pad: InputEventJoypadButton = InputEventJoypadButton.new()
		pad.button_index = button
		pad.pressed = true
		get_viewport().push_input(pad)
		_closed()
	await _open()
	await RealInput.click(get_tree(), get_viewport(), Vector2(60, 60), MOUSE_BUTTON_RIGHT)
	_closed()


func test_first_click_on_keyboard_back_hint() -> void:
	HdKeyHints.last_device = &"keyboard"
	await _open()
	var hints: HdKeyHints = host.info_dossier._board.get_node(^"ArchiveHints")
	assert_eq(str(hints.items()[1][0]), "esc")
	var at: Vector2 = hints.group_rect(1).get_center()
	await RealInput.click(get_tree(), get_viewport(), at)
	_closed()


func _press(key: Key) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = key
	event.pressed = true
	get_viewport().push_input(event)
	event.pressed = false
	get_viewport().push_input(event)


func test_empty_hold_and_paginated_cargo() -> void:
	var spec: InfoPanelSpec = InfoPanelSpec.new()
	spec.id = &"fleet.information.cargo"
	spec.title = TextRef.ui("archive.cargo")
	await _show(spec)
	var labels: Array[Node] = host.info_dossier._board.find_children("*", "Label", false, false)
	assert_true(labels.any(func(node: Node) -> bool: return (node as Label).text == "这艘船没有装载商品。"))
	host.cancel()
	_closed()
	for i: int in 6:
		var value: TextRef = InformationText.message(0x395, [TextRef.ui("archive.goods"), i + 1])
		spec.fields.append(InformationText.row(&"cargo", value))
	await _show(spec)
	_press(KEY_RIGHT)
	assert_eq(host.info_dossier._page, 1)
	labels = host.info_dossier._board.find_children("*", "Label", false, false)
	assert_true(labels.any(func(node: Node) -> bool: return (node as Label).text == "6"))
	_press(KEY_RIGHT)
	assert_eq(host.info_dossier._page, 1)
	_press(KEY_LEFT)
	assert_eq(host.info_dossier._page, 0)
	_press(KEY_ESCAPE)
	_closed()


func test_operations_table_reuses_read_only_navigation() -> void:
	var table: TableMenuSpec = TableMenuSpec.new()
	table.id = &"combat.information.operations"
	table.title = TextRef.ui("archive.action")
	for i: int in 5:
		table.cells.append([TextRef.ui("archive.vessel"), TextRef.ui("archive.formation")])
	await _show(table)
	assert_null(host._table_panel)
	var sheet: HdDossierPages = host.info_dossier._board as HdDossierPages
	assert_eq(sheet.page_count, 2)
	await RealInput.wheel(
		get_tree(), get_viewport(), sheet.paper.get_global_rect().get_center(), false
	)
	assert_eq(host.info_dossier._page, 1)
	_press(KEY_ENTER)
	_closed()


func test_duty_mouse_and_arrow_keep_row_after_commit() -> void:
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	var desc: FleetShip = state.player_fleet().ships[0]
	var spec: InfoPanelSpec = CrewAssignFlow.ratio_panel(state, desc, [])
	await _show(spec)
	var duty: HdDutyView = A3Screens.of(host).duty
	assert_true(duty.owns_hints())
	_press(KEY_0)
	assert_true(host.active)
	var button: Button = duty.sheet.get_node(^"plus_2")
	await RealInput.click(get_tree(), get_viewport(), button.get_global_rect().get_center())
	assert_eq(answers.size(), 1)
	var answer: Choice = answers.pop_front()
	assert_eq(answer.value, 2)
	await _show(spec)
	assert_eq(duty._row, 1)
	_press(KEY_DOWN)
	_press(KEY_LEFT)
	assert_eq(answers.size(), 1)
	answer = answers.pop_front()
	assert_eq(answer.value, 5)


func test_duty_crew_ratio_sliders_preview_and_commit() -> void:
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	var desc: FleetShip = state.player_fleet().ships[0]
	var inv: ShipInventory = ShipRules.inventory(state, desc.ship_uid)
	inv.sailing_crew_percent = 50
	inv.secondary_crew_percent = 25
	desc.crew = 40
	var spec: InfoPanelSpec = CrewAssignFlow.ratio_panel(state, desc, [])
	for viewport: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		get_window().size = viewport
		for percent: int in [100, 125, 150]:
			UiScale.configure(1.0, percent, viewport)
			await _show(spec)
			var duty: HdDutyView = A3Screens.of(host).duty
			var card: Rect2 = duty.sheet.paper.get_global_rect()
			for i: int in 3:
				var stepper: HdStepper = duty.sheet.get_node("RatioStepper_%d" % i) as HdStepper
				assert_not_null(stepper, "第 %d 岗位挂联动滑条" % i)
				assert_false(stepper.slider.scrollable, "禁用滚轮以免只预览不提交")
				assert_true(
					card.encloses(stepper.get_global_rect()), "%s %d%% 滑条不出纸面" % [viewport, percent]
				)
			host.cancel()
			answers.clear()
			await wait_process_frames(1)
	get_window().size = Vector2i(1920, 1080)
	UiScale.configure(1.0, 100, Vector2(1920, 1080))
	await _show(spec)
	var duty: HdDutyView = A3Screens.of(host).duty
	var s0: HdStepper = duty.sheet.get_node(^"RatioStepper_0") as HdStepper
	var s1: HdStepper = duty.sheet.get_node(^"RatioStepper_1") as HdStepper
	var s2: HdStepper = duty.sheet.get_node(^"RatioStepper_2") as HdStepper
	var p0: Label = duty.sheet.get_node(^"DutyPercent0") as Label
	var p1: Label = duty.sheet.get_node(^"DutyPercent1") as Label
	var p2: Label = duty.sheet.get_node(^"DutyPercent2") as Label
	assert_eq([s0.value, s1.value, s2.value], [50, 25, 25])
	# 拖动驾驶滑条到 80：其余两项实时联动且总和为 100%，未松手前不提交。
	s0.slider.drag_started.emit()
	s0.slider.value = 80
	var want: Array[int] = CrewRules.preview_set_ratio([50, 25, 25], 0, 80)
	assert_eq([s0.value, s1.value, s2.value], want, "三滑条实时联动")
	assert_eq([p0.text, p1.text, p2.text], ["%d%%" % want[0], "%d%%" % want[1], "%d%%" % want[2]])
	assert_true(answers.is_empty(), "拖动预览阶段不提前提交")
	# 拖回原值再松手：不发冗余提交。
	s0.slider.value = 50
	s0.slider.drag_ended.emit(false)
	assert_true(answers.is_empty(), "回到原值松手不提交")
	assert_eq([s0.value, s1.value, s2.value], [50, 25, 25])
	# 再拖到 80 松手：一次提交 RATIO_SET_BASE[0] + 80。
	s0.slider.drag_started.emit()
	s0.slider.value = 80
	s0.slider.drag_ended.emit(true)
	assert_eq(answers.size(), 1)
	assert_eq(answers[0].value, CrewAssignFlow.RATIO_SET_BASE[0] + 80)
	answers.clear()


func test_business_card_excludes_system_and_blocked_questions() -> void:
	for key: String in ["save.overwrite", "title.quit", "world.confirm_unbound_blocked"]:
		assert_null(HdConfirmLayout.business_card(host, TextRef.ui(key)))
	var card: ConfirmCardSpec = HdConfirmLayout.business_card(
		host, TextRef.ui("fleet.dismiss_pool", [12])
	)
	await _show(card)
	assert_true(host.confirm_card.owns_hints())
	assert_eq(get_viewport().gui_get_focus_owner(), host.confirm_card._no)
	_press(KEY_ESCAPE)
	assert_true(answers[0].cancelled)


func test_incomplete_combat_projection_never_invents_details() -> void:
	for id: StringName in [
		&"combat.information.fleet", &"combat.information.person", &"combat.information.ship"
	]:
		var spec: InfoPanelSpec = InfoPanelSpec.new()
		spec.id = id
		spec.title = TextRef.ui("archive.admiral")
		spec.fields.append(InformationText.row(&"name", spec.title))
		await _show(spec)
		var sheet: HdDossierPages = host.info_dossier._board as HdDossierPages
		assert_eq(sheet.find_children("*", "Label", false, false).size(), 1)
		assert_false(sheet.has_node(^"Flagship"))
		host.cancel()
		_closed()
