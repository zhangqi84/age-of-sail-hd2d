# 验收：无（A3 ③ 名单＋详情卡 HdPickList，定稿帧 05、06、13，界面新增）
extends GutTest

var host: GameUi
var art: ArtResolver
var window_size: Vector2i
var filled: Array[int] = []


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
	filled.clear()
	HdPickList.register(&"test", _fill)


func after_each() -> void:
	HdPickList.unregister(&"test")
	if host.active:
		host.release_for_quit()
	HdMenuLayout.art = art
	get_window().size = window_size
	await get_tree().process_frame


func _fill(card: HdPickCard, option: MenuOption, _ui: GameUi) -> void:
	filled.append(option.value)
	card.heading("船 %d" % option.value, null, &"picture")
	card.pairs([["耐久", "32/50"]])


func _last() -> int:
	return filled[filled.size() - 1] if not filled.is_empty() else -1


func _spec(with_actions: bool = false) -> PickListSpec:
	var entries: Array[MenuOption] = [
		MenuOption.make(11, TextRef.ui("common.yes")),
		MenuOption.make(22, TextRef.ui("common.no")),
		MenuOption.make(33, TextRef.ui("common.cancel"), false),
	]
	var spec: PickListSpec = PickListSpec.make_pick(&"test.pick", entries, &"test")
	spec.rows = [
		{"sub": TextRef.ui("common.yes"), "value": "1,600 金币", "bar": Vector2i(32, 50)},
		{"value": "完好"},
		{"tag": TextRef.ui("common.no")},
	]
	if with_actions:
		spec.actions = [
			MenuOption.make(1, TextRef.ui("common.yes")),
			MenuOption.make(2, TextRef.ui("common.no"))
		]
	return spec


func _open(spec: PickListSpec, answer: Array) -> HdPickList:
	var ui: GameUi = host
	var ask: Callable = func() -> void: answer.append(await ui.choose(spec))
	ask.call()
	await wait_process_frames(3)
	return A3Screens.of(ui).pick_list


func _key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var key: InputEventKey = InputEventKey.new()
		key.keycode = code
		key.physical_keycode = code
		key.pressed = pressed
		Input.parse_input_event(key)
		await wait_process_frames(2)


func test_rows_card_and_first_focus() -> void:
	var answer: Array = []
	var view: HdPickList = await _open(_spec(), answer)
	assert_true(view.visible)
	assert_eq(view.rows().size(), 3)
	assert_eq(view.current(), 0, "落在第一个可选行")
	assert_eq(_last(), 11, "右卡按焦点行填")
	var first: Node = view.rows()[0]
	assert_not_null(first.find_child("Sub", true, false), "次行小字")
	assert_not_null(first.find_child("Bar", true, false), "行内进度条")
	assert_not_null(view.rows()[2].find_child("Tag", true, false), "名下纸签")
	assert_eq(host._kind, &"pick")


func test_down_key_switches_card_and_enter_picks_row() -> void:
	var answer: Array = []
	var view: HdPickList = await _open(_spec(), answer)
	await _key(KEY_DOWN)
	assert_eq(view.current(), 1)
	assert_eq(_last(), 22, "换行即换卡")
	await _key(KEY_ENTER)
	assert_eq(answer.size(), 1)
	var choice: Choice = answer[0]
	assert_eq(choice.value, 22)
	assert_eq(PickListSpec.action_of(choice), -1, "直接选行没有动作钮")


func test_disabled_row_shows_card_but_cannot_be_picked() -> void:
	var answer: Array = []
	var view: HdPickList = await _open(_spec(true), answer)
	await _key(KEY_DOWN)
	await _key(KEY_DOWN)
	assert_eq(view.current(), 2)
	assert_eq(_last(), 33, "灰行也能看卡")
	for button: Button in view.action_buttons():
		assert_true(button.disabled, "灰行的动作钮禁用")
	await _key(KEY_ENTER)
	assert_eq(answer.size(), 0, "灰行不能选")


func test_right_key_reaches_card_actions() -> void:
	var answer: Array = []
	var view: HdPickList = await _open(_spec(true), answer)
	assert_eq(view.action_buttons().size(), 2)
	await _key(KEY_RIGHT)
	assert_eq(get_viewport().gui_get_focus_owner(), view.action_buttons()[0], "→ 到卡内第一个钮")
	await _key(KEY_ENTER)
	var choice: Choice = answer[0]
	assert_eq(choice.value, 11)
	assert_eq(PickListSpec.action_of(choice), 1)


func _click(target: Control) -> void:
	var point: Vector2 = target.get_global_rect().get_center()
	for pressed: bool in [true, false]:
		var click: InputEventMouseButton = InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		click.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		click.position = point
		click.global_position = point
		get_viewport().push_input(click)
		await get_tree().process_frame
	await wait_process_frames(2)


func test_mouse_click_switches_then_second_click_picks() -> void:
	var answer: Array = []
	var view: HdPickList = await _open(_spec(), answer)
	await _click(view.rows()[1])
	assert_eq(view.current(), 1, "点下就切卡（RC-239）")
	assert_eq(_last(), 22)
	assert_eq(answer.size(), 0, "第一次点只切卡")
	await _click(view.rows()[1])
	assert_eq(answer.size(), 1, "再点同一行选它")
	var choice: Choice = answer[0]
	assert_eq(choice.value, 22)


func test_mouse_click_on_card_action() -> void:
	var answer: Array = []
	var view: HdPickList = await _open(_spec(true), answer)
	await _click(view.action_buttons()[1])
	var choice: Choice = answer[0]
	assert_eq(choice.value, 11)
	assert_eq(PickListSpec.action_of(choice), 2)


func test_cancel_is_cancelled() -> void:
	var answer: Array = []
	await _open(_spec(), answer)
	await _key(KEY_ESCAPE)
	var choice: Choice = answer[0]
	assert_true(choice.cancelled)
	assert_eq(PickListSpec.action_of(choice), -1)


func test_card_sits_right_of_the_list() -> void:
	var answer: Array = []
	var view: HdPickList = await _open(_spec(), answer)
	await wait_process_frames(2)
	var list: Rect2 = view._panel.get_global_rect()
	var card: Rect2 = view.card().get_global_rect()
	assert_gt(card.position.x, list.end.x, "卡在名单右侧")
	assert_almost_eq(card.position.y, list.position.y, 1.0, "顶边对齐")


## 主导 11-15 评审：当前行整行金底（select.bar），焦点到卡内动作钮时变淡。
func test_current_row_has_gold_bar_and_dims_on_card() -> void:
	var answer: Array = []
	var view: HdPickList = await _open(_spec(true), answer)
	var row: Button = view.rows()[0]
	var style: StyleBoxTexture = row.get_theme_stylebox(&"normal") as StyleBoxTexture
	assert_not_null(style, "当前行整行金底")
	assert_true(view.rows()[1].get_theme_stylebox(&"normal") is StyleBoxEmpty, "其余行无底")
	await _key(KEY_RIGHT)
	var dim: StyleBoxTexture = row.get_theme_stylebox(&"normal") as StyleBoxTexture
	assert_lt(dim.modulate_color.a, 1.0, "焦点在动作钮时金底略淡")


func test_hints_use_list_words_and_buttons_item() -> void:
	var spec: PickListSpec = _spec(true)
	spec.hint_move = TextRef.ui("common.yes")
	spec.hint_pick = TextRef.ui("common.no")
	var answer: Array = []
	await _open(spec, answer)
	var sets: Dictionary = FacilityChrome.hints(host)
	var words: Array[String] = []
	for item: Variant in sets.get(&"keyboard", []):
		var row: Array = item
		words.append(str(row[2]))
	assert_has(words, host.label(TextRef.ui("common.yes")), "换行动作名")
	assert_has(words, host.label(TextRef.ui("common.no")), "选行动作名")
	assert_has(words, host.label(TextRef.ui("hud.hint.buttons")), "有动作钮时加“←→ 按钮”")


func test_hints_fall_back_without_words_or_actions() -> void:
	var answer: Array = []
	await _open(_spec(), answer)
	var sets: Dictionary = FacilityChrome.hints(host)
	var words: Array[String] = []
	for item: Variant in sets.get(&"keyboard", []):
		var row: Array = item
		words.append(str(row[2]))
	assert_has(words, host.label(TextRef.ui("hud.hint.select")))
	assert_does_not_have(words, host.label(TextRef.ui("hud.hint.buttons")), "没动作钮不写")


func test_framed_portrait_and_paper() -> void:
	var holder: Control = autofree(HdPickCard.framed(HdMenuLayout.art, null, Vector2(64, 64)))
	assert_not_null(holder.get_node_or_null(^"Picture"))
	assert_not_null(holder.get_node_or_null(^"Frame"), "方形木框叠在头像上")
	var card: HdPickCard = autofree(HdPickCard.new())
	card.dress(HdMenuLayout.art, 1.0)
	var paper: StyleBox = card.get_theme_stylebox(&"panel")
	card.paper("commission.card")
	assert_ne(card.get_theme_stylebox(&"panel"), paper, "换成撕边信纸底")
	card.clear()
	var back: StyleBoxTexture = card.get_theme_stylebox(&"panel") as StyleBoxTexture
	assert_ne(back.texture, UiSkinHd.texture(HdMenuLayout.art, "commission.card"), "换卡时回到羊皮纸")


## RC-239：focus_value 预选那一行，右卡同步。
func test_focus_value_preselects_row() -> void:
	var spec: PickListSpec = _spec()
	spec.focus_value = 22
	var view: HdPickList = await _open(spec, [])
	assert_eq(view.current(), 1, "停在行值 22")
	assert_eq(_last(), 22, "右卡是这一行")


## RC-239：hold_after_pick 时选后名单与卡留着、不接焦点和鼠标；下一个菜单打开时收起。
func test_hold_after_pick_lingers_until_next_menu() -> void:
	var spec: PickListSpec = _spec()
	spec.hold_after_pick = true
	var answer: Array = []
	var view: HdPickList = await _open(spec, answer)
	await _key(KEY_DOWN)
	await _key(KEY_ENTER)
	assert_eq(answer.size(), 1)
	assert_true(view.visible, "选后名单留着")
	assert_eq(_last(), 22, "右卡仍是所选的船")
	assert_null(get_viewport().gui_get_focus_owner(), "不留焦点，提示的确认键不被行按钮吃掉")
	for row: Button in view.rows():
		assert_eq(row.mouse_filter, Control.MOUSE_FILTER_IGNORE, "只看不能点")
		assert_eq(
			row.get_theme_stylebox(&"hover"), row.get_theme_stylebox(&"normal"), "冻结态抑制未选中行悬停预览"
		)
	var plain: PickListSpec = _spec()
	view = await _open(plain, [])
	assert_eq(view.current(), 0, "下一个菜单重新打开，正常落第一行")
	assert_eq(view.rows()[0].mouse_filter, Control.MOUSE_FILTER_STOP, "重建的行可点")
	await _key(KEY_ENTER)
	assert_false(view.visible, "没要求留着的名单作答即收起")


# RC-420：按下卡上动作钮与松开之间来了界面倍率通知（倍率也变了），这次点击照样作答。
func test_rc420_card_action_click_survives_scale_announce() -> void:
	var answer: Array = []
	var view: HdPickList = await _open(_spec(true), answer)
	await ScaleClick.press_through_announce(self, view.action_buttons()[1], 125)
	await wait_process_frames(2)
	assert_eq(answer.size(), 1, "按着时来的倍率通知不吞点击")
	if not answer.is_empty():
		var choice: Choice = answer[0]
		assert_eq(PickListSpec.action_of(choice), 2)


func test_hover_does_not_switch_pick_and_click_locks_card() -> void:
	var answer: Array = []
	var view: HdPickList = await _open(_spec(), answer)
	assert_eq(view.current(), 0)
	var row1: Button = view.rows()[1]
	assert_ne(
		row1.get_theme_stylebox(&"hover"), row1.get_theme_stylebox(&"normal"), "未选中可选行具有独立悬停反馈样式"
	)
	await RealInput.move(get_tree(), get_viewport(), row1.get_global_rect().get_center())
	assert_eq(view.current(), 0, "悬停名单另一行不切走右侧详情卡")
	assert_eq(_last(), 11)
	assert_true(answer.is_empty())
	await _click(row1)
	assert_eq(view.current(), 1, "首次点击锁定新行并切换详情卡")
	assert_eq(_last(), 22)
	assert_true(answer.is_empty())
	# 鼠标划过其他行去点右侧卡片按钮时不得切走已锁定人物／船只。
	await RealInput.move(get_tree(), get_viewport(), view.rows()[0].get_global_rect().get_center())
	assert_eq(view.current(), 1, "划过其他行仍保持点击锁定")
	assert_eq(_last(), 22)
	await _click(row1)
	assert_eq(answer.size(), 1)
