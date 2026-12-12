# 验收：无（A3 ⑩ 舰队人事·队形变更一屏，定稿帧 17，界面新增；作答仍是槽号，“完成”答 FormationFlow.DONE）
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


## 四条船，已排 placed 条：待选的是其余各条（槽号 placed..3）。
func _panel(placed: int) -> FleetPanelSpec:
	var options: Array[MenuOption] = []
	var rows: Array[Dictionary] = []
	for slot: int in range(placed, 4):
		var name: TextRef = TextRef.ui("fleet.ship", ["船%d" % slot])
		options.append(MenuOption.make(slot, name))
		rows.append({"ship_type": 1, "name": name})
	var spec: FleetPanelSpec = FleetPanelSpec.make_panel(
		&"city.sidebar.formation.ship", options, FleetPanelSpec.FORMATION, rows
	)
	for slot: int in placed:
		spec.lineup.append({"ship_type": 1, "name": TextRef.ui("fleet.ship", ["船%d" % slot])})
	spec.places = 4
	spec.title = FormationFlow.message(218, [placed + 1])
	return spec


func _board() -> FleetFormationBoard:
	return A3Screens.of(host).fleet_formation


func _ask(spec: FleetPanelSpec, answers: Array[Choice]) -> void:
	var ask: Callable = func() -> void: answers.append(await host.choose(spec))
	ask.call()
	await wait_process_frames(2)


func test_panel_shows_waiting_ships_and_lineup_slots() -> void:
	var answers: Array[Choice] = []
	await _ask(_panel(1), answers)
	var board: FleetFormationBoard = _board()
	assert_true(board.visible, "队形变更一屏接管选船")
	assert_true(FleetPanelShell.open, "面板在场：港内压暗街景")
	assert_eq(board.cards().size(), 3, "待选三条")
	assert_eq(board.slots().size(), 4, "四个舰位")
	var first: Label = board.slots()[0].find_child("Name", true, false) as Label
	assert_string_contains(first.text, "船0", "已排的舰位写船名")
	var current: FleetFormationBoard.SlotFrame = board.slots()[1] as FleetFormationBoard.SlotFrame
	assert_eq(current.dash, FleetFormationBoard.DASH_GOLD, "当前舰位金虚线")
	var empty: FleetFormationBoard.SlotFrame = board.slots()[3] as FleetFormationBoard.SlotFrame
	assert_eq(empty.dash, FleetFormationBoard.DASH_BROWN, "空舰位棕虚线")
	assert_false(board.undo_button().disabled, "已排一条：可撤销")


func test_click_card_answers_slot_and_done_answers_done() -> void:
	var answers: Array[Choice] = []
	await _ask(_panel(0), answers)
	var board: FleetFormationBoard = _board()
	assert_true(board.undo_button().disabled, "一艘没排：撤销灰掉")
	assert_true(await RealInput.click_control(get_tree(), board.cards()[2]))
	await wait_process_frames(1)
	assert_eq(answers.size(), 1)
	var picked: Choice = answers[0]
	assert_false(picked.cancelled)
	assert_eq(picked.value, 2, "点船卡回答它的槽号")
	assert_true(board.visible, "选了船先留着，等下一问")
	await _ask(_panel(1), answers)
	assert_true(await RealInput.click_control(get_tree(), board.done_button()))
	await wait_process_frames(1)
	var done: Choice = answers[1]
	assert_eq(done.value, FormationFlow.DONE, "“完成”回答 DONE")


func test_undo_cancels_and_stays_when_lineup_not_empty() -> void:
	var answers: Array[Choice] = []
	await _ask(_panel(2), answers)
	var board: FleetFormationBoard = _board()
	assert_true(await RealInput.click_control(get_tree(), board.undo_button()))
	await wait_process_frames(1)
	assert_eq(answers.size(), 1)
	var undo: Choice = answers[0]
	assert_true(undo.cancelled, "撤销上一条＝取消")
	assert_true(board.visible, "撤销后同一面板接着问")


func test_cancel_with_empty_lineup_hides_panel() -> void:
	var answers: Array[Choice] = []
	await _ask(_panel(0), answers)
	var board: FleetFormationBoard = _board()
	host.cancel()
	await wait_process_frames(1)
	assert_false(board.visible, "一艘没排就取消：收起（RC-291 直接回上一级）")


## 用户 11-21：“可以吗？”弹设施同款羊皮纸问句卡（ConfirmCardSpec 纯问句），队形面板留在后面压暗 33%，
## 卡放在已清空的左栏上、不挡右栏；默认焦点“是”；“是”答 1、“否”答 0。
func _card_ask(replies: Array[Choice]) -> void:
	var question: TextRef = FormationFlow.message(219)
	var card: ConfirmCardSpec = ConfirmCardSpec.question(question)
	var confirm: Callable = func() -> void: replies.append(await host.choose(card))
	confirm.call()
	await wait_process_frames(3)


func test_confirm_card_over_dimmed_panel_yes_and_no() -> void:
	var answers: Array[Choice] = []
	await _ask(_panel(4), answers)
	var board: FleetFormationBoard = _board()
	assert_true(board.keeps_for(&"confirm"))
	assert_false(board.keeps_for(&"menu"))
	var replies: Array[Choice] = []
	await _card_ask(replies)
	var card: ConfirmCardView = host.confirm_card
	assert_true(card.visible, "弹羊皮纸确认卡")
	assert_true(board.visible, "面板留在后面")
	assert_true(board.asking(), "面板转成最终队形")
	assert_false(host._panel.visible, "不弹通用是／否框")
	var panel: PanelContainer = board.find_child("FormationPanel", true, false) as PanelContainer
	assert_eq(panel.modulate, FleetFormationBoard.DIM, "面板压暗 33%")
	for button: Button in [board.done_button(), board.undo_button()]:
		assert_false(button.disabled, "钮保持原样（不画禁用态）")
		assert_eq(button.mouse_filter, Control.MOUSE_FILTER_IGNORE, "卡在场时面板钮不接点击")
		assert_eq(button.focus_mode, Control.FOCUS_NONE)
	assert_eq(get_viewport().gui_get_focus_owner(), card._yes, "默认焦点“是”（原版首项）")
	var rect: Rect2 = card._panel.get_global_rect()
	var slots: Rect2 = board.slots()[0].get_global_rect()
	assert_true(rect.end.x <= slots.position.x, "卡不挡右栏")
	var safe: Rect2 = DisplayLayout.safe_rect(get_viewport().get_visible_rect().size)
	var area: Rect2 = board.card_area(safe)
	assert_true(area.encloses(rect), "卡整张落在左栏内：%s 不在 %s 里" % [rect, area])
	var outer: Rect2 = panel.get_global_rect()
	var seal: Rect2 = card._seal.get_global_rect()
	assert_true(outer.encloses(seal), "火漆不出面板")
	assert_gt(card.get_index(), board.get_index(), "卡画在面板上层")
	assert_true(await RealInput.click_control(get_tree(), card._yes))
	await wait_process_frames(1)
	assert_eq(replies.size(), 1)
	var yes: Choice = replies[0]
	assert_eq(yes.value, ConfirmCardSpec.YES, "“是”答 1")
	await _card_ask(replies)
	assert_true(await RealInput.click_control(get_tree(), card._no))
	await wait_process_frames(1)
	var no: Choice = replies[1]
	assert_eq(no.value, ConfirmCardSpec.NO, "“否”答 0")


## 问“可以吗？”时显示最终队形——已排的后面接上待选各条（“完成”按原顺序补齐），
## 舰位全部填上船名、没有“当前舰位”，左栏待选清空；标题写指令名，不再是选船题。
func test_confirm_shows_final_lineup() -> void:
	var answers: Array[Choice] = []
	var spec: FleetPanelSpec = _panel(1)
	spec.heading = TextRef.ui("fleet.formation.lineup")
	await _ask(spec, answers)
	var board: FleetFormationBoard = _board()
	var replies: Array[Choice] = []
	await _card_ask(replies)
	assert_true(board.asking())
	var heading: Label = board.find_child("Heading", true, false) as Label
	assert_eq(heading.text, host.label(spec.heading), "标题写指令名")
	assert_eq(board.cards().size(), 0, "待选清空")
	assert_eq(board.slots().size(), 4)
	for place: int in 4:
		var label: Label = board.slots()[place].find_child("Name", true, false) as Label
		var expected: String = host.label(
			TextRef.ui(
				"fleet.formation.slot_named", [place + 1, TextRef.ui("fleet.ship", ["船%d" % place])]
			)
		)
		assert_eq(label.text, expected, "%d 号舰写最终那条船" % (place + 1))
		var frame: FleetFormationBoard.SlotFrame = (
			board.slots()[place] as FleetFormationBoard.SlotFrame
		)
		assert_false(frame.glow, "没有“当前舰位”高亮")
	host.cancel()
	await wait_process_frames(1)


## 用户 11-21：长列表统一翻页铆扣（UI-15）。船多于 5 条时两栏都不出滚动条，上下铆扣在铆扣带里、不压任何行，
## 点了翻页。
func test_long_columns_use_rivets_not_scrollbars() -> void:
	for window: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		get_window().size = window
		UiScale.configure(1.0, 100, Vector2(window))
		await _long_columns(str(window))


func _long_columns(tag: String) -> void:
	var options: Array[MenuOption] = []
	var rows: Array[Dictionary] = []
	for slot: int in 8:
		var name: TextRef = TextRef.ui("fleet.ship", ["船%d" % slot])
		options.append(MenuOption.make(slot, name))
		rows.append({"ship_type": 1, "name": name})
	var spec: FleetPanelSpec = FleetPanelSpec.make_panel(
		&"city.sidebar.formation.ship", options, FleetPanelSpec.FORMATION, rows
	)
	spec.places = 8
	spec.title = FormationFlow.message(218, [1])
	var answers: Array[Choice] = []
	await _ask(spec, answers)
	await wait_process_frames(3)
	var board: FleetFormationBoard = _board()
	for name: String in ["WaitingScroll", "LineupScroll"]:
		var scroll: ScrollContainer = board.find_child(name, true, false) as ScrollContainer
		assert_not_null(scroll, name)
		assert_false(scroll.get_v_scroll_bar().visible, "%s %s 不出竖滚动条" % [tag, name])
		var rivets: RivetScroll = scroll.get_node("Rivets") as RivetScroll
		assert_true(rivets.down.visible, "%s %s 往后的铆扣在" % [tag, name])
		assert_true(rivets.up.disabled, "%s %s 首页上铆扣禁用" % [tag, name])
		var lines: Array[Control] = board.slots().duplicate()
		for card: Button in board.cards():
			lines.append(card)
		var area: Rect2 = scroll.get_global_rect()
		for line: Control in lines:
			var box: Rect2 = line.get_global_rect()
			var shown: Rect2 = box.intersection(area)
			if shown.size.y <= 0.0:
				continue
			# 可视区里的每张船卡、每个舰位框都完整（不被行区截掉上下沿）。
			assert_true(
				box.position.y >= area.position.y - 0.5 and box.end.y <= area.end.y + 0.5,
				"%s %s 完整在行区内：%s ⊄ %s" % [tag, line.name, box, area]
			)
			for hint: FacilityScrollHint in [rivets.up, rivets.down]:
				assert_false(
					hint.get_global_rect().intersects(shown), "%s 铆扣不压 %s" % [tag, line.name]
				)
		while rivets.can_on():
			assert_true(await RealInput.click_control(get_tree(), rivets.down))
			await wait_process_frames(2)
		assert_true(rivets.down.disabled, "%s %s 末页下铆扣禁用" % [tag, name])
		assert_true(rivets.can_back(), "%s %s 点铆扣翻过去了" % [tag, name])
	assert_eq(answers.size(), 0, "点铆扣不作答")
	host.cancel()
	await wait_process_frames(2)


# RC-420：按下船卡与松开之间来了界面倍率通知（倍率也变了），这次点击照样作答。
func test_rc420_card_click_survives_scale_announce() -> void:
	var answers: Array[Choice] = []
	await _ask(_panel(0), answers)
	await ScaleClick.press_through_announce(self, _board().cards()[2], 125)
	await wait_process_frames(1)
	assert_eq(answers.size(), 1, "按着时来的倍率通知不吞点击")
	if not answers.is_empty():
		assert_eq(answers[0].value, 2)
