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
	var reward: Label = _found("LootReward") as Label
	assert_eq(
		reward.text, host.label(ModernUiRefs.resolve(CombatText.message(560, [1240]), null, null))
	)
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


func test_hover_does_not_switch_loot_and_click_locks() -> void:
	var desk: LootDeskSpec = _desk(&"cargo")
	var answers: Array[Choice] = await _open(desk)
	host.loot_desk._pick_ship(2)
	await wait_process_frames(3)
	var row: Button = _found("Pool2") as Button
	await RealInput.move(get_tree(), get_viewport(), row.get_global_rect().get_center())
	assert_eq(desk.selected, 0, "悬停战利品行不切换当前锁定项")
	assert_true(await RealInput.click_control(get_tree(), row))
	await wait_process_frames(1)
	assert_eq(desk.selected, 2, "点击战利品行锁定")
	assert_eq(desk.quantity, 12)
	assert_true(answers.is_empty())
	assert_same(_found("Pool2"), row)
	var other: Button = _found("Pool0") as Button
	await RealInput.move(get_tree(), get_viewport(), other.get_global_rect().get_center())
	assert_eq(desk.selected, 2, "移向装船钮划过其他行仍保持锁定")


func test_signed_keyboard_and_overflow_hold_load() -> void:
	var desk: LootDeskSpec = _desk(&"cargo")
	desk.ships[0].cargo = [_row(&"food", -1, 4)]
	var answers: Array[Choice] = await _open(desk)
	var zero: InputEventKey = InputEventKey.new()
	zero.keycode = KEY_0
	zero.unicode = 48
	zero.pressed = true
	get_viewport().push_input(zero)
	await wait_process_frames(2)
	assert_true(host.active, "数字 0 不触发取消")
	var edit: LineEdit = host.loot_desk._amount.get_line_edit()
	edit.select_all()
	var expected: Array[int] = [0, 0, -3, -4]
	for code: Key in [KEY_BACKSPACE, KEY_MINUS, KEY_3, KEY_0]:
		var key: InputEventKey = InputEventKey.new()
		key.keycode = code
		key.unicode = 0 if code == KEY_BACKSPACE else code
		key.pressed = true
		get_viewport().push_input(key)
		await wait_process_frames(2)
		var quantity: int = expected.pop_front()
		assert_eq(desk.quantity, quantity)
	await _press("LootLoad")
	assert_true(answers.is_empty())
	await _press("LootLoad")
	assert_eq(answers.size(), 1)


func _press_zero() -> void:
	for pressed: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = KEY_0
		event.physical_keycode = KEY_0
		event.unicode = 48 if pressed else 0
		event.pressed = pressed
		get_viewport().push_input(event)
		await wait_process_frames(2)


func test_zero_cancels_non_numeric_loot_and_questions() -> void:
	var capture: LootDeskSpec = _desk(&"capture")
	capture.ask = TextRef.ui("combat.spoils.capture_done")
	var cargo: LootDeskSpec = _desk(&"cargo")
	cargo.ask = TextRef.ui("combat.spoils.cargo_left")
	for desk: LootDeskSpec in [
		_desk(&"summary"), _desk(&"capture"), _desk(&"result"), capture, cargo
	]:
		var stage: String = String(desk.stage)
		var answers: Array[Choice] = await _open(desk)
		await _press_zero()
		assert_false(host.active, stage)
		assert_eq(answers.size(), 1, stage)
		if not answers.is_empty():
			assert_true(answers[0].cancelled)
		if host.active:
			host.cancel()


func test_zero_keeps_disabled_cargo_open() -> void:
	var desk: LootDeskSpec = _desk(&"cargo")
	desk.ships[0].capacity = 94
	var answers: Array[Choice] = await _open(desk)
	assert_false(host.loot_desk._amount.editable)
	await _press_zero()
	assert_true(host.active)
	assert_true(answers.is_empty())
	host.cancel()


func test_load_slider_amount_after_overflow() -> void:
	var answers: Array[Choice] = []
	var desk: LootDeskSpec = _desk(&"cargo")
	answers = await _open(desk)
	var box: SpinBox = host.loot_desk._amount
	var edit: LineEdit = box.get_line_edit()
	var ink: Color = edit.get_theme_color(&"font_color")
	await RealInput.type_digits(box, "999")
	assert_true(box.has_meta(&"dirty_text"))
	assert_ne(edit.get_theme_color(&"font_color"), ink)
	host.loot_desk._slider.value = 3
	await wait_process_frames(2)
	assert_false(box.has_meta(&"dirty_text"))
	assert_eq(edit.get_theme_color(&"font_color"), ink)
	await _press("LootLoad")
	assert_eq(answers.size(), 1)
	if answers.size() == 1:
		assert_false(answers[0].cancelled)
		assert_eq(answers[0].value, LootDeskSpec.LOAD)
		assert_eq(desk.quantity, 3)


func test_summary_names_brooch_and_result_keeps_continue_visible_with_long_notes() -> void:
	var desk: LootDeskSpec = _desk(&"summary")
	host.text_service.add_pack_texts({"zh_Hans": {"fixture:brooch": "白银胸花"}})
	desk.prize = TextRef.of(&"fixture:brooch")
	await _open(desk)
	var reward: Label = _found("LootReward") as Label
	assert_string_contains(reward.text, "白银胸花")
	assert_false(reward.text.contains("68"))
	await _press("LootStart")
	await wait_process_frames(1)
	desk.stage = &"result"
	for index: int in 9:
		desk.capture_notes.append(TextRef.ui("combat.loot.no_crew", ["朝霞号%d" % index]))
	var post: TextRef = TextRef.ui("fleet.post", [Person.Post.FIRST_MATE])
	desk.capture_notes.push_front(TextRef.ui("combat.loot.reassigned", ["马丁", post, "朝霞号0"]))
	host.reference_resolver = func(ref: TextRef) -> TextRef:
		return PresentationRefs.resolve(ref, null, null)
	var answers: Array[Choice] = await _open(desk)
	var labels: PackedStringArray = []
	for node: Node in host.loot_desk.find_children("*", "Label", true, false):
		labels.append((node as Label).text)
	var shown: String = "\n".join(labels)
	assert_string_contains(shown, "大副马丁已自动调任朝霞号0的船长")
	assert_string_contains(shown, "朝霞号0现有 0 名水手")
	assert_string_contains(shown, "舰队 → 水手编组")
	assert_string_contains(shown, "人事 → 人事变更")
	assert_true(
		host.loot_desk.get_viewport_rect().encloses(
			(_found("LootContinue") as Button).get_global_rect()
		)
	)
	await _press("LootContinue")
	await wait_process_frames(1)
	assert_eq(answers.size(), 1)
