# 验收：无（航海日志窗口 A4 版式：摊开的日志本，local/ui-spec/A4-其余四项分镜.md 第 2 节，用户 2026-11-18 选 志-1 B）
# 规则仍是 VoyageLogFlow（只读）；HD 皮肤下由日志本接管表现：一摊 12 条、打开看到最近的、
# 末摊补满，日期写“1522 年 5 月 17 日”，翻摊在视图内做，返回 / Esc 退出；经典皮肤照旧用信息窗。
extends HdReleaseTest

var host: GameUi
var view: VoyageLogView
var original_size: Vector2i
var art: ArtResolver


func before_each() -> void:
	await super.before_each()
	GameInputActions.register()
	original_size = get_window().size
	get_window().size = Vector2i(1280, 720)
	UiScale.configure(1.0, 100, Vector2(1280, 720))
	art = HdMenuLayout.art
	HdMenuLayout.art = ArtResolver.new()
	host = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")
	view = host.voyage_log


func after_each() -> void:
	if host.active:
		host.release_for_quit()
	get_window().size = original_size
	HdMenuLayout.art = art
	await get_tree().process_frame
	await super.after_each()


func test_opens_on_latest_spread_and_fills_it() -> void:
	var answer: Array[Choice] = []
	_open(_spec(20), answer)
	await wait_process_frames(2)
	assert_true(view.visible, "HD 皮肤下由日志本接管")
	assert_false(host._panel.visible)
	assert_true(host.is_menu_ready())
	assert_eq(view._title.text, host.label(TextRef.ui("log.entry")))
	assert_eq(view.shown_range(), Vector2i(8, 20), "共 20 条：打开看到最近 12 条（第 9–20 条）")
	assert_eq(view._range.text, host.label(TextRef.ui("log.range", [9, 20, 20])))
	assert_eq(view._dates.size(), VoyageLogView.SPREAD, "左右两页各 6 条")
	assert_eq(view._dates[0].text, host.label(TextRef.ui("log.date_long", [1522, 6, 9])))
	assert_true(view._dates[0].text.contains("年"), "日期写成年月日")
	assert_eq(view._texts[0].text, host.label(TextRef.ui("common.confirm")))
	assert_true(view._next.visible, "没有后一摊时不隐藏")
	assert_true(view._next.disabled, "没有后一摊时压淡")
	assert_false(view._previous.disabled)
	assert_eq(get_viewport().gui_get_focus_owner(), view._back, "焦点停在返回")
	assert_true(answer.is_empty())


func test_short_log_leaves_blank_rows_and_disables_both_turns() -> void:
	var answer: Array[Choice] = []
	_open(_spec(8), answer)
	await wait_process_frames(2)
	assert_eq(view.shown_range(), Vector2i(0, 8))
	assert_eq(view._range.text, host.label(TextRef.ui("log.range", [1, 8, 8])))
	for index: int in 8:
		assert_false(view._dates[index].text.is_empty(), "第 %d 条日期" % index)
	for index: int in range(8, VoyageLogView.SPREAD):
		assert_true(view._dates[index].text.is_empty(), "不足的行只留行线")
		assert_null(view._icons[index].texture)
	assert_true(view._previous.disabled)
	assert_true(view._next.disabled)


func test_unlisted_kind_prints_date_only() -> void:
	var answer: Array[Choice] = []
	var spec: VoyageLogSpec = _spec(3)
	spec.entries[1]["kind"] = 5
	spec.entries[1]["value"] = ""
	_open(spec, answer)
	await wait_process_frames(2)
	assert_false(view._dates[1].text.is_empty())
	assert_true(view._texts[1].text.is_empty(), "原版只印日期")
	assert_null(view._icons[1].texture, "未列出的类别不放图标")
	assert_not_null(view._icons[0].texture, "已列出的类别有图标位（出图前是透明占位）")


func test_turning_stays_in_view_and_overlaps_first_spread() -> void:
	var answer: Array[Choice] = []
	_open(_spec(30), answer)
	await wait_process_frames(2)
	assert_eq(view.shown_range(), Vector2i(18, 30))
	_press(&"app_right")
	assert_eq(view.shown_range(), Vector2i(18, 30), "末摊再往后不动")
	_press(&"app_left")
	assert_eq(view.shown_range(), Vector2i(6, 18))
	_press(&"app_page_up")
	assert_eq(view.shown_range(), Vector2i(0, 12), "第一摊从头起，与后一摊有重叠")
	assert_true(view._previous.disabled)
	assert_false(view._next.disabled)
	await RealInput.press(self, view._next)
	assert_eq(view.shown_range(), Vector2i(12, 24))
	var wheel: InputEventMouseButton = InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	assert_true(view.handle_input(wheel), "滚轮向下翻后一摊")
	assert_eq(view.shown_range(), Vector2i(18, 30))
	assert_true(answer.is_empty(), "翻摊不向流程作答")


func test_back_and_cancel_answer_cancelled() -> void:
	var answer: Array[Choice] = []
	_open(_spec(14), answer)
	await wait_process_frames(2)
	await RealInput.press(self, view._back)
	await wait_process_frames(1)
	assert_true(answer[0].cancelled, "返回与 Esc 相同")
	assert_false(view.visible)
	var esc: Array[Choice] = []
	_open(_spec(14), esc)
	await wait_process_frames(2)
	_press(&"app_cancel")
	await wait_process_frames(1)
	assert_true(esc[0].cancelled)


func test_focus_moves_only_between_enabled_buttons() -> void:
	var answer: Array[Choice] = []
	_open(_spec(20), answer)
	await wait_process_frames(2)
	_press(&"app_up")
	assert_eq(get_viewport().gui_get_focus_owner(), view._previous, "跳过压淡的后页")
	_press(&"app_up")
	assert_eq(get_viewport().gui_get_focus_owner(), view._back)
	_press(&"app_down")
	_press(&"app_confirm")
	assert_eq(view.shown_range(), Vector2i(0, 12), "确认按下焦点所在的前页")


func test_layout_fits_windows_without_white_text() -> void:
	var answer: Array[Choice] = []
	var spec: VoyageLogSpec = _spec(24)
	# 最长的购买句：商品名 4 字、单价 4 位、数量 3 位，两行内放得下。
	# 原版句子在内容数据里（这里只载界面文案），直接给排好的成句；千分位由 TextService 的金额规则加。
	spec.entries[23]["value"] = "购买杜松子酒，单价为金币 2,480 枚，购入量为 350。"
	_open(spec, answer)
	await wait_process_frames(2)
	for size: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(1280, 800)]:
		get_window().size = size
		UiScale.configure(1.0, 100, Vector2(size))
		view._relayout()
		await wait_process_frames(2)
		var screen: Rect2 = Rect2(Vector2.ZERO, Vector2(size))
		var cover: Rect2 = (view._root.get_node("Cover") as Control).get_global_rect()
		assert_true(screen.encloses(cover), "%s 日志本在窗口内" % size)
		for control: Control in [view._previous, view._next]:
			assert_true(
				cover.encloses(control.get_global_rect()),
				"%s 翻页钮在书页内：%s 不在 %s" % [size, control.get_global_rect(), cover]
			)
			assert_gte(control.size.y, 44.0, "触点不低于 44")
		assert_true(screen.encloses(view._back.get_global_rect()), "%s 返回钮在窗口内" % size)
		assert_gte(view._back.size.y, 44.0)
		assert_lt(
			view._texts[5].get_global_rect().end.y,
			view._previous.get_global_rect().position.y + 1.0,
			"%s 第 6 条在翻页钮之上" % size
		)
		for label: Label in view._dates + view._texts + [view._range, view._title]:
			assert_lt(label.get_theme_color(&"font_color").get_luminance(), 0.6, "纸上不用白字")
			assert_gte(label.get_theme_font_size(&"font_size"), 16, "%s 字号不低于 16" % size)
		var longest: Label = view._texts[11]
		assert_lte(longest.get_line_count(), 2, "%s 最长的购买句两行内放得下" % size)


## 换行的记事把这一条撑高、下一条日期顺延（主导 2026-11-19）：长句（带长港名、长国名的海战句）
## 与短句混排、整页都是两行长句，两档尺寸下都不重叠、不出书页、不压翻页钮。
func test_long_entries_wrap_and_push_next_date_down() -> void:
	var long_text: String = "我舰队和神圣罗马帝国皇家护航舰队战斗，但由于天黑与风暴而未分胜负，" + "双方各自撤回圣乔治·达·米纳港。"
	var short_text: String = "发现里斯本港。"
	for mixed: bool in [true, false]:
		var spec: VoyageLogSpec = _spec(12)
		for index: int in 12:
			var long: bool = not mixed or index % 3 == 1
			spec.entries[index]["value"] = long_text if long else short_text
		var answer: Array[Choice] = []
		_open(spec, answer)
		await wait_process_frames(2)
		for size: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
			get_window().size = size
			UiScale.configure(1.0, 100, Vector2(size))
			view._relayout()
			await wait_process_frames(2)
			var floor_y: float = view._previous.get_global_rect().position.y + 1.0
			for page: int in 2:
				for row: int in VoyageLogView.ROWS:
					var at: int = page * VoyageLogView.ROWS + row
					var text: Label = view._texts[at]
					var tag: String = "%s %s 第 %d 条" % [size, "混排" if mixed else "全长句", at + 1]
					if text.text == long_text:
						assert_eq(text.get_line_count(), 2, tag + " 长句换成两行")
						assert_eq(text.get_visible_line_count(), 2, tag + " 两行都显示出来")
						assert_gte(text.size.y, text.get_line_height() * 2.0, tag + " 记事框撑到两行高")
					assert_lte(
						view._dates[at].get_global_rect().end.y,
						text.get_global_rect().position.y + 1.0,
						tag + " 日期在记事之上"
					)
					assert_lt(text.get_global_rect().end.y, floor_y, tag + " 在翻页钮之上")
					if row + 1 < VoyageLogView.ROWS:
						assert_lte(
							text.get_global_rect().end.y,
							view._dates[at + 1].get_global_rect().position.y + 1.0,
							tag + " 不压下一条日期"
						)
		host.cancel()
		await wait_process_frames(2)


## 经规则层 VoyageLogFlow 与 GameInteraction 正常打开：全部条目随 spec 下发，日志本停在最近一摊。
func test_flow_hands_all_entries_and_opens_on_latest() -> void:
	var box: GameTextBox = GameTextBox.new()
	add_child_autofree(box)
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	state.world.current_port_id = -1
	var events: EventBus = EventBus.new()
	var ctx: FlowContext = FlowContext.new(
		state, data, GameInteraction.new(host, box), events, Services.for_state(state, data, events)
	)
	var world: WorldService = ctx.services.world
	for index: int in 13:
		state.calendar.day = index % 31
		world.append_voyage_log(VoyageLogRules.KIND_PORT_FOUND, index)
	var done: Array[bool] = []
	var task: Callable = func() -> void:
		var result: FlowResult = await VoyageLogFlow.run(ctx, TextRef.ui("log.entry"))
		done.append(result != null)
	task.call()
	await wait_process_frames(2)
	assert_true(view.visible)
	assert_eq(view.shown_range(), Vector2i(1, 13), "13 条：停在最近 12 条")
	assert_true(view._next.disabled)
	assert_false(view._previous.disabled)
	_press(&"app_left")
	await wait_process_frames(2)
	assert_eq(view.shown_range(), Vector2i(0, 12))
	assert_eq(done, [] as Array[bool], "翻摊不退出日志")
	await RealInput.press(self, view._back)
	await wait_process_frames(2)
	assert_eq(done, [true], "返回退出日志")


func _spec(count: int) -> VoyageLogSpec:
	var spec: VoyageLogSpec = VoyageLogSpec.new()
	spec.id = VoyageLogView.MENU
	spec.title = TextRef.ui("log.entry")
	for index: int in count:
		spec.entries.append(
			{
				"date": Vector3i(1522, 6, index + 1),
				"value": TextRef.ui("common.confirm"),
				"kind": VoyageLogRules.KIND_ARRIVAL
			}
		)
	return spec


func _open(spec: VoyageLogSpec, sink: Array[Choice]) -> void:
	var task: Callable = func() -> void:
		var choice: Choice = await host.choose(spec)
		sink.append(choice)
	task.call()


func _press(action: StringName) -> void:
	var event: InputEventAction = InputEventAction.new()
	event.action = action
	event.pressed = true
	host._unhandled_input(event)


# RC-420：按下“返回”与松开之间来了界面倍率通知（倍率也变了），这次点击照样交回取消。
func test_rc420_back_click_survives_scale_announce() -> void:
	var answer: Array[Choice] = []
	_open(_spec(14), answer)
	await wait_process_frames(2)
	await ScaleClick.press_through_announce(self, view._back, 125)
	await wait_process_frames(1)
	assert_eq(answer.size(), 1, "按着时来的倍率通知不吞点击")
	if not answer.is_empty():
		assert_true(answer[0].cancelled)
