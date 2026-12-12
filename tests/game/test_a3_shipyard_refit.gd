# 验收：无（A3 船-12 改造子菜单、船-14 火炮数量卡、船-15 投资卡，界面改动；判定、上限、随机不变）
# 主导 11-21 终版：改造四行照根菜单替换命令列；火炮与投资的数量卡收成紧凑卡（同酒-04、银行），
# 火炮换型红字写“原有 ×× 门将全部替换”，投资加“本港累计投资”进度条并预览拨的金额。
extends GutTest

var host: GameUi
var art: ArtResolver
var window_size: Vector2i


func before_each() -> void:
	GameInputActions.register()
	# 真实点击按视口拾取：窗口要和界面倍率同为 1920×1080。
	window_size = get_window().size
	get_window().size = Vector2i(1920, 1080)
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
	get_window().size = window_size
	HdNumberInput.rows.clear()
	HdNumberInput.spoken = false
	await get_tree().process_frame


func _ask(maximum: int) -> void:
	var ui: GameUi = host
	var ask: Callable = func() -> void: await ui.input_number(TextRef.ui("confirm.ask"), 0, maximum)
	ask.call()
	await wait_process_frames(3)


func test_remodel_menu_is_root_like_with_command_icons() -> void:
	assert_true(FacilityChrome.root_like(&"shipyard.remodel", &"shipyard"))
	var back: String = FacilityChrome.ROOT_LIKE[&"shipyard.remodel"]
	assert_eq(host.label(TextRef.ui(back)), "返回")
	assert_false("shipyard.remodel" in ParchmentSkin.MENUS, "不再走羊皮纸子菜单")
	var icons: Array = UiSkinHd.MENU_ICONS["shipyard.remodel"]
	assert_eq(icons, ["verb.figurehead", "verb.cannon", "verb.cabin", "verb.rename"])


func test_cannon_warning_is_a_red_line_under_result() -> void:
	HdNumberInput.heading = "加农炮"
	HdNumberInput.status = "现有 散弹炮 4 门"
	HdNumberInput.spoken = true
	HdNumberInput.result_text = func(count: int) -> String: return "改装后 加农炮 %d 门" % count
	HdNumberInput.rows.append(["", "原有 散弹炮 4 门将全部替换。", true])
	await _ask(10)
	var warn: Label = host._list.get_node_or_null(^"Warn") as Label
	assert_not_null(warn, "换型写红字警示行")
	if warn == null:
		return
	assert_eq(warn.text, "原有 散弹炮 4 门将全部替换。")
	assert_eq(warn.get_theme_color(&"font_color"), ConfirmCardView.SHORT_INK)
	var result: Node = host._list.get_node_or_null(^"Result")
	assert_not_null(result)
	if result != null:
		assert_eq(warn.get_index(), result.get_index() + 1, "红字在“改装后”下面")
		var after: Label = result as Label
		assert_eq(warn.horizontal_alignment, after.horizontal_alignment, "与“改装后”同左沿")
	assert_null(host._menu_column.get_node_or_null(^"ParchmentRows"), "警示行不进两栏行")


func test_invest_progress_bar_previews_the_amount() -> void:
	HdNumberInput.heading = "工业投资"
	HdNumberInput.status = "本港工业 770"
	HdNumberInput.spoken = true
	HdNumberInput.rows.append(["", "本港累计投资 10,000 / 50,000", Vector2i(10000, 50000)])
	await _ask(20000)
	var box: Node = host._menu_column.get_node_or_null(^"ParchmentProgress")
	assert_not_null(box, "细线下进度行")
	if box == null:
		return
	var bar: HdProgressBar = box.get_node(^"Bar") as HdProgressBar
	assert_almost_eq(bar._ratio, 0.2, 0.001, "已投实色")
	assert_almost_eq(bar._pending_ratio, 0.2, 0.001, "没拨时拟投与已投一样长")
	host._number.value = 15000
	assert_almost_eq(bar._pending_ratio, 0.5, 0.001, "拨 15,000 预览到一半")
	assert_almost_eq(bar._ratio, 0.2, 0.001, "实色不动")
	assert_not_null(bar.find_child("Pending", true, false), "拟投浅金一层")
	assert_gt(HdProgressBar.PENDING_TINT.a, 0.3, "拟投盖奶油色，成浅金")


## 门槛专项（只用鼠标通关）：火炮、投资数量卡点“加”再点“确认”。
func test_mouse_steps_and_confirms_number_card() -> void:
	HdNumberInput.heading = "加农炮"
	HdNumberInput.status = "现有 散弹炮 4 门"
	HdNumberInput.spoken = true
	var answer: Array = []
	var ui: GameUi = host
	var ask: Callable = func() -> void:
		answer.append(await ui.input_number(TextRef.ui("confirm.ask"), 0, 10))
	ask.call()
	await wait_process_frames(4)
	var row: Node = host._list.find_child("NumberRow", true, false)
	assert_not_null(row, "有数量行")
	if row == null:
		return
	var plus: Button = row.get_child(row.get_child_count() - 1) as Button
	assert_true(await RealInput.click_control(get_tree(), plus), "点得到“加”")
	assert_true(await RealInput.click_control(get_tree(), plus))
	assert_eq(int(host._number.value), 2)
	var confirm: Button = null
	var wanted: String = host.label(TextRef.ui("common.confirm"))
	for button: Button in host._list.find_children("*", "Button", true, false):
		if button.text == wanted:
			confirm = button
	assert_true(await RealInput.click_control(get_tree(), confirm), "点得到“确认”")
	for frame: int in 10:
		if not answer.is_empty():
			break
		await get_tree().process_frame
	assert_eq(answer.size(), 1)
	if answer.size() == 1:
		var choice: Choice = answer[0]
		assert_false(choice.cancelled)
		assert_eq(choice.value, 2)
