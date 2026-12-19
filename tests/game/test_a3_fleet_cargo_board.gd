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


func test_hover_does_not_steal_cargo_row_and_click_locks() -> void:
	var answers: Array[Choice] = []
	await _ask(_spec(), answers)
	var board: FleetCargoBoard = _board()
	var row: Control = board.find_child("Row1", true, false) as Control
	var name_spot: Vector2 = row.get_global_rect().position + Vector2(60.0, row.size.y * 0.5)
	await RealInput.move(get_tree(), get_viewport(), name_spot)
	await wait_process_frames(1)
	assert_eq(board.focus_row(), 0, "悬停积载行不抢换行焦点")
	var hover_style: StyleBoxFlat = row.get_theme_stylebox(&"panel") as StyleBoxFlat
	assert_eq(hover_style.bg_color, FleetCargoBoard.HOVER_FILL, "未选中积载行悬停显示浅色预览")
	await RealInput.click(get_tree(), get_viewport(), name_spot)
	await wait_process_frames(1)
	assert_eq(board.focus_row(), 1, "点击积载行锁定焦点行")
	var other: Control = board.find_child("Row2", true, false) as Control
	var other_spot: Vector2 = other.get_global_rect().position + Vector2(60.0, other.size.y * 0.5)
	await RealInput.move(get_tree(), get_viewport(), other_spot)
	assert_eq(board.focus_row(), 1, "划过其他行仍保持当前焦点行")
	assert_true(answers.is_empty())


func _long_spec(ship: int = 0) -> CargoBoardSpec:
	var spec: CargoBoardSpec = _spec(ship)
	var ships: Array = spec.board["ships"]
	for ship_index: int in 2:
		var entry: Dictionary = ships[ship_index]
		var rows: Array = entry["rows"]
		if rows.size() < 3:
			rows.append({"kind": &"water", "goods_id": -1, "amount": 30, "limit": 30, "pending": 0})
		for extra: int in 6:
			rows.append(
				{"kind": &"goods", "goods_id": 10 + extra, "amount": 2, "limit": 10, "pending": 4}
			)
	for extra: int in 6:
		spec.item_names.append(TextRef.ui("fleet.ship", ["货%d" % extra]))
	for uid: int in [12, 13, 14]:
		ships.append({"uid": uid, "rows": [], "used": 0, "capacity": 50})
		spec.options.append(MenuOption.make(uid, TextRef.ui("fleet.ship", ["船%d" % uid])))
		spec.rows.append({"ship_type": 1})
		spec.ship_names.append(TextRef.ui("fleet.ship", ["船%d" % uid]))
	return spec


## Astra P1：滚轮与右键不得改选积载行或清掉已输入数量。
func test_wheel_and_right_click_do_not_switch_row_or_drop_custom_step() -> void:
	var spec: CargoBoardSpec = _long_spec()
	spec.cancellable = false
	var answers: Array[Choice] = []
	await _ask(spec, answers)
	await wait_process_frames(3)
	var board: FleetCargoBoard = _board()
	var box: LineEdit = board.step_box()
	box.grab_focus()
	box.text = "3"
	box.text_changed.emit("3")
	assert_eq(board.focus_row(), 0)
	assert_eq(board.step(), 3)
	var row2: Control = board.find_child("Row2", true, false) as Control
	var spot: Vector2 = row2.get_global_rect().position + Vector2(60.0, row2.size.y * 0.5)
	await RealInput.wheel(get_tree(), get_viewport(), spot, false)
	await wait_process_frames(2)
	var scroll: ScrollContainer = board.find_child("RowScroll", true, false) as ScrollContainer
	assert_gt(scroll.scroll_vertical, 0, "滚轮照常滚动货单")
	assert_eq(board.focus_row(), 0, "向下滚轮不得切走已选中货物")
	assert_eq(board.step(), 3, "向下滚轮不得清掉自定义数量")
	assert_true(board.step_box().has_focus(), "编辑数量中跨行滚轮不销毁输入框")
	await RealInput.wheel(get_tree(), get_viewport(), spot, true)
	await wait_process_frames(2)
	assert_eq(board.focus_row(), 0, "向上滚轮不得切走已选中货物")
	assert_eq(board.step(), 3, "向上滚轮不得清掉自定义数量")
	await RealInput.click(get_tree(), get_viewport(), spot, MOUSE_BUTTON_MIDDLE)
	await RealInput.click(get_tree(), get_viewport(), spot, MOUSE_BUTTON_RIGHT)
	await wait_process_frames(1)
	assert_eq(board.focus_row(), 0, "非左键点击落行不得改选货物")
	assert_eq(board.step(), 3, "非左键点击落行不得清掉自定义数量")
	box.release_focus()
	# 确认装货仍然作用在原首行且使用自定义数量 3。
	var confirm: InputEventAction = InputEventAction.new()
	confirm.action = &"app_confirm"
	confirm.pressed = true
	assert_true(board.handle_input(confirm))
	await wait_process_frames(1)
	assert_eq(answers.size(), 1)
	assert_eq(CargoBoardSpec.numbers(answers[0]), [0, 3] as Array[int], "仍按自定义数量 3 装入首行")


## Astra P1：退出确认期间触发 UiScale.announce() 重建后，横竖翻页铆扣依然冻结且不可点击，答否重开后恢复。
func test_frozen_rivets_stay_unclickable_after_scale_announce_rebuild() -> void:
	var answers: Array[Choice] = []
	await _ask(_long_spec(), answers)
	await wait_process_frames(3)
	var board: FleetCargoBoard = _board()
	assert_true(await RealInput.click_control(get_tree(), board.shell.done_button()))
	await wait_process_frames(1)
	var replies: Array[Choice] = []
	var ask_discard: Callable = func() -> void:
		var card: ConfirmCardSpec = ConfirmCardSpec.question(TextRef.ui("shipyard.confirm", [0xd3]))
		replies.append(await host.choose(card))
	ask_discard.call()
	await wait_process_frames(3)
	# 依次测试改倍率（125%）与同倍率重排。
	for percent: int in [125, 125, 100]:
		UiScale.configure(1.0, percent, Vector2(get_window().size))
		UiScale.announce()
		await wait_process_frames(4)
		for scroll_name: String in ["RowScroll", "ShipScroll"]:
			var scroll: ScrollContainer = (
				board.find_child(scroll_name, true, false) as ScrollContainer
			)
			var rivets: RivetScroll = scroll.get_node("Rivets") as RivetScroll
			assert_eq(
				rivets.down.mouse_filter,
				Control.MOUSE_FILTER_IGNORE,
				"%s 冻结重建后铆扣不接点击（%d%%）" % [scroll_name, percent]
			)
			await RealInput.click(
				get_tree(), get_viewport(), rivets.down.get_global_rect().get_center()
			)
			await wait_process_frames(2)
			assert_eq(scroll.scroll_vertical, 0, "%s 冻结态点铆扣纵向不滚动" % scroll_name)
			assert_eq(scroll.scroll_horizontal, 0, "%s 冻结态点铆扣横向不滚动" % scroll_name)
	# 冻结态悬停不产生预览底色。
	var row1: Control = board.find_child("Row1", true, false) as Control
	await RealInput.move(
		get_tree(), get_viewport(), row1.get_global_rect().position + Vector2(60.0, 20.0)
	)
	await wait_process_frames(1)
	var frozen_style: StyleBoxFlat = row1.get_theme_stylebox(&"panel") as StyleBoxFlat
	assert_eq(frozen_style.bg_color, Color.TRANSPARENT, "冻结态抑制悬停预览")
	# 点“否”并重开工作台，铆扣恢复可点。
	assert_true(await RealInput.click_control(get_tree(), host.confirm_card._no))
	await wait_process_frames(2)
	await _ask(_long_spec(), answers)
	await wait_process_frames(3)
	var row_scroll: ScrollContainer = board.find_child("RowScroll", true, false) as ScrollContainer
	var row_rivets: RivetScroll = row_scroll.get_node("Rivets") as RivetScroll
	assert_true(await RealInput.click_control(get_tree(), row_rivets.down))
	await wait_process_frames(2)
	assert_gt(row_scroll.scroll_vertical, 0, "答否重开后铆扣恢复正常翻页")
	host.cancel()
	await wait_process_frames(1)


## Astra P2：长货单下键盘与手柄方向键移动焦点时，焦点行与数量输入框自动滚入可见区。
func test_keyboard_and_dpad_scroll_focused_row_into_view() -> void:
	var answers: Array[Choice] = []
	await _ask(_long_spec(), answers)
	await wait_process_frames(3)
	var board: FleetCargoBoard = _board()
	var scroll: ScrollContainer = board.find_child("RowScroll", true, false) as ScrollContainer
	for step_i: int in 7:
		var ev: InputEventAction = InputEventAction.new()
		ev.action = &"app_down"
		ev.pressed = true
		assert_true(board.handle_input(ev))
	await wait_process_frames(2)
	assert_eq(board.focus_row(), 7)
	assert_gt(scroll.scroll_vertical, 0, "键盘下移把屏外焦点行滚入视野")
	var view_rect: Rect2 = scroll.get_global_rect()
	var box_rect: Rect2 = board.step_box().get_global_rect()
	assert_true(
		(
			box_rect.position.y >= view_rect.position.y - 1.0
			and box_rect.end.y <= view_rect.end.y + 1.0
		),
		"下移后数量框落在滚动可视区内"
	)
	# 用手柄十字键回到首行，滚动区跟着滚回顶部。
	for step_i: int in 7:
		var pad: InputEventJoypadButton = InputEventJoypadButton.new()
		pad.button_index = JOY_BUTTON_DPAD_UP
		pad.pressed = true
		assert_true(board.handle_input(pad))
	await wait_process_frames(2)
	assert_eq(board.focus_row(), 0)
	assert_eq(scroll.scroll_vertical, 0, "手柄上移回首行时滚回顶部")
	box_rect = board.step_box().get_global_rect()
	assert_true(
		(
			box_rect.position.y >= view_rect.position.y - 1.0
			and box_rect.end.y <= view_rect.end.y + 1.0
		),
		"回顶后首行数量框可见"
	)
	host.cancel()
	await wait_process_frames(1)


func _assert_step_box_in_scroll(board: FleetCargoBoard, tag: String) -> void:
	var scroll: ScrollContainer = board.find_child("RowScroll", true, false) as ScrollContainer
	var view_rect: Rect2 = scroll.get_global_rect()
	var box_rect: Rect2 = board.step_box().get_global_rect()
	assert_true(
		(
			box_rect.position.y >= view_rect.position.y - 1.0
			and box_rect.end.y <= view_rect.end.y + 1.0
		),
		tag
	)


## Astra 二审 P1：切船必须回到顶部且首行数量框可见，同船刷新则保留滚动偏移。
func test_switch_ship_resets_scroll_to_top_while_same_ship_keeps_scroll() -> void:
	get_window().size = Vector2i(1920, 1080)
	UiScale.configure(1.0, 100, Vector2(1920, 1080))
	var answers: Array[Choice] = []
	await _ask(_long_spec(0), answers)
	await wait_process_frames(3)
	var board: FleetCargoBoard = _board()
	var scroll: ScrollContainer = board.find_child("RowScroll", true, false) as ScrollContainer
	var rivets: RivetScroll = scroll.get_node("Rivets") as RivetScroll
	assert_true(await RealInput.click_control(get_tree(), rivets.down))
	await wait_process_frames(2)
	var scrolled: int = scroll.scroll_vertical
	assert_gt(scrolled, 0, "船 0 向下翻页产生滚动偏移")
	# 同船提交一次装货动作并刷新，保留原有滚动偏移。
	assert_true(await RealInput.click_control(get_tree(), board.load_all_button()))
	await wait_process_frames(1)
	assert_eq(answers.size(), 1)
	assert_eq(CargoBoardSpec.command(answers[0]), CargoBoardSpec.Command.LOAD_ALL)
	await _ask(_long_spec(0), answers)
	await wait_process_frames(3)
	scroll = board.find_child("RowScroll", true, false) as ScrollContainer
	assert_eq(scroll.scroll_vertical, scrolled, "同船刷新保留原有滚动偏移")
	# 真实点击第 2 张船卡切到船 1，偏移必须归零且首行数量框可见。
	assert_true(await RealInput.click_control(get_tree(), board.cards()[1]))
	await wait_process_frames(1)
	assert_eq(answers.size(), 2)
	assert_eq(CargoBoardSpec.command(answers[1]), CargoBoardSpec.Command.TAB)
	assert_eq(CargoBoardSpec.numbers(answers[1]), [1] as Array[int])
	await _ask(_long_spec(1), answers)
	await wait_process_frames(3)
	scroll = board.find_child("RowScroll", true, false) as ScrollContainer
	assert_eq(board.focus_row(), 0, "切船后逻辑焦点回首行")
	assert_eq(scroll.scroll_vertical, 0, "点击船卡切船后滚动偏移归零")
	_assert_step_box_in_scroll(board, "点击切船后新船首行数量框可见")
	# 船 1 翻页到底后用 PageUp 切回船 0，同样归零且可见。
	rivets = scroll.get_node("Rivets") as RivetScroll
	assert_true(await RealInput.click_control(get_tree(), rivets.down))
	await wait_process_frames(2)
	assert_gt(scroll.scroll_vertical, 0, "船 1 向下翻页成功")
	var page_up: InputEventAction = InputEventAction.new()
	page_up.action = &"app_page_up"
	page_up.pressed = true
	assert_true(board.handle_input(page_up))
	await wait_process_frames(1)
	assert_eq(answers.size(), 3)
	assert_eq(CargoBoardSpec.command(answers[2]), CargoBoardSpec.Command.TAB)
	assert_eq(CargoBoardSpec.numbers(answers[2]), [0] as Array[int])
	await _ask(_long_spec(0), answers)
	await wait_process_frames(3)
	scroll = board.find_child("RowScroll", true, false) as ScrollContainer
	assert_eq(board.focus_row(), 0, "PageUp 切船后逻辑焦点回首行")
	assert_eq(scroll.scroll_vertical, 0, "PageUp 切船后滚动偏移归零")
	_assert_step_box_in_scroll(board, "PageUp 切船后新船首行数量框可见")
	# 船 0 翻页到底后用 PageDown 切到船 1，同样归零且可见。
	rivets = scroll.get_node("Rivets") as RivetScroll
	assert_true(await RealInput.click_control(get_tree(), rivets.down))
	await wait_process_frames(2)
	assert_gt(scroll.scroll_vertical, 0, "船 0 再次向下翻页成功")
	var page_down: InputEventAction = InputEventAction.new()
	page_down.action = &"app_page_down"
	page_down.pressed = true
	assert_true(board.handle_input(page_down))
	await wait_process_frames(1)
	assert_eq(answers.size(), 4)
	assert_eq(CargoBoardSpec.command(answers[3]), CargoBoardSpec.Command.TAB)
	assert_eq(CargoBoardSpec.numbers(answers[3]), [1] as Array[int])
	await _ask(_long_spec(1), answers)
	await wait_process_frames(3)
	scroll = board.find_child("RowScroll", true, false) as ScrollContainer
	assert_eq(board.focus_row(), 0, "PageDown 切船后逻辑焦点回首行")
	assert_eq(scroll.scroll_vertical, 0, "PageDown 切船后滚动偏移归零")
	_assert_step_box_in_scroll(board, "PageDown 切船后新船首行数量框可见")
	host.cancel()
	await wait_process_frames(1)


## Astra 二审 P2：同船切换 100%→150%→100% 时，底行／中段可见焦点不离屏；用户主动滚离焦点时不强行拉回；
## 冻结确认态重排仍保留偏移且铆扣不可点击。
func test_rescale_keeps_visible_focus_row_in_view_and_respects_user_scroll() -> void:
	get_window().size = Vector2i(1920, 1080)
	UiScale.configure(1.0, 100, Vector2(1920, 1080))
	var answers: Array[Choice] = []
	await _ask(_long_spec(0), answers)
	await wait_process_frames(3)
	var board: FleetCargoBoard = _board()
	# 1. 键盘移到底行（第 8 行），切 150% 再回 100%，底行数量框持续可见且贴底。
	for step_i: int in 8:
		var down: InputEventAction = InputEventAction.new()
		down.action = &"app_down"
		down.pressed = true
		assert_true(board.handle_input(down))
	await wait_process_frames(2)
	assert_eq(board.focus_row(), 8)
	_assert_step_box_in_scroll(board, "100% 底行数量框初始可见")
	for percent: int in [150, 100]:
		UiScale.configure(1.0, percent, Vector2(1920, 1080))
		UiScale.announce()
		await wait_process_frames(5)
		var scroll: ScrollContainer = board.find_child("RowScroll", true, false) as ScrollContainer
		var rivets: RivetScroll = scroll.get_node("Rivets") as RivetScroll
		assert_eq(board.focus_row(), 8, "%d%% 底行焦点保持" % percent)
		assert_false(rivets.can_on(), "%d%% 底行保持贴底" % percent)
		_assert_step_box_in_scroll(board, "%d%% 变倍率后底行数量框仍可见" % percent)
	# 2. 移到中段（第 5 行），切 150% 再回 100%，中段焦点持续可见。
	for step_i: int in 3:
		var up: InputEventAction = InputEventAction.new()
		up.action = &"app_up"
		up.pressed = true
		assert_true(board.handle_input(up))
	await wait_process_frames(2)
	assert_eq(board.focus_row(), 5)
	for percent: int in [150, 100]:
		UiScale.configure(1.0, percent, Vector2(1920, 1080))
		UiScale.announce()
		await wait_process_frames(5)
		assert_eq(board.focus_row(), 5, "%d%% 中段焦点保持" % percent)
		_assert_step_box_in_scroll(board, "%d%% 变倍率后中段数量框仍可见" % percent)
	# 3. 焦点在首行，用户点向下铆扣滚离焦点后变倍率，不得强行拉回首行。
	for step_i: int in 5:
		var up_top: InputEventAction = InputEventAction.new()
		up_top.action = &"app_up"
		up_top.pressed = true
		assert_true(board.handle_input(up_top))
	await wait_process_frames(2)
	assert_eq(board.focus_row(), 0)
	var scroll_now: ScrollContainer = board.find_child("RowScroll", true, false) as ScrollContainer
	var rivets_now: RivetScroll = scroll_now.get_node("Rivets") as RivetScroll
	assert_true(await RealInput.click_control(get_tree(), rivets_now.down))
	await wait_process_frames(2)
	assert_gt(scroll_now.scroll_vertical, 0, "用户主动滚离首行")
	UiScale.configure(1.0, 150, Vector2(1920, 1080))
	UiScale.announce()
	await wait_process_frames(5)
	scroll_now = board.find_child("RowScroll", true, false) as ScrollContainer
	rivets_now = scroll_now.get_node("Rivets") as RivetScroll
	assert_eq(board.focus_row(), 0, "变倍率不改变首行焦点")
	assert_gt(scroll_now.scroll_vertical, 0, "用户滚离首行后变倍率不得强行拉回顶部")
	assert_false(rivets_now.can_on(), "用户滚到底后 150% 仍保持贴底")
	# 4. 冻结确认期间变回 100%，保持偏移且铆扣冻结不可点。
	assert_true(await RealInput.click_control(get_tree(), board.shell.done_button()))
	await wait_process_frames(1)
	var replies: Array[Choice] = []
	var ask_discard: Callable = func() -> void:
		var card: ConfirmCardSpec = ConfirmCardSpec.question(TextRef.ui("shipyard.confirm", [0xd3]))
		replies.append(await host.choose(card))
	ask_discard.call()
	await wait_process_frames(3)
	UiScale.configure(1.0, 100, Vector2(1920, 1080))
	UiScale.announce()
	await wait_process_frames(5)
	scroll_now = board.find_child("RowScroll", true, false) as ScrollContainer
	rivets_now = scroll_now.get_node("Rivets") as RivetScroll
	assert_gt(scroll_now.scroll_vertical, 0, "冻结态变倍率保留滚动偏移")
	assert_eq(rivets_now.up.mouse_filter, Control.MOUSE_FILTER_IGNORE, "冻结态变倍率后上铆扣仍不可点")
	assert_eq(rivets_now.down.mouse_filter, Control.MOUSE_FILTER_IGNORE, "冻结态变倍率后下铆扣仍不可点")
	host.cancel()
	await wait_process_frames(1)


## 玩家反馈 #7：积载分配留有余货按“完成”退出时，丢弃确认卡画在积载面板上层、面板冻结且不吞点击，
## 点“否”返回重问后恢复可操作，点“是”确认丢弃并收起面板。
func test_discard_confirm_card_renders_above_frozen_cargo_board_and_exits() -> void:
	var answers: Array[Choice] = []
	await _ask(_spec(0, true), answers)
	var board: FleetCargoBoard = _board()
	assert_true(await RealInput.click_control(get_tree(), board.shell.done_button()))
	await wait_process_frames(1)
	assert_eq(answers.size(), 1)
	assert_true(answers[0].cancelled, "按完成发出取消")
	assert_true(board.visible, "确认前工作台暂留")
	var replies: Array[Choice] = []
	var ask_discard: Callable = func() -> void:
		var card: ConfirmCardSpec = ConfirmCardSpec.question(TextRef.ui("shipyard.confirm", [0xd3]))
		replies.append(await host.choose(card))
	ask_discard.call()
	await wait_process_frames(3)
	var card: ConfirmCardView = host.confirm_card
	assert_true(card.visible, "丢弃确认卡可见")
	assert_true(board.visible, "积载面板垫在确认卡后")
	assert_gt(card.get_index(), board.get_index(), "确认卡必须画在积载面板上层")
	var over_yes: Control = await RealInput.hovered(
		get_tree(), card._yes.get_viewport(), card._yes.get_global_rect().get_center()
	)
	assert_eq(over_yes, card._yes, "确认卡“是”钮命中在最上层，不被积载面板截走")
	# 冻结态下点击面板原按钮或按换船键不漏给积载面板。
	var pgdn: InputEventAction = InputEventAction.new()
	pgdn.action = &"app_page_down"
	pgdn.pressed = true
	assert_false(board.handle_input(pgdn), "确认卡在场时积载面板不截键盘")
	await RealInput.click(
		get_tree(), get_viewport(), board.load_buttons()[0].get_global_rect().get_center()
	)
	await wait_process_frames(1)
	assert_eq(replies.size(), 0, "点积载面板按钮不干扰确认卡")
	# 先答“否”并重开工作台，确认能恢复正常点击。
	assert_true(await RealInput.click_control(get_tree(), card._no))
	await wait_process_frames(2)
	assert_eq(replies.size(), 1)
	assert_eq(replies[0].value, ConfirmCardSpec.NO, "点“否”答 0")
	await _ask(_spec(0, true), answers)
	assert_true(board.visible, "答“否”后流程重开积载面板")
	assert_eq(board.shell.modulate, Color.WHITE, "重开后解除压暗")
	assert_true(await RealInput.click_control(get_tree(), board.shell.done_button()))
	await wait_process_frames(1)
	ask_discard.call()
	await wait_process_frames(3)
	assert_true(await RealInput.click_control(get_tree(), card._yes))
	await wait_process_frames(2)
	assert_eq(replies.size(), 2)
	assert_eq(replies[1].value, ConfirmCardSpec.YES, "点“是”确认丢弃")
	assert_false(card.visible, "确认卡关闭")
	assert_false(board.visible, "确认丢弃后积载面板干净收起，不再残留遮屏")
	assert_false(FleetPanelShell.open, "顶栏面板占用标记释放")


## Astra 三审 P2：退出确认（0xd3 有余货／0xdb 无余货）返回同一积载流程时保留原选中行、自定义搬运量与滚动位，
## 真正退出（0xd3 答是、0xdb 答是或取消）后新开会话则彻底重置，不向新会话泄漏旧编辑态。
func test_exit_confirm_no_keeps_edit_state_and_exit_resets_next_session() -> void:
	get_window().size = Vector2i(1920, 1080)
	UiScale.configure(1.0, 100, Vector2(1920, 1080))
	var answers: Array[Choice] = []
	# 1. 有余货（0xd3 船厂入口）：移到第 5 行产生偏移、填自定义量 3。
	await _ask(_long_spec(0), answers)
	await wait_process_frames(3)
	var board: FleetCargoBoard = _board()
	for step_i: int in 5:
		var down: InputEventAction = InputEventAction.new()
		down.action = &"app_down"
		down.pressed = true
		assert_true(board.handle_input(down))
	await wait_process_frames(2)
	var scroll: ScrollContainer = board.find_child("RowScroll", true, false) as ScrollContainer
	var saved_top: int = scroll.scroll_vertical
	assert_eq(board.focus_row(), 5)
	assert_gt(saved_top, 0, "第 5 行产生滚动偏移")
	board.step_box().text = "3"
	board.step_box().text_changed.emit("3")
	assert_eq(board.step(), 3)
	# 点完成 -> 0xd3 答“否” -> 重开同船必须保留行 5、数量 3 与原偏移，且实际装货按 3 计。
	assert_true(await RealInput.click_control(get_tree(), board.shell.done_button()))
	await wait_process_frames(1)
	var confirm_replies: Array[Choice] = []
	var ask_confirm: Callable = func(code: int) -> void:
		confirm_replies.append(await host.confirm(TextRef.ui("shipyard.confirm", [code])))
	ask_confirm.call(0xd3)
	await wait_process_frames(3)
	assert_true(await RealInput.click_control(get_tree(), host._buttons[1]))
	await wait_process_frames(2)
	assert_eq(confirm_replies[0].value, 0)
	await _ask(_long_spec(0), answers)
	await wait_process_frames(3)
	scroll = board.find_child("RowScroll", true, false) as ScrollContainer
	assert_eq(board.focus_row(), 5, "0xd3 答否保留原选中行")
	assert_eq(board.step(), 3, "0xd3 答否保留自定义搬运量")
	assert_eq(board.step_box().text, "3", "0xd3 答否数量框仍显示 3")
	assert_eq(scroll.scroll_vertical, saved_top, "0xd3 答否保留滚动偏移")
	var load_key: InputEventAction = InputEventAction.new()
	load_key.action = &"app_right"
	load_key.pressed = true
	assert_true(board.handle_input(load_key))
	await wait_process_frames(1)
	assert_eq(CargoBoardSpec.numbers(answers[-1]), [5, 5] as Array[int], "答否后按自定义量 3 装货（2+3=5）")
	# 同船刷新后，0xd3 按取消同样返回流程，保留编辑态。
	await _ask(_long_spec(0), answers)
	await wait_process_frames(3)
	assert_true(await RealInput.click_control(get_tree(), board.shell.done_button()))
	await wait_process_frames(1)
	ask_confirm.call(0xd3)
	await wait_process_frames(3)
	host.cancel()
	await wait_process_frames(2)
	await _ask(_long_spec(0), answers)
	await wait_process_frames(3)
	scroll = board.find_child("RowScroll", true, false) as ScrollContainer
	assert_eq(board.focus_row(), 5, "0xd3 取消按否回流程，保留原选中行")
	assert_eq(board.step(), 3, "0xd3 取消保留自定义搬运量")
	assert_eq(scroll.scroll_vertical, saved_top, "0xd3 取消保留滚动偏移")
	# 0xd3 答“是”真正退出后再新开同船，不泄漏旧行／数量／偏移。
	assert_true(await RealInput.click_control(get_tree(), board.shell.done_button()))
	await wait_process_frames(1)
	ask_confirm.call(0xd3)
	await wait_process_frames(3)
	assert_true(await RealInput.click_control(get_tree(), host._buttons[0]))
	await wait_process_frames(2)
	await _ask(_long_spec(0), answers)
	await wait_process_frames(3)
	scroll = board.find_child("RowScroll", true, false) as ScrollContainer
	assert_eq(board.focus_row(), 0, "0xd3 答是退出后新开回到首行")
	assert_eq(board.step(), 12, "0xd3 答是退出后新开恢复默认搬运量")
	assert_eq(scroll.scroll_vertical, 0, "0xd3 答是退出后新开滚动位归零")
	host.cancel()
	await wait_process_frames(1)
	ask_confirm.call(0xd3)
	await wait_process_frames(2)
	assert_true(await RealInput.click_control(get_tree(), host._buttons[0]))
	await wait_process_frames(2)
	# 2. 无余货（0xdb 港内入口）：第 1 行葡萄酒 15 改自定义量 3；答否保留并按 3 卸货，取消则退出并重置新会话。
	await _ask(_spec(0, false), answers)
	await wait_process_frames(2)
	var down_city: InputEventAction = InputEventAction.new()
	down_city.action = &"app_down"
	down_city.pressed = true
	assert_true(board.handle_input(down_city))
	assert_eq(board.focus_row(), 1)
	board.step_box().text = "3"
	board.step_box().text_changed.emit("3")
	assert_eq(board.step(), 3)
	assert_true(await RealInput.click_control(get_tree(), board.shell.done_button()))
	await wait_process_frames(1)
	ask_confirm.call(0xdb)
	await wait_process_frames(3)
	assert_true(await RealInput.click_control(get_tree(), host._buttons[1]))
	await wait_process_frames(2)
	await _ask(_spec(0, false), answers)
	await wait_process_frames(2)
	assert_eq(board.focus_row(), 1, "0xdb 答否保留原选中行")
	assert_eq(board.step(), 3, "0xdb 答否保留自定义搬运量")
	var unload_key: InputEventAction = InputEventAction.new()
	unload_key.action = &"app_left"
	unload_key.pressed = true
	assert_true(board.handle_input(unload_key))
	await wait_process_frames(1)
	assert_eq(
		CargoBoardSpec.numbers(answers[-1]), [1, 12] as Array[int], "0xdb 答否后按自定义量 3 卸货（15-3=12）"
	)
	await _ask(_spec(0, false), answers)
	await wait_process_frames(2)
	assert_true(await RealInput.click_control(get_tree(), board.shell.done_button()))
	await wait_process_frames(1)
	ask_confirm.call(0xdb)
	await wait_process_frames(3)
	host.cancel()
	await wait_process_frames(2)
	# 0xdb 取消直接退出，新开同船恢复首行与默认量。
	await _ask(_spec(0, false), answers)
	await wait_process_frames(2)
	assert_eq(board.focus_row(), 0, "0xdb 取消退出后新开回到首行")
	assert_eq(board.step(), 1, "0xdb 取消退出后新开恢复首行默认量")
	host.cancel()
	await wait_process_frames(1)


func test_zero_or_empty_step_resets_to_one() -> void:
	var answers: Array[Choice] = []
	await _ask(_spec(), answers)
	var zero: InputEventKey = InputEventKey.new()
	zero.keycode = KEY_0
	zero.unicode = 48
	zero.pressed = true
	get_viewport().push_input(zero)
	await wait_process_frames(2)
	assert_true(host.active, "数字 0 不触发取消")
	assert_eq(_board().step(), 1)
	_board()._on_step_text("55")
	_board()._on_step_text("")
	assert_eq(_board().step(), 1)
