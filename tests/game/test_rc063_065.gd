# 验收：无（RC-063 配给加减按钮、RC-064 酬金框初值、RC-065 月结日显示的缺陷回归）
extends HdReleaseTest


func test_ration_buttons_name_their_item() -> void:
	var state: GameState = GameState.new()
	state.party = PartyState.new()
	var spec: InfoPanelSpec = RationFlow.panel(state)
	assert_eq(spec.options.size(), 4)
	var items: Array[StringName] = []
	for option: MenuOption in spec.options:
		assert_eq(option.label.id, &"ui:rations.adjust", "按钮写明调哪一项")
		var item: TextRef = option.label.args[0]
		items.append(item.id)
	assert_eq(
		items,
		[
			RationFlow.WATER_LABEL,
			RationFlow.WATER_LABEL,
			RationFlow.FOOD_LABEL,
			RationFlow.FOOD_LABEL
		]
	)


func test_number_initial_is_taken_once_and_clamped() -> void:
	HdNumberInput.initial = 500
	assert_eq(HdNumberInput.take_initial(0, 2000), 500, "预填现薪")
	assert_eq(HdNumberInput.take_initial(0, 2000), 0, "用掉即清空，下次从下限起")
	HdNumberInput.initial = 5000
	assert_eq(HdNumberInput.take_initial(0, 2000), 2000, "夹在范围内")


func test_month_end_shows_first_of_next_month() -> void:
	var cal: Calendar = Calendar.new()
	cal.month = 4
	cal.day = 31
	assert_eq(GameDate.from_calendar(cal).day, 32, "原版月结期间日字节为当月天数")
	var shown: GameDate = GameDate.for_display(cal)
	assert_eq([shown.month, shown.day], [6, 1], "月结这一刻是下月 1 日零时，不回跳到月末日")
	cal.day = 21
	shown = GameDate.for_display(cal)
	assert_eq([shown.month, shown.day], [5, 22], "平日不变")


func test_december_settlement_shows_new_year() -> void:
	var cal: Calendar = Calendar.new()
	cal.year_offset = 21
	cal.month = 11
	cal.day = 31
	var shown: GameDate = GameDate.for_display(cal)
	assert_eq([shown.year, shown.month, shown.day], [1523, 1, 1])


func test_info_panel_buttons_skip_default_cancel_only() -> void:
	var plain: InfoPanelSpec = InfoPanelSpec.new()
	assert_eq(InfoWindow.buttons_of(plain).size(), 0, "可取消信息窗的默认取消由关闭页脚代替")
	var state: GameState = GameState.new()
	state.party = PartyState.new()
	assert_eq(InfoWindow.buttons_of(RationFlow.panel(state)).size(), 0, "加减按钮画在窗内的加减行里，不再列一排")
	plain.cancellable = false
	assert_eq(InfoWindow.buttons_of(plain).size(), 1, "不可取消时保留原选项")


func test_ration_panel_draws_minus_value_plus_rows() -> void:
	var state: GameState = GameState.new()
	state.party = PartyState.new()
	state.party.water_percent = 80
	var window: InfoWindow = InfoWindow.new()
	add_child_autofree(window)
	var labeler: Callable = func(ref: TextRef) -> String:
		return str(ref.args[0]) if not ref.args.is_empty() else String(ref.id)
	window.build_info(RationFlow.panel(state), labeler)
	var column: VBoxContainer = window.get_node_or_null(^"Steppers") as VBoxContainer
	assert_not_null(column, "配给画成加减行")
	if column == null:
		return
	assert_eq(column.get_child_count(), 2, "水一行、粮食一行")
	var answers: Array[int] = []
	window.answered.connect(func(choice: Choice) -> void: answers.append(choice.value))
	var plus: Button = column.find_child("plus_%d" % RationFlow.Key.WATER_UP, true, false)
	assert_not_null(plus)
	await RealInput.press(self, plus)
	assert_eq(answers, [RationFlow.Key.WATER_UP], "按钮回答原选项值")
