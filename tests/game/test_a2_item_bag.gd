# 验收：无（A2 城市 14 定稿帧；主导 2026-11-11 转达用户批准还原计划）
# 港内随身物：羊皮纸面板上实物小卡三列，右栏大卡与名称；选中后右栏有说明和动作钮，返回是取消。
# 海上按库存槽位逐行显示，点选后保留大图和动作。
extends HdReleaseTest

var host: GameUi
var saved: Array = []


func before_each() -> void:
	screen = Vector2i(1920, 1080)
	await super.before_each()
	saved = [
		HdMenuLayout.art, HdMenuLayout.anchor, HdMenuLayout.bottom_align, HdMenuLayout.hide_back
	]
	HdMenuLayout.art = ArtResolver.new()
	HdMenuLayout.anchor = Rect2(1200, 128, 360, 800)
	HdMenuLayout.bottom_align = true
	host = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")


func after_each() -> void:
	if host.active:
		host.release_for_quit()
	HdMenuLayout.art = saved[0]
	HdMenuLayout.anchor = saved[1]
	HdMenuLayout.bottom_align = saved[2]
	HdMenuLayout.hide_back = saved[3]
	await super.after_each()


func _pick() -> ItemMenuSpec:
	var spec: ItemMenuSpec = ItemMenuSpec.new()
	spec.id = &"item.pick"
	spec.title = TextRef.ui("item.inventory")
	spec.empty_text = TextRef.ui("item.none")
	for slot: int in 2:
		spec.options.append(MenuOption.make(slot, TextRef.ui("common.yes")))
		spec.cells.append(
			[TextRef.ui("common.yes"), TextRef.ui("common.no"), TextRef.ui("item.empty")]
		)
		spec.row_metadata.append({"item_id": slot, "slot": slot, "image_selector": 0})
	return spec


func _action() -> ItemMenuSpec:
	var spec: ItemMenuSpec = ItemMenuSpec.new()
	spec.id = &"item.action"
	spec.options = [
		MenuOption.make(0, TextRef.ui("common.yes")), MenuOption.make(1, TextRef.ui("common.no"))
	]
	spec.title = TextRef.ui("common.yes")
	spec.fields = [
		{
			"label": TextRef.ui("item.description"),
			"value": TextRef.ui("item.description_unverified")
		}
	]
	return spec


func test_port_items_show_cards_and_answer_slot() -> void:
	var answers: Array[Choice] = []
	var task: Callable = func() -> void: answers.append(await host.choose(_pick()))
	task.call()
	await wait_process_frames(3)
	assert_true(host.item_bag.visible, "港内随身物用卡片面板")
	assert_false(host._panel.visible, "通用列表收起")
	assert_true(host.item_bag.owns_hints())
	var footer: Label = host.item_bag.find_child("Footer", true, false) as Label
	host.device_changed.emit(&"keyboard")
	assert_true(footer.text.contains("Enter") and footer.text.contains("Esc"))
	host.device_changed.emit(&"controller")
	assert_true(footer.text.contains("A") and footer.text.contains("B"))
	host.device_changed.emit(&"mouse")
	assert_true(footer.text.contains(host.label(TextRef.ui("hud.hint.left_click"))))
	assert_eq(host.item_bag._cards.size(), 2)
	var paper: Control = host.item_bag.get_node(^"Paper") as Control
	assert_lte(paper.get_global_rect().end.x, 1576.0, "在命令列左侧")
	assert_almost_eq(paper.get_global_rect().end.y, 928.0, 2.0, "底边对齐命令列")
	await RealInput.press(self, host.item_bag._cards[1])
	await wait_process_frames(1)
	assert_eq(answers.size(), 1)
	assert_eq(answers[0].value, 1, "选卡回答槽位")


func test_action_step_shows_buttons_and_back_cancels() -> void:
	var first: Callable = func() -> void: await host.choose(_pick())
	first.call()
	await wait_process_frames(2)
	await RealInput.press(self, host.item_bag._cards[0])
	await wait_process_frames(1)
	var answers: Array[Choice] = []
	var second: Callable = func() -> void: answers.append(await host.choose(_action()))
	second.call()
	await wait_process_frames(3)
	assert_true(host.item_bag.visible)
	assert_not_null(host.item_bag.find_child("Action_1", true, false), "使用钮")
	assert_false(host.item_bag._body.text.is_empty(), "右栏写说明")
	assert_false(host.item_bag._cards[1].disabled, "动作步骤允许用鼠标直接改选道具")
	# 主导 11-12：不放深色“返回”钮，返回靠取消键／右键，底边写操作说明。
	assert_null(host.item_bag.find_child("Back", true, false), "不放返回钮")
	assert_not_null(host.item_bag.find_child("Footer", true, false), "底边说明")
	var cancel: InputEventAction = InputEventAction.new()
	cancel.action = &"ui_cancel"
	cancel.pressed = true
	host.item_bag.handle_input(cancel)
	await wait_process_frames(1)
	assert_eq(answers.size(), 1)
	assert_true(answers[0].cancelled, "返回是取消")


## A2 城市 14：必被拒的动作灰掉，钮下写原因（hint，即规则层那条拒绝文本），整行落在面板内。
func test_disabled_action_writes_reason() -> void:
	var first: Callable = func() -> void: await host.choose(_pick())
	first.call()
	await wait_process_frames(2)
	await RealInput.press(self, host.item_bag._cards[0])
	await wait_process_frames(1)
	var spec: ItemMenuSpec = _action()
	# 测试环境不带原版文本库，拿一条界面键代替规则层那条拒绝文本（同源由 test_a2_item_action_precheck 守）。
	var refusal: TextRef = TextRef.ui("information.harbor_map_unavailable")
	spec.options[0].enabled = false
	spec.options[0].hint.assign([refusal])
	# 说明取最长的一条道具说明（折成多行），原因仍要落在纸面内。
	spec.fields[0]["value"] = TextRef.ui("item.desc.original:item:24")
	var second: Callable = func() -> void: await host.choose(spec)
	second.call()
	await wait_process_frames(3)
	var use: Button = host.item_bag.find_child("Action_0", true, false) as Button
	assert_true(use != null and use.disabled, "装备钮灰掉")
	var why: Label = host.item_bag.find_child("DisabledReason", true, false) as Label
	assert_not_null(why, "灰钮下写原因")
	if why != null:
		assert_eq(why.text, host.label(refusal))
		var paper: Control = host.item_bag.get_node(^"Paper") as Control
		assert_true(paper.get_global_rect().encloses(why.get_global_rect()), "原因在面板内")
		assert_false(TextFit.overflows(why), "原因不溢出")
		var actions: Control = host.item_bag.find_child("Actions", true, false) as Control
		assert_lte(actions.get_global_rect().end.y, why.get_global_rect().position.y + 0.5, "紧跟在钮下")
		var footer: Control = host.item_bag.find_child("Footer", true, false) as Control
		var spare: float = footer.get_global_rect().position.y - why.get_global_rect().end.y
		assert_gte(spare, why.get_line_height() - 0.5, "与底边说明隔一行距")


## A2 城市 14：鼠标悬停的卡片上移 LIFT 并垫投影，只改绘制、不动布局；移开复原。
func test_hovered_card_lifts_without_layout_change() -> void:
	var task: Callable = func() -> void: await host.choose(_pick())
	task.call()
	await wait_process_frames(3)
	var card: Button = host.item_bag._cards[1]
	var resting: Rect2 = card.get_global_rect()
	await RealInput.move(get_tree(), get_viewport(), resting.get_center())
	assert_true(card.is_hovered(), "指针在卡上")
	assert_true(card.has_focus(), "上移的卡也是确认目标")
	assert_eq(card.get_global_rect(), resting, "不动布局")
	var lifted: StyleBoxTexture = card.get_theme_stylebox(&"hover") as StyleBoxTexture
	var k: float = UiScale.factor / 1.5
	if lifted != null:
		assert_almost_eq(lifted.expand_margin_top, ItemBagView.LIFT * k, 0.01, "底框上移")
		assert_almost_eq(lifted.expand_margin_bottom, -ItemBagView.LIFT * k, 0.01)
	var normal: StyleBox = card.get_theme_stylebox(&"focus")
	assert_almost_eq(
		card.get_theme_stylebox(&"hover").content_margin_top,
		normal.content_margin_top - ItemBagView.LIFT * k,
		0.01,
		"图标随底框上移"
	)
	await RealInput.move(get_tree(), get_viewport(), Vector2(4, 4))
	assert_false(card.is_hovered())


func _sea() -> HdLedgerView:
	HdMenuLayout.bottom_align = false
	HdMenuLayout.hide_back = true
	return A3Screens.of(host).ledger


func _pad(button: JoyButton) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventJoypadButton = InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = pressed
		Input.parse_input_event(event)
		await wait_process_frames(2)


func test_sea_items_keep_distinct_slots_and_explain_disabled_action() -> void:
	await use_size(Vector2i(1280, 720))
	var view: HdLedgerView = _sea()
	var answers: Array[Choice] = []
	host.answered.connect(func(reply: Choice) -> void: answers.append(reply))
	var menu: ItemMenuSpec = _pick()
	menu.options[1].value = 17
	menu.row_metadata[1] = {
		"item_id": 0, "slot": 17, "image_selector": 0, "desc_key": "common.back"
	}
	host.choose(menu)
	await wait_process_frames(3)
	assert_true(view.visible)
	assert_false(host.item_bag.visible)
	assert_false(host._panel.visible)
	assert_eq(view.rows().size(), 2)
	await RealInput.press(self, view.rows()[1])
	assert_eq(answers[0].value, 17)
	var actions: ItemMenuSpec = _action()
	actions.options[0].enabled = false
	actions.options[0].hint.assign([TextRef.ui("information.harbor_map_unavailable")])
	host.choose(actions)
	await wait_process_frames(3)
	UiScale.configure(1.0, 150, Vector2(screen))
	UiScale.announce()
	await wait_process_frames(3)
	var big: TextureRect = view.find_child("BigCard", true, false) as TextureRect
	assert_not_null(big.texture)
	assert_true(view.rows()[0].disabled)
	assert_lt(view.rows()[1].global_position.x, view.rows()[0].global_position.x)
	assert_eq(view.current(), 1)
	var text: Label = view.find_child("Description", true, false) as Label
	assert_string_contains(text.text, host.label(TextRef.ui("common.back")))
	var reason: Label = view.find_child("DisabledReason", true, false) as Label
	assert_eq(reason.text, host.label(actions.options[0].hint[0]))
	var body: Control = view.find_child("LedgerPaper", true, false) as Control
	assert_true(body.get_global_rect().encloses(reason.get_global_rect()))
	assert_true(body.get_global_rect().encloses(view.rows()[1].get_global_rect()))
	await _pad(JOY_BUTTON_A)
	assert_eq(answers[1].value, 1)
	host.choose(menu)
	await wait_process_frames(3)
	assert_eq(view.current(), 1)
	await RealInput.press(self, view.back_button())
	assert_true(answers[2].cancelled)


func test_sea_empty_inventory_and_unavailable_actions_can_be_closed() -> void:
	var view: HdLedgerView = _sea()
	var answers: Array[Choice] = []
	host.answered.connect(func(reply: Choice) -> void: answers.append(reply))
	var empty: ItemMenuSpec = _pick()
	empty.options.clear()
	host.choose(empty)
	await wait_process_frames(3)
	assert_true(view.visible)
	assert_true(view.rows().is_empty())
	var words: Array[String] = []
	for node: Node in view.find_children("*", "Label", true, false):
		words.append((node as Label).text)
	assert_has(words, host.label(empty.empty_text))
	await _pad(JOY_BUTTON_B)
	assert_true(answers[0].cancelled)
	host.choose(_pick())
	await wait_process_frames(3)
	await _pad(JOY_BUTTON_DPAD_DOWN)
	await _pad(JOY_BUTTON_A)
	assert_eq(answers[1].value, 1)
	var actions: ItemMenuSpec = _action()
	for option: MenuOption in actions.options:
		option.enabled = false
	host.choose(actions)
	await wait_process_frames(3)
	assert_eq(view.current(), -1)
	await _pad(JOY_BUTTON_A)
	assert_true(answers[2].cancelled)


# 主导 11-12：同种道具合并成一张卡写“×N”，点卡回答该组第一个槽（纯显示合并）。
func test_same_items_merge_into_one_card() -> void:
	var spec: ItemMenuSpec = _pick()
	spec.options.append(MenuOption.make(5, TextRef.ui("common.yes")))
	spec.cells.append([TextRef.ui("common.yes"), TextRef.ui("common.no"), TextRef.ui("item.empty")])
	spec.row_metadata.append({"item_id": 0, "slot": 5, "image_selector": 0})
	var answers: Array[Choice] = []
	var task: Callable = func() -> void: answers.append(await host.choose(spec))
	task.call()
	await wait_process_frames(3)
	assert_eq(host.item_bag._cards.size(), 2, "三槽两种道具合成两张卡")
	assert_string_ends_with(host.item_bag._caption(0), "×2")
	await RealInput.press(self, host.item_bag._cards[0])
	await wait_process_frames(1)
	assert_eq(answers[0].value, 0, "回答该组第一个槽")


# 主导 11-12：挑卡时右栏就写道具说明——现代改写键优先，没有就用原版 ITEM.MES 描述。
func test_pick_step_writes_description() -> void:
	var view: ItemBagView = host.item_bag
	assert_eq(view._description({}), "", "没有说明时留空")
	var original: String = view._description(
		{"desc_key": "item.desc.none", "desc": TextRef.ui("common.yes")}
	)
	assert_eq(original, host.label(TextRef.ui("common.yes")), "无改写键时用原版描述")
	var modern: String = view._description(
		{"desc_key": "common.back", "desc": TextRef.ui("common.yes")}
	)
	assert_eq(modern, host.label(TextRef.ui("common.back")), "改写键优先")


# A3 酒-12（分镜 4.7，主导 11-19 定 A）：送礼也用实物小卡＋右侧大卡；只挑卡、不进动作步骤，
# 点卡直接作答，返回靠取消键；不放裸字钮，底边说明收进面板留白；卷轴标题签在面板中线。
func test_pub_gift_uses_cards_and_answers_on_click() -> void:
	var spec: ItemMenuSpec = _pick()
	spec.id = PubWaitressFlow.GIFT_MENU
	var answers: Array[Choice] = []
	var task: Callable = func() -> void: answers.append(await host.choose(spec))
	task.call()
	await wait_process_frames(3)
	var view: ItemBagView = host.item_bag
	assert_true(view.visible, "送礼用卡片面板")
	assert_eq(view._buttons.get_child_count(), 0, "卡下不放钮")
	var paper: Control = view.get_node(^"Paper") as Control
	var footer: Label = view.find_child("Footer", true, false) as Label
	assert_string_contains(footer.text, host.label(TextRef.ui("pub.waitress.gift_give")))
	assert_lte(
		footer.get_global_rect().end.y,
		paper.get_global_rect().end.y - ItemBagView.PAD.y * UiScale.factor / 1.5 * 0.5,
		"说明在面板留白里"
	)
	var title: Control = paper.get_node(^"Title") as Control
	assert_almost_eq(
		title.get_global_rect().get_center().x, paper.get_global_rect().get_center().x, 1.0
	)
	await RealInput.press(self, view._cards[1])
	await wait_process_frames(1)
	assert_eq(answers.size(), 1)
	assert_eq(answers[0].value, 1, "点卡作答")


func test_pub_gift_only_shows_paper_footer() -> void:
	host.facility_view.open_facility(HdMenuLayout.art, &"pub", 0, "港口", "酒馆", "", 1)
	var spec: ItemMenuSpec = _pick()
	spec.id = PubWaitressFlow.GIFT_MENU
	var task: Callable = func() -> void: await host.choose(spec)
	task.call()
	await wait_process_frames(3)
	assert_true(host.item_bag.owns_hints())
	assert_true(FacilityChrome.hints(host).is_empty())
	var footer: Label = host.item_bag.find_child("Footer", true, false) as Label
	assert_true(footer.is_visible_in_tree())
	host.device_changed.emit(&"keyboard")
	assert_string_contains(footer.text, "←→")
	assert_string_contains(footer.text, host.label(TextRef.ui("pub.waitress.gift_give")))


func test_clicking_another_card_cancels_action_before_changing_slot() -> void:
	var answers: Array[int] = []
	var run: Callable = func() -> void:
		for n: int in 2:
			var item: Choice = await host.choose(_pick())
			if item.cancelled:
				return
			answers.append(item.value)
			var action: Choice = await host.choose(_action())
			assert_true(action.cancelled, "切卡不触发装备或使用")
	run.call()
	await wait_process_frames(4)
	await RealInput.press(self, host.item_bag._cards[0])
	await wait_process_frames(4)
	await RealInput.press(self, host.item_bag._cards[1])
	await wait_process_frames(4)
	assert_eq(answers, [0, 1])
	assert_eq(host.menu_id, &"item.action")
	assert_eq(host.item_bag._slot, 1)
	host.cancel()


## UX-012：随身物卡片和详情区统一展示“佩戴中”角标与攻/防等级（含同名合并第 2 槽已佩戴）；海上账本列表同行显示“佩戴中”。
func test_ux012_equipped_badge_and_grade_show_in_port_and_sea() -> void:
	var spec: ItemMenuSpec = _pick()
	spec.row_metadata[0] = {
		"item_id": 0,
		"slot": 0,
		"image_selector": 0,
		"equipped": false,
		"grade": TextRef.ui("common.confirm"),
	}
	spec.options.append(MenuOption.make(5, TextRef.ui("common.yes")))
	spec.cells.append([TextRef.ui("common.yes"), TextRef.ui("common.no"), TextRef.ui("item.empty")])
	(
		spec
		. row_metadata
		. append(
			{
				"item_id": 0,
				"slot": 5,
				"image_selector": 0,
				"equipped": true,
				"grade": TextRef.ui("common.confirm"),
			}
		)
	)
	spec.row_metadata[1]["equipped"] = false
	var task: Callable = func() -> void: await host.choose(spec)
	task.call()
	await wait_process_frames(3)
	var badge0: Label = host.item_bag._cards[0].find_child("EquippedLabel", true, false) as Label
	var badge1: Label = host.item_bag._cards[1].find_child("EquippedLabel", true, false) as Label
	assert_not_null(badge0, "合并组里任一槽已佩戴即在卡片显示佩戴中角标")
	assert_eq(badge0.text, host.label(TextRef.ui("trade.equipped")))
	assert_null(badge1, "未佩戴的道具不显示佩戴中角标")
	assert_true(
		host.item_bag._kind.text.contains(host.label(TextRef.ui("trade.equipped"))), "详情栏写出佩戴中"
	)
	assert_true(
		host.item_bag._kind.text.contains(host.label(TextRef.ui("common.confirm"))), "详情栏附带等级文字"
	)
	host.cancel()
	await wait_process_frames(2)
	var sea: HdLedgerView = _sea()
	var sea_spec: ItemMenuSpec = _pick()
	sea_spec.row_metadata[0]["equipped"] = true
	sea_spec.row_metadata[1]["equipped"] = false
	host.choose(sea_spec)
	await wait_process_frames(3)
	var sea_tag0: Label = sea.rows()[0].find_child("Equipped", true, false) as Label
	var sea_tag1: Label = sea.rows()[1].find_child("Equipped", true, false) as Label
	assert_not_null(sea_tag0, "海上随身物列表同行显示佩戴中")
	assert_eq(sea_tag0.text, host.label(TextRef.ui("trade.equipped")))
	assert_null(sea_tag1, "未佩戴行不标佩戴中")
	host.cancel()
