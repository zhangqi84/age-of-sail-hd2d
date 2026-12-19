# 验收：无（A2 海上 16、17、19 定稿帧：登陆后的村落／无人陆地面板；只换表现）
extends HdReleaseTest

var host: GameUi
var art: ArtResolver
var _size: Vector2i


func before_each() -> void:
	await super.before_each()
	GameInputActions.register()
	_size = get_tree().root.size
	get_tree().root.size = Vector2i(1920, 1080)
	UiScale.configure(1.5, 100, Vector2(1920, 1080))
	art = HdMenuLayout.art
	HdMenuLayout.art = ArtResolver.new()
	host = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")
	await get_tree().process_frame


func after_each() -> void:
	if host.active:
		host.release_for_quit()
	HdMenuLayout.art = art
	get_tree().root.size = _size
	await get_tree().process_frame
	await super.after_each()


func _menu(village: bool, spring: bool = false) -> MenuSpec:
	var commands: Array[StringName] = [&"search", &"gift", &"plunder", &"sail", &"wait"]
	if not village:
		commands.assign([&"sail", &"repair", &"search", &"wait"])
		if spring:
			commands.insert(3, &"water")
	var options: Array[MenuOption] = []
	for index: int in commands.size():
		options.append(
			MenuOption.make(index, TextRef.ui("world.landing.command", [commands[index]]))
		)
	var menu: MenuSpec = MenuSpec.make(&"world.village" if village else &"world.land", options)
	menu.cancellable = false
	return menu


func _cue(village: bool, friendship: int, spring: bool = false) -> void:
	var event: GameEvent = GameEvent.new()
	event.type = SeaLandingCue.MENU
	event.data = {"village": village, "friendship": friendship, "spring": spring}
	host.sea_landing.on_event(event)


func _press(action: StringName) -> void:
	var event: InputEventAction = InputEventAction.new()
	event.action = action
	event.pressed = true
	host.sea_landing.handle_input(event)


## 村落：五个横排指令钮、头条写友好度、底部说明跟着当前项；面板在屏内、在舰队栏右边。
func test_village_panel_lists_commands_with_friendship() -> void:
	_cue(true, 0)
	host.choose(_menu(true))
	await wait_process_frames(3)
	var view: SeaLandingView = host.sea_landing
	assert_true(view.visible)
	assert_eq(view.buttons.size(), 5)
	assert_eq(view.buttons[1].text, "赠礼")
	assert_eq(view.title.text, "村落")
	assert_eq(view.head.text, "友好度 0")
	assert_string_starts_with(view.note.text, "搜索")
	_press(&"app_right")
	await wait_process_frames(2)
	assert_eq(get_viewport().gui_get_focus_owner(), view.buttons[1])
	assert_string_starts_with(view.note.text, "赠礼：送出食物 2")
	var screen: Rect2 = Rect2(Vector2.ZERO, Vector2(1920, 1080))
	assert_true(screen.encloses(view.panel.get_global_rect()), "面板在屏内")
	assert_gte(view.panel.position.x, SeaLandingView.LEFT - 0.5, "不压舰队栏")
	assert_false(is_instance_valid(view.gain))


## 作答走 GameUi：确认键提交当前项；菜单不能取消，取消键吃掉不作答。
func test_confirm_submits_and_cancel_is_swallowed() -> void:
	_cue(true, 0)
	var answers: Array[Choice] = []
	host.answered.connect(func(choice: Choice) -> void: answers.append(choice))
	host.choose(_menu(true))
	await wait_process_frames(3)
	_press(&"app_cancel")
	assert_eq(answers.size(), 0)
	_press(&"app_left")
	await wait_process_frames(2)
	_press(&"app_confirm")
	assert_eq(answers.size(), 1)
	assert_eq(answers[0].value, 4, "向左回绕到“等待”")
	assert_false(host.sea_landing.visible)


## 赠礼后再开菜单：读数写成“0 → 5”，并浮出“友好度 +5 ▲”纸签；再开一次恢复平常写法。
func test_friendship_gain_shows_arrow_and_tag() -> void:
	_cue(true, 0)
	host.choose(_menu(true))
	await wait_process_frames(2)
	host.submit(Choice.answer(1))
	_cue(true, 5)
	host.choose(_menu(true))
	await wait_process_frames(3)
	var view: SeaLandingView = host.sea_landing
	assert_eq(view.head.text, "友好度 0 → 5")
	assert_true(is_instance_valid(view.gain))
	host.submit(Choice.answer(0))
	_cue(true, 5)
	host.choose(_menu(true))
	await wait_process_frames(3)
	assert_eq(view.head.text, "友好度 5")
	assert_false(is_instance_valid(view.gain) and not view.gain.is_queued_for_deletion())


## 友好度纸签到时自己收；还没到时就被新纸签换掉的旧纸签，到点不再回调（原先计时器 lambda 捕获纸签，
## 纸签先释放时引擎报“Lambda capture at index 0 was freed”，并在之后的结局过场用例里偶发失败）。
func test_gain_tag_expires_and_replaced_tag_stays_quiet() -> void:
	_cue(true, 0)
	host.choose(_menu(true))
	await wait_process_frames(2)
	host.submit(Choice.answer(1))
	_cue(true, 5)
	host.choose(_menu(true))
	await wait_process_frames(3)
	var view: SeaLandingView = host.sea_landing
	var first: Control = view.gain
	assert_true(is_instance_valid(first))
	host.submit(Choice.answer(0))
	_cue(true, 9)
	host.choose(_menu(true))
	await wait_process_frames(3)
	assert_false(is_instance_valid(first) and not first.is_queued_for_deletion(), "旧纸签被换掉")
	var second: Control = view.gain
	assert_true(is_instance_valid(second), "新纸签")
	await get_tree().create_timer(SeaLandingView.TAG_SECONDS + 0.3).timeout
	await wait_process_frames(2)
	assert_false(is_instance_valid(second), "新纸签到时自己收")


## 无人陆地（帧 19，主导 11-21 定）：竖排一列四项，头条不写友好度，不要说明行；卷轴写“登陆”；
## 面板底边与舰队卡同底（LAND_BOTTOM）。
func test_land_panel_is_vertical_list() -> void:
	_cue(false, 0)
	host.choose(_menu(false))
	await wait_process_frames(3)
	var view: SeaLandingView = host.sea_landing
	assert_eq(view.buttons.size(), 4)
	assert_eq(view.head.text, "无人陆地")
	assert_eq(view.title.text, "登陆")
	assert_false(view.note.visible, "无人陆地不要说明行")
	for index: int in range(1, view.buttons.size()):
		var above: Rect2 = view.buttons[index - 1].get_global_rect()
		var here: Rect2 = view.buttons[index].get_global_rect()
		assert_almost_eq(here.position.x, above.position.x, 0.5, "同一列")
		assert_gt(here.position.y, above.end.y - 0.5, "自上而下")
	var screen: Vector2 = get_viewport().get_visible_rect().size
	var panel: Rect2 = view.panel.get_global_rect()
	assert_almost_eq(panel.end.y, screen.y - SeaLandingView.LAND_BOTTOM * view._k(), 1.0, "同舰队卡底")
	assert_gte(panel.position.x, SeaLandingView.LEFT * view._k() - 0.5, "不压舰队栏")
	_press(&"app_down")
	await wait_process_frames(2)
	assert_true(view.buttons[1].has_focus(), "↓ 走到下一项")


## 找到泉水后：卷轴写“泉水”，多出带补给图标的“补水”（在“等待”之前）。
func test_land_panel_after_spring_found() -> void:
	_cue(false, 0, true)
	host.choose(_menu(false, true))
	await wait_process_frames(3)
	var view: SeaLandingView = host.sea_landing
	assert_eq(view.title.text, "泉水")
	assert_eq(view.buttons.size(), 5)
	assert_eq(view.buttons[3].text, "补水")
	assert_not_null(view.buttons[3].icon)


## 发现物卡：居中横卡写小标题、名称与说明，压暗画面；确认键收起并作答。
func test_discovery_card_shows_name_and_body() -> void:
	var spec: InfoPanelSpec = InfoPanelSpec.new()
	spec.id = &"world.discovery_card"
	spec.title = TextRef.ui("menu.world.village")
	var fields: Array[Dictionary] = [
		{"key": &"description", "label": null, "value": TextRef.ui("sea.landing.land")}
	]
	spec.fields.assign(fields)
	# 1 号不在名胜全幅图名单里（RC-319），出的是卡。
	spec.discovery_id = 1
	var answers: Array[Choice] = []
	host.answered.connect(func(choice: Choice) -> void: answers.append(choice))
	host.choose(spec)
	await wait_process_frames(3)
	var view: SeaLandingView = host.sea_landing
	assert_true(view.visible)
	assert_true(view.card.visible)
	assert_true(view.dim.visible)
	assert_false(view.panel.visible)
	assert_eq(view.card.kicker.text, "发现物")
	assert_eq(view.card.name_label.text, "村落")
	assert_eq(view.card.body.text, "无人陆地")
	var screen: Rect2 = Rect2(Vector2.ZERO, Vector2(1920, 1080))
	assert_true(screen.encloses(view.card.get_global_rect()), "卡在屏内")
	_press(&"app_confirm")
	assert_eq(answers.size(), 1)
	assert_false(view.visible)


## A3 酒-11（主导 11-19 定 A）：女侍讲述见闻选一处后，同一张居中发现物卡；确认后收起作答。
func test_pub_waitress_discovery_uses_centered_card() -> void:
	var spec: InfoPanelSpec = InfoPanelSpec.new()
	spec.id = &"pub.waitress.discovery"
	spec.title = TextRef.ui("menu.world.village")
	# 1 号不在名胜全幅图名单里（RC-319），出的是卡（0 号在别的用例载入名胜图后会走全屏演出）。
	spec.discovery_id = 1
	var answers: Array[Choice] = []
	host.answered.connect(func(choice: Choice) -> void: answers.append(choice))
	host.choose(spec)
	await wait_process_frames(3)
	var view: SeaLandingView = host.sea_landing
	assert_true(view.card.visible, "居中发现物卡")
	assert_false(view.panel.visible)
	var screen: Rect2 = Rect2(Vector2.ZERO, Vector2(1920, 1080))
	var card: Rect2 = view.card.get_global_rect()
	assert_almost_eq(card.get_center().x, screen.get_center().x, 2.0, "水平居中")
	# 主导 11-19：看卡时提示条只留“收起”，短讯整叠藏起（showing_card 注入 NoticeCards.covered）。
	assert_true(view.showing_card())
	var keys: Array = FacilityChrome.hints(host).get(&"keyboard", [])
	assert_eq(keys.size(), 1, "提示条只有一项")
	_press(&"app_confirm")
	assert_eq(answers.size(), 1)
	assert_false(view.visible)
	assert_false(view.showing_card())


## 就地提示：界面说“这句我就地写”时不进对白框，立刻作答；不接的句子照常进对白框。
func test_toast_hook_skips_text_box() -> void:
	var text: GameTextBox = GameTextBox.new()
	add_child_autofree(text)
	var interaction: GameInteraction = GameInteraction.new(host, text)
	var seen: Array[TextRef] = []
	interaction.toast = func(ref: TextRef) -> bool:
		seen.append(ref)
		return ref.args == [441]
	var refused: TextRef = TextRef.ui("world.message", [441])
	var answer: Choice = await interaction.show_text(refused)
	assert_not_null(answer)
	assert_false(text.active, "不进对白框")
	assert_eq(seen.size(), 1)
	var open: Callable = func() -> void: await interaction.show_text(TextRef.ui("common.yes"))
	open.call()
	await wait_process_frames(2)
	assert_true(text.active, "别的句子照常进对白框")
	text.advance()
	text.advance()
	await wait_process_frames(2)


## 帧 17、20：面板里点出的确认卡亮着时，面板留作背景且不收输入；卡收起后撤掉。别处的确认卡不带出面板。
func test_panel_stays_behind_its_own_confirm_card() -> void:
	_cue(true, 0)
	host.choose(_menu(true))
	await wait_process_frames(2)
	_press(&"app_right")
	await wait_process_frames(2)
	host.submit(Choice.answer(1))
	var view: SeaLandingView = host.sea_landing
	assert_false(view.visible)
	var gift: TextRef = TextRef.ui("sea.gift.ask", [2])
	host.choose(ConfirmCardSpec.question(gift, LandingFlow.GIFT_BADGE))
	await wait_process_frames(2)
	assert_true(host.confirm_card.visible)
	assert_true(view.visible, "面板留在确认卡后面")
	assert_eq(view.buttons.size(), 5)
	assert_ne(get_viewport().gui_get_focus_owner(), view.buttons[1], "焦点在确认卡上")
	var gift_button: Button = view.buttons[1]
	assert_eq(view.held, gift_button, "被点的“赠礼”钮保持按下态")
	assert_eq(gift_button.get_theme_stylebox(&"normal"), gift_button.get_theme_stylebox(&"pressed"))
	assert_ne(
		view.buttons[0].get_theme_stylebox(&"normal"),
		view.buttons[0].get_theme_stylebox(&"pressed"),
		"别的钮照常"
	)
	_press(&"app_confirm")
	assert_true(host.confirm_card.visible, "背景面板不收输入")
	host.submit(Choice.answer(1))
	await wait_process_frames(2)
	assert_false(view.visible, "卡收起后面板撤掉")
	assert_null(view.held, "卡收起后按下态复原")
	assert_ne(gift_button.get_theme_stylebox(&"normal"), gift_button.get_theme_stylebox(&"pressed"))
	host.choose(ConfirmCardSpec.question(TextRef.ui("sea.dock.ask", [0])))
	await wait_process_frames(2)
	assert_false(view.visible, "靠港的确认卡不带出登陆面板")
	host.submit(Choice.answer(0))


# 主导 11-19（酒-11）：发现物说明去掉原文硬换行按卡宽重排，末行不只剩一两个字。
func test_discovery_body_reflows_without_widow() -> void:
	var font: Font = ThemeDB.fallback_font
	var flat: String = HdDiscoveryCard.reflow("甲乙丙\n丁戊", font, 20, 1000.0)
	assert_eq(flat, "甲乙丙丁戊", "硬换行接上")
	assert_eq(HdDiscoveryCard.reflow("one\ntwo", font, 20, 1000.0), "one two", "西文补空格")
	var step: float = font.get_string_size("字", HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
	# 十一个字、每行十字宽：直排会剩一个字单独成行。
	var text: String = "一二三四五六七八九十甲"
	var lines: PackedStringArray = HdDiscoveryCard.reflow(text, font, 20, step * 10.0 + 1.0).split(
		"\n"
	)
	assert_eq(lines.size(), 2)
	assert_gte(lines[1].length(), HdDiscoveryCard.WIDOW, "末行至少三个字")
	assert_eq("".join(lines), text, "不丢字")


func _water_menu() -> MenuSpec:
	var options: Array[MenuOption] = []
	for uid: int in [2000, 2001]:
		options.append(MenuOption.make(uid, TextRef.ui("world.ship", [uid])))
	return MenuSpec.make(&"world.water.ship", options)


func _water_cue() -> void:
	var event: GameEvent = GameEvent.new()
	event.type = SeaLandingCue.WATER
	event.data = {
		"rows": [{"uid": 2000, "water": 12, "space": 68}, {"uid": 2001, "water": 8, "space": 0}]
	}
	host.sea_landing.on_event(event)


## 帧 19：补水选船画成一张表；←→ 加减、确认键确定；各船数量逐船交回（数量在 text 里），交完自动取消。
func test_water_table_answers_ship_by_ship_then_cancels() -> void:
	_cue(false, 0)
	host.choose(_menu(false))
	await wait_process_frames(2)
	host.submit(Choice.answer(2))
	var answers: Array[Choice] = []
	host.answered.connect(func(choice: Choice) -> void: answers.append(choice))
	_water_cue()
	host.choose(_water_menu())
	await wait_process_frames(3)
	var view: SeaLandingView = host.sea_landing
	assert_true(view.visible and view.water.visible, "补水表打开，登陆面板留在后面")
	assert_eq(view.water.rows.size(), 2)
	var second: HdStepper = view.water.rows[1]["stepper"]
	assert_eq(second.maximum, 0, "没有空位的船加不了")
	assert_true(view.water.confirm_button.disabled, "一桶都没定：“确认”是灰的")
	_press(&"app_confirm")
	assert_eq(answers.size(), 0, "灰着时确认键不作答")
	# 帧 19（主导 11-21 定）：表贴在竖排菜单右侧、同一底边。
	var table: Rect2 = view.water.get_global_rect()
	var panel: Rect2 = view.panel.get_global_rect()
	assert_almost_eq(
		table.position.x, panel.end.x + SeaLandingView.TABLE_GAP * view._k(), 1.0, "表贴菜单右侧"
	)
	assert_almost_eq(table.end.y, panel.end.y, 1.0, "与菜单同底")
	for step: int in 3:
		_press(&"app_right")
	_press(&"app_left")
	assert_eq(view.water.amounts(), [Vector2i(2000, 2)])
	assert_false(view.water.confirm_button.disabled, "定了数量就能确认")
	_press(&"app_confirm")
	assert_eq(answers.size(), 1)
	assert_eq(answers[0].value, 2000)
	assert_eq(answers[0].text, "2")
	_water_cue()
	host.choose(_water_menu())
	await wait_process_frames(3)
	assert_eq(answers.size(), 2, "交完后规则层再问船：自动取消")
	assert_true(answers[1].cancelled)


## “装满”把每船补到空位上限；取消键直接返回，不交任何数量。
func test_water_table_fill_and_cancel() -> void:
	_cue(false, 0)
	host.choose(_menu(false))
	await wait_process_frames(2)
	host.submit(Choice.answer(2))
	var answers: Array[Choice] = []
	host.answered.connect(func(choice: Choice) -> void: answers.append(choice))
	_water_cue()
	host.choose(_water_menu())
	await wait_process_frames(3)
	var view: SeaLandingView = host.sea_landing
	await RealInput.press(self, view.water.fill_button)
	assert_eq(view.water.amounts(), [Vector2i(2000, 68)])
	_press(&"app_cancel")
	assert_eq(answers.size(), 1)
	assert_true(answers[0].cancelled)


## 帧 19 补水表照定稿（主导 11-21）：标题卷轴骑在上沿；表头深色底带；选中行金条加小三角；
## 整表宽不超过 660、两行时高不超过 320；“−数量＋”是紧凑一组；没定数量时“确认”整体变淡。
func test_water_table_matches_frame_19_style() -> void:
	_cue(false, 0)
	host.choose(_menu(false))
	await wait_process_frames(2)
	host.submit(Choice.answer(2))
	_water_cue()
	host.choose(_water_menu())
	await wait_process_frames(4)
	var table: SeaWaterTable = host.sea_landing.water
	var k: float = host.sea_landing._k()
	var box: Rect2 = table.get_global_rect()
	assert_lte(box.size.x, 660 * k + 0.5, "宽 %s" % box.size)
	assert_lte(box.size.y, 320 * k + 0.5, "两行时高 %s" % box.size)
	var title: Rect2 = table.title.get_global_rect()
	assert_lt(title.position.y, box.position.y, "卷轴骑在上沿")
	assert_gt(title.end.y, box.position.y, "卷轴压住上沿")
	assert_almost_eq(title.get_center().x, box.get_center().x, 1.0, "卷轴居中")
	var band: PanelContainer = table.find_child("Head", true, false) as PanelContainer
	var band_style: StyleBoxFlat = band.get_theme_stylebox(&"panel") as StyleBoxFlat
	assert_eq(band_style.bg_color, SeaWaterTable.BAND, "表头深色底带")
	var chosen: PanelContainer = table.rows[0]["box"]
	assert_true(chosen.get_theme_stylebox(&"panel") is MenuSelectionStyle, "选中行金条加小三角")
	var other: PanelContainer = table.rows[1]["box"]
	assert_false(other.get_theme_stylebox(&"panel") is MenuSelectionStyle)
	var stepper: HdStepper = table.rows[0]["stepper"]
	assert_lte(stepper.get_combined_minimum_size().x, 200 * k, "数量控件紧凑")
	var field: Control = stepper.find_child("HdStepperField", true, false) as Control
	assert_lte(field.size.y, SeaWaterTable.FIELD.y * k + 1.0, "数量框不撑到整行高 %s" % field.size)
	assert_eq(band_style.border_width_left, band_style.border_width_top, "底带四边带框")
	assert_true(table.confirm_button.disabled)
	var off: StyleBoxTexture = (
		table.confirm_button.get_theme_stylebox(&"disabled") as StyleBoxTexture
	)
	assert_almost_eq(off.modulate_color.a, SeaWaterTable.OFF_ALPHA, 0.01, "禁用的确认整体变淡")


## 门槛专项（只用鼠标通关）：村落、无人陆地点指令钮作答；补水表点“＋”“装满”“确认”。
func test_mouse_click_village_command_answers() -> void:
	_cue(true, 0)
	var answers: Array[Choice] = []
	host.answered.connect(func(choice: Choice) -> void: answers.append(choice))
	host.choose(_menu(true))
	await wait_process_frames(3)
	var view: SeaLandingView = host.sea_landing
	assert_true(await RealInput.click_control(get_tree(), view.buttons[1]), "点得到“赠礼”")
	assert_eq(answers.size(), 1)
	if answers.size() == 1:
		assert_eq(answers[0].value, 1)


func test_mouse_click_land_command_answers() -> void:
	_cue(false, 0)
	var answers: Array[Choice] = []
	host.answered.connect(func(choice: Choice) -> void: answers.append(choice))
	host.choose(_menu(false))
	await wait_process_frames(3)
	var view: SeaLandingView = host.sea_landing
	assert_true(await RealInput.click_control(get_tree(), view.buttons[0]), "点得到“出航”")
	assert_eq(answers.size(), 1)
	if answers.size() == 1:
		assert_eq(answers[0].value, 0)


func test_mouse_water_table_plus_fill_and_confirm() -> void:
	_cue(false, 0)
	host.choose(_menu(false))
	await wait_process_frames(2)
	host.submit(Choice.answer(2))
	var answers: Array[Choice] = []
	host.answered.connect(func(choice: Choice) -> void: answers.append(choice))
	_water_cue()
	host.choose(_water_menu())
	await wait_process_frames(3)
	var view: SeaLandingView = host.sea_landing
	var first: HdStepper = view.water.rows[0]["stepper"]
	assert_true(await RealInput.click_control(get_tree(), first.plus), "点得到“＋”")
	assert_eq(view.water.amounts(), [Vector2i(2000, 1)])
	assert_true(await RealInput.click_control(get_tree(), view.water.fill_button), "点得到“装满”")
	assert_eq(view.water.amounts(), [Vector2i(2000, 68)])
	assert_true(await RealInput.click_control(get_tree(), view.water.confirm_button), "点得到“确认”")
	assert_eq(answers.size(), 1)
	if answers.size() == 1:
		assert_eq(answers[0].value, 2000)
		assert_eq(answers[0].text, "68")


func test_water_zero_and_keyboard_preview() -> void:
	_cue(false, 0)
	host.choose(_menu(false))
	await wait_process_frames(2)
	host.submit(Choice.answer(2))
	_water_cue()
	host.choose(_water_menu())
	await wait_process_frames(4)
	var zero: InputEventKey = InputEventKey.new()
	zero.keycode = KEY_0
	zero.unicode = 48
	zero.pressed = true
	get_viewport().push_input(zero)
	await wait_process_frames(2)
	assert_true(host.active, "数字 0 不触发取消")
	var stepper: HdStepper = host.sea_landing.water.rows[0]["stepper"]
	var edit: LineEdit = stepper.box.get_line_edit()
	edit.text = "2"
	edit.text_changed.emit(edit.text)
	assert_eq(stepper.value, 2)
	assert_false(host.sea_landing.water.confirm_button.disabled)
	# 装满与越界预览同值也应清除原文，随后再测减号接管并一次提交。
	var answers: Array[Choice] = []
	host.answered.connect(func(choice: Choice) -> void: answers.append(choice))
	var table: SeaWaterTable = host.sea_landing.water
	var box: SpinBox = stepper.box
	var ink: Color = edit.get_theme_color(&"font_color")
	await RealInput.type_digits(box, "999")
	assert_true(box.has_meta(&"dirty_text"))
	assert_ne(edit.get_theme_color(&"font_color"), ink)
	await RealInput.press(self, table.fill_button)
	assert_false(box.has_meta(&"dirty_text"))
	assert_eq(edit.text, "68")
	await RealInput.type_digits(box, "999")
	assert_true(box.has_meta(&"dirty_text"))
	await RealInput.press(self, stepper.minus)
	await wait_process_frames(2)
	assert_false(box.has_meta(&"dirty_text"))
	assert_eq(edit.get_theme_color(&"font_color"), ink)
	await RealInput.press(self, table.confirm_button)
	assert_eq(answers.size(), 1)
	if answers.size() == 1:
		assert_false(answers[0].cancelled)
		assert_eq(answers[0].value, 2000)
		assert_eq(answers[0].text, "67")
