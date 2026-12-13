# 验收：无（RC-262 战利品清单，用户 2026-11-10 选 A2；界面新增，规则不变）
# HD 皮肤接管 combat.loot.desk：总览、清单（货池、数量、船队、底栏）、俘获侧栏、结果；只用鼠标能走完。
extends HdReleaseTest

var host: GameUi
var art: ArtResolver


func before_each() -> void:
	await super.before_each()
	GameInputActions.register()
	UiScale.configure(1.0, 100, Vector2(1920, 1080))
	art = HdMenuLayout.art
	HdMenuLayout.art = ArtResolver.new()
	host = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")


func after_each() -> void:
	if host.active:
		host.release_for_quit()
	HdMenuLayout.art = art
	await get_tree().process_frame
	await super.after_each()


func _row(kind: StringName, goods: int, amount: int) -> LootDeskRow:
	return LootDeskRow.of(ShipCargoAmount.new(kind, goods, amount))


func _ship(uid: int, capacity: int, used: int) -> LootDeskShip:
	var ship: LootDeskShip = LootDeskShip.new()
	ship.uid = uid
	ship.name = TextRef.ui("combat.loot.fleet")
	ship.capacity = capacity
	ship.used = used
	return ship


func _desk(stage: StringName) -> LootDeskSpec:
	var desk: LootDeskSpec = LootDeskSpec.start()
	desk.stage = stage
	desk.money = 1240
	desk.rows = [_row(&"food", -1, 30), _row(&"water", -1, 25), _row(&"goods", 0, 12)]
	desk.ships = [_ship(1, 100, 94), _ship(2, 100, 40)]
	desk.ship = 1
	var target: LootDeskTarget = LootDeskTarget.new()
	target.id = 77
	target.name = TextRef.ui("combat.loot.fleet")
	target.durability = 42
	target.max_durability = 80
	target.crew = 18
	desk.targets = [target]
	desk.capture_left = 1
	return desk


func _open(desk: LootDeskSpec) -> Array[Choice]:
	var answers: Array[Choice] = []
	var ask: Callable = func() -> void: answers.append(await host.choose(desk))
	ask.call()
	await wait_process_frames(2)
	return answers


func _found(node_name: String) -> Node:
	return host.loot_desk.find_child(node_name, true, false)


func _press(node_name: String) -> void:
	var button: Button = _found(node_name) as Button
	assert_not_null(button, node_name)
	if button != null:
		assert_false(button.disabled, node_name)
		await RealInput.press(self, button)


func test_summary_shows_card_and_start_answers_next() -> void:
	var desk: LootDeskSpec = _desk(&"summary")
	var answers: Array[Choice] = await _open(desk)
	assert_true(host.loot_desk.visible, "HD 皮肤由清单接管")
	assert_not_null(_found("LootCard"))
	assert_null(_found("LootSheet"), "总览是小卡，不是整张清单")
	await _press("LootStart")
	await wait_process_frames(1)
	assert_eq(answers.size(), 1)
	if answers.size() == 1:
		assert_eq(answers[0].value, LootDeskSpec.NEXT)


func test_cargo_defaults_to_what_fits_and_load_answers() -> void:
	var desk: LootDeskSpec = _desk(&"cargo")
	var answers: Array[Choice] = await _open(desk)
	assert_not_null(_found("LootSheet"))
	assert_null(_found("LootCapture"), "分货时没有俘获侧栏")
	assert_eq(desk.quantity, 6, "默认装到船满")
	host.loot_desk._pick_ship(2)
	assert_eq(desk.quantity, 30, "换船后默认取货池余量")
	await _press("Pool2")
	assert_eq(desk.selected, 2)
	assert_eq(desk.quantity, 12)
	host.loot_desk._set_quantity(99)
	assert_eq(desk.quantity, 12, "不超过可装量")
	await _press("LootLoad")
	await wait_process_frames(1)
	assert_eq(answers.size(), 1)
	if answers.size() == 1:
		assert_eq(answers[0].value, LootDeskSpec.LOAD)


func test_unload_goes_negative_down_to_what_is_aboard() -> void:
	var desk: LootDeskSpec = _desk(&"cargo")
	desk.ships[0].cargo = [_row(&"food", -1, 4)]
	await _open(desk)
	host.loot_desk._set_quantity(-10)
	assert_eq(desk.quantity, -4, "最多卸下船上现有的")
	var button: Button = _found("LootLoad") as Button
	assert_eq(button.text, host.label(TextRef.ui("combat.loot.unload")))


func test_capture_sidebar_row_answers_capture_with_target() -> void:
	var desk: LootDeskSpec = _desk(&"capture")
	var answers: Array[Choice] = await _open(desk)
	assert_not_null(_found("LootCapture"))
	assert_not_null(_found("LootBanner"))
	assert_true((_found("LootFinish") as Button).disabled, "俘获时完成分配不可按")
	assert_true((_found("LootLoad") as Button).disabled)
	var side: Node = _found("LootCapture")
	var rows: Array[Node] = side.find_children("*", "Button", true, false)
	assert_gt(rows.size(), 1, "敌船行与完成俘获")
	await RealInput.press(self, rows[0] as Button)
	await wait_process_frames(1)
	assert_eq(desk.target, 77)
	assert_eq(answers.size(), 1)
	if answers.size() == 1:
		assert_eq(answers[0].value, LootDeskSpec.CAPTURE)


func test_finish_capture_and_result_continue() -> void:
	var desk: LootDeskSpec = _desk(&"capture")
	var answers: Array[Choice] = await _open(desk)
	await _press("LootCaptureFinish")
	await wait_process_frames(1)
	desk.stage = &"result"
	desk.captured = [TextRef.ui("combat.loot.fleet")]
	desk.loaded = [[1, TextRef.ui("combat.loot.goods"), 8]]
	desk.discarded = [_row(&"water", -1, 5)]
	var ask: Callable = func() -> void: answers.append(await host.choose(desk))
	ask.call()
	await wait_process_frames(2)
	assert_not_null(_found("LootCard"))
	await _press("LootContinue")
	await wait_process_frames(1)
	assert_eq(answers.size(), 2)
	if answers.size() == 2:
		assert_eq(answers[0].value, LootDeskSpec.FINISH)
		assert_eq(answers[1].value, LootDeskSpec.NEXT)


func test_fits_1280_by_720() -> void:
	var original: Vector2i = get_window().size
	get_window().size = Vector2i(1280, 720)
	var desk: LootDeskSpec = _desk(&"cargo")
	await _open(desk)
	var sheet: Control = _found("LootSheet") as Control
	var area: Rect2 = host.loot_desk.get_viewport_rect()
	assert_true(area.encloses(sheet.get_global_rect()), "清单在 1280×720 里放得下")
	get_window().size = original


func test_question_overlays_dimmed_sheet_and_lists_what_is_dropped() -> void:
	var desk: LootDeskSpec = _desk(&"cargo")
	desk.ask = TextRef.ui("combat.spoils.cargo_left")
	var answers: Array[Choice] = await _open(desk)
	assert_not_null(_found("LootSheet"), "清单不收起")
	assert_not_null(_found("LootDim"), "清单压暗")
	var items: Node = _found("AskItems")
	assert_not_null(items)
	if items != null:
		assert_eq(items.get_child(0).get_child_count(), 3, "列出余量非 0 的三种货")
	assert_true(host.loot_desk.handle_input(_key(&"app_confirm")), "确认键答“是”")
	await wait_process_frames(1)
	assert_eq(answers.size(), 1)
	if answers.size() == 1:
		assert_eq(answers[0].value, LootDeskSpec.YES)


func test_no_button_and_sidebar_cancel() -> void:
	var desk: LootDeskSpec = _desk(&"capture")
	desk.ask = TextRef.ui("combat.spoils.capture_done")
	var answers: Array[Choice] = await _open(desk)
	await _press("LootNo")
	await wait_process_frames(1)
	desk.ask = null
	var ask: Callable = func() -> void: answers.append(await host.choose(desk))
	ask.call()
	await wait_process_frames(2)
	await _press("LootCaptureCancel")
	await wait_process_frames(1)
	assert_eq(answers.size(), 2)
	if answers.size() == 2:
		assert_eq(answers[0].value, LootDeskSpec.NO)
		assert_true(answers[1].cancelled, "侧栏取消同取消键")


func test_capture_sidebar_stays_on_screen_at_1280() -> void:
	var original: Vector2i = get_window().size
	get_window().size = Vector2i(1280, 720)
	var desk: LootDeskSpec = _desk(&"capture")
	await _open(desk)
	await wait_process_frames(2)
	var area: Rect2 = host.loot_desk.get_viewport_rect()
	for node_name: String in ["LootSheet", "LootCapture", "LootCaptureFinish", "LootCaptureCancel"]:
		var control: Control = _found(node_name) as Control
		assert_not_null(control, node_name)
		if control != null:
			assert_true(area.encloses(control.get_global_rect()), "%s 在 1280×720 里放得下" % node_name)
	var sheet: Control = _found("LootSheet") as Control
	var side: Control = _found("LootCapture") as Control
	if sheet != null and side != null:
		assert_gt(side.global_position.x, sheet.get_global_rect().end.x, "侧栏不压主面板")
	get_window().size = original


func _key(action: StringName) -> InputEventAction:
	var event: InputEventAction = InputEventAction.new()
	event.action = action
	event.pressed = true
	return event


# RC-420：按下俘获栏敌船行与松开之间来了界面倍率通知（倍率也变了），这次点击照样作答。
func test_rc420_capture_click_survives_scale_announce() -> void:
	var desk: LootDeskSpec = _desk(&"capture")
	var answers: Array[Choice] = await _open(desk)
	var rows: Array[Node] = _found("LootCapture").find_children("*", "Button", true, false)
	await ScaleClick.press_through_announce(self, rows[0] as Button, 125)
	await wait_process_frames(1)
	assert_eq(answers.size(), 1, "按着时来的倍率通知不吞点击")
	if answers.size() == 1:
		assert_eq(answers[0].value, LootDeskSpec.CAPTURE)


func test_hover_previews_cargo_without_loading() -> void:
	var desk: LootDeskSpec = _desk(&"cargo")
	var answers: Array[Choice] = await _open(desk)
	host.loot_desk._pick_ship(2)
	await wait_process_frames(3)
	var row: Button = _found("Pool2") as Button
	await RealInput.move(get_tree(), get_viewport(), row.get_global_rect().get_center())
	assert_eq(desk.selected, 2)
	assert_eq(desk.quantity, 12)
	assert_true(answers.is_empty())
	assert_same(_found("Pool2"), row)
