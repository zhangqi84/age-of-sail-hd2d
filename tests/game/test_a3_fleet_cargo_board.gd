# 验收：无（A3 ⑩ 舰队人事·积载分配一屏，定稿帧 19，界面新增；作答仍是 CargoBoardSpec 的 tab、set_amount、load_all）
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


## 两条船（uid 10、11）；当前船第 ship 条。暂存：胡椒 12、葡萄酒 6；船 10 上有葡萄酒 15、淡水 30。
func _spec(ship: int = 0, pooled: bool = true) -> CargoBoardSpec:
	var spec: CargoBoardSpec = CargoBoardSpec.new()
	spec.id = &"shipyard.cargo.ship"
	var pepper: Dictionary = {
		"kind": &"goods", "goods_id": 1, "amount": 0, "limit": 12, "pending": 12 if pooled else 0
	}
	var wine: Dictionary = {
		"kind": &"goods", "goods_id": 2, "amount": 15, "limit": 21, "pending": 6 if pooled else 0
	}
	var water: Dictionary = {
		"kind": &"water", "goods_id": -1, "amount": 30, "limit": 30, "pending": 0
	}
	var pool: Array = (
		[
			{"kind": &"goods", "goods_id": 1, "amount": 12},
			{"kind": &"goods", "goods_id": 2, "amount": 6}
		]
		if pooled
		else []
	)
	spec.board = {
		"pool": pool,
		"ships":
		[
			{"uid": 10, "rows": [pepper, wine, water], "used": 108, "capacity": 140},
			{"uid": 11, "rows": [pepper, wine], "used": 40, "capacity": 80},
		],
	}
	spec.ship = ship
	for uid: int in [10, 11]:
		spec.options.append(MenuOption.make(uid, TextRef.ui("fleet.ship", ["船%d" % uid])))
		spec.rows.append({"ship_type": 1})
		spec.ship_names.append(TextRef.ui("fleet.ship", ["船%d" % uid]))
	for item: String in ["胡椒", "葡萄酒", "淡水"]:
		spec.item_names.append(TextRef.ui("fleet.ship", [item]))
	return spec


func _board() -> FleetCargoBoard:
	return A3Screens.of(host).fleet_cargo


func _ask(spec: CargoBoardSpec, answers: Array[Choice]) -> void:
	var ask: Callable = func() -> void: answers.append(await host.choose(spec))
	ask.call()
	await wait_process_frames(2)


func test_board_takes_cargo_spec_not_pick_list() -> void:
	var answers: Array[Choice] = []
	await _ask(_spec(), answers)
	var board: FleetCargoBoard = _board()
	assert_true(board.visible, "积载一屏接管")
	assert_false(A3Screens.of(host).pick_list.visible, "名单屏不接")
	assert_false(host._panel.visible, "不弹通用菜单")
	assert_eq(board.cards().size(), 2, "每条船一张船卡")
	assert_eq(board.load_buttons().size(), 3, "每种货一行")
	var used: Label = board.cards()[0].find_child("Used", true, false) as Label
	assert_eq(used.text, host.label(TextRef.ui("fleet.cargo.used", [108, 140])))
	var head: Label = board.find_child("Head3", true, false) as Label
	assert_eq(head.text, host.label(TextRef.ui("fleet.ship", ["船10"])), "最后一栏写当前船名")
	host.cancel()
	await wait_process_frames(1)


## 默认本次搬运数量：暂存有货取能装上的量；“装上”答 set_amount（船上总量＋数量），“卸下”答减。
func test_load_and_unload_answer_set_amount() -> void:
	var answers: Array[Choice] = []
	await _ask(_spec(), answers)
	var board: FleetCargoBoard = _board()
	assert_eq(board.step(), 12, "胡椒行默认搬 12")
	for row: int in 2:
		for button: Button in [board.load_buttons()[row], board.unload_buttons()[row]]:
			var over: Control = await RealInput.hovered(
				get_tree(), button.get_viewport(), button.get_global_rect().get_center()
			)
			assert_eq(over, button, "圆钮不被数量框盖住")
	assert_true(await RealInput.click_control(get_tree(), board.load_buttons()[0]))
	await wait_process_frames(1)
	assert_eq(answers.size(), 1)
	var loaded: Choice = answers[0]
	assert_eq(CargoBoardSpec.command(loaded), CargoBoardSpec.Command.SET)
	assert_eq(CargoBoardSpec.numbers(loaded), [0, 12] as Array[int], "胡椒装到 12")
	await _ask(_spec(), answers)
	assert_true(await RealInput.click_control(get_tree(), board.unload_buttons()[1]))
	await wait_process_frames(1)
	var unloaded: Choice = answers[1]
	assert_eq(board.focus_row(), 1, "点哪行的钮焦点就移到哪行")
	assert_eq(CargoBoardSpec.numbers(unloaded), [1, 9] as Array[int], "葡萄酒 15 卸下 6 剩 9")


func test_step_box_typed_amount_is_used() -> void:
	var answers: Array[Choice] = []
	await _ask(_spec(), answers)
	var board: FleetCargoBoard = _board()
	var box: LineEdit = board.step_box()
	assert_not_null(box, "焦点行两钮之间有数量框")
	box.text = "5"
	box.text_changed.emit("5")
	assert_eq(board.step(), 5)
	assert_true(await RealInput.click_control(get_tree(), board.load_buttons()[0]))
	await wait_process_frames(1)
	var loaded: Choice = answers[0]
	assert_eq(CargoBoardSpec.numbers(loaded), [0, 5] as Array[int])


func test_ship_card_answers_tab_and_load_all() -> void:
	var answers: Array[Choice] = []
	await _ask(_spec(), answers)
	var board: FleetCargoBoard = _board()
	assert_true(await RealInput.click_control(get_tree(), board.cards()[1]))
	await wait_process_frames(1)
	var tab: Choice = answers[0]
	assert_eq(CargoBoardSpec.command(tab), CargoBoardSpec.Command.TAB)
	assert_eq(CargoBoardSpec.numbers(tab), [1] as Array[int])
	await _ask(_spec(1), answers)
	assert_eq(board.load_buttons().size(), 2, "换船后表换成这条船的行")
	assert_true(await RealInput.click_control(get_tree(), board.load_all_button()))
	await wait_process_frames(1)
	var all: Choice = answers[1]
	assert_eq(CargoBoardSpec.command(all), CargoBoardSpec.Command.LOAD_ALL)


func test_empty_pool_greys_load_and_done_cancels() -> void:
	var answers: Array[Choice] = []
	await _ask(_spec(0, false), answers)
	var board: FleetCargoBoard = _board()
	assert_true(board.load_all_button().disabled, "暂存空：全部装上灰掉")
	assert_true(board.load_buttons()[0].disabled, "暂存没有这种货：装上灰掉")
	assert_false(board.unload_buttons()[1].disabled, "船上有货：可以卸下")
	assert_true(board.unload_buttons()[0].disabled, "船上没有：卸下灰掉")
	assert_true(board.keeps_for(&"confirm"), "退出确认时面板垫在后面")
	assert_true(await RealInput.click_control(get_tree(), board.shell.done_button()))
	await wait_process_frames(1)
	var done: Choice = answers[0]
	assert_true(done.cancelled, "完成＝取消，交给流程问丢弃或“可以吗？”")


## 用户 11-21：长列表统一翻页铆扣（UI-15），不出滚动条；行多于一屏、船多于四条时上下／左右沿钉铆扣，点了翻页。
func test_long_lists_use_rivets_not_scrollbars() -> void:
	var spec: CargoBoardSpec = _spec()
	var ships: Array = spec.board["ships"]
	var first: Dictionary = ships[0]
	var rows: Array = first["rows"]
	for extra: int in 6:
		rows.append(
			{"kind": &"goods", "goods_id": 10 + extra, "amount": 1, "limit": 5, "pending": 0}
		)
		spec.item_names.append(TextRef.ui("fleet.ship", ["货%d" % extra]))
	for uid: int in [12, 13, 14]:
		ships.append({"uid": uid, "rows": [], "used": 0, "capacity": 50})
		spec.options.append(MenuOption.make(uid, TextRef.ui("fleet.ship", ["船%d" % uid])))
		spec.rows.append({"ship_type": 1})
		spec.ship_names.append(TextRef.ui("fleet.ship", ["船%d" % uid]))
	var answers: Array[Choice] = []
	await _ask(spec, answers)
	await wait_process_frames(3)
	var board: FleetCargoBoard = _board()
	for name: String in ["RowScroll", "ShipScroll"]:
		var scroll: ScrollContainer = board.find_child(name, true, false) as ScrollContainer
		assert_not_null(scroll, name)
		assert_false(scroll.get_v_scroll_bar().visible, "%s 不出竖滚动条" % name)
		assert_false(scroll.get_h_scroll_bar().visible, "%s 不出横滚动条" % name)
		var rivets: RivetScroll = scroll.get_node("Rivets") as RivetScroll
		assert_true(rivets.down.visible, "%s 往后的铆扣在" % name)
		if name == "RowScroll":
			# 主导 11-22：行区上下各让出铆扣带，铆扣不压任何圆钮。
			for coin: Button in board.load_buttons() + board.unload_buttons():
				if not coin.is_visible_in_tree():
					continue
				var shown: Rect2 = coin.get_global_rect().intersection(scroll.get_global_rect())
				if shown.size.y <= 0.0:
					continue
				for hint: FacilityScrollHint in [rivets.up, rivets.down]:
					assert_false(hint.get_global_rect().intersects(shown), "铆扣不与 %s 相叠" % coin.name)
		assert_false(rivets.can_back(), "%s 开头不能往前翻" % name)
		assert_true(await RealInput.click_control(get_tree(), rivets.down))
		await wait_process_frames(2)
		assert_true(rivets.can_back(), "%s 点铆扣翻过去了" % name)
	host.cancel()
	await wait_process_frames(1)


# RC-420：按下“装上”与松开之间来了界面倍率通知（倍率也变了），这次点击照样作答。
func test_rc420_load_click_survives_scale_announce() -> void:
	var answers: Array[Choice] = []
	await _ask(_spec(), answers)
	await ScaleClick.press_through_announce(self, _board().load_buttons()[0], 125)
	await wait_process_frames(1)
	assert_eq(answers.size(), 1, "按着时来的倍率通知不吞点击")
	if not answers.is_empty():
		assert_eq(CargoBoardSpec.command(answers[0]), CargoBoardSpec.Command.SET)


func test_hover_changes_cargo_row_without_loading_or_interrupting_edit() -> void:
	var answers: Array[Choice] = []
	await _ask(_spec(), answers)
	var board: FleetCargoBoard = _board()
	var row: Control = board.find_child("Row1", true, false) as Control
	await RealInput.move(get_tree(), get_viewport(), row.get_global_rect().get_center())
	assert_eq(board.focus_row(), 1)
	board.step_box().grab_focus()
	var other: Control = board.find_child("Row2", true, false) as Control
	await RealInput.move(get_tree(), get_viewport(), other.get_global_rect().get_center())
	assert_eq(board.focus_row(), 1)
	assert_true(answers.is_empty())
