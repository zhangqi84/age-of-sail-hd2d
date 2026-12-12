# 验收：无（RC-239 RCW-0130：鼠标点第二船右侧仍是第一船；RC-238 RCW-0129：羊皮纸列表悬停字看不清）
extends HdReleaseTest

var shown: Array[int] = []


func before_each() -> void:
	await super.before_each()
	shown.clear()


func after_each() -> void:
	await get_tree().process_frame
	await super.after_each()


func _menu() -> MenuSpec:
	var options: Array[MenuOption] = []
	for value: int in [11, 22]:
		options.append(MenuOption.make(value, TextRef.ui("common.yes")))
	return MenuSpec.make(&"shipyard.repair.ship", options)


func _host() -> GameUi:
	var host: GameUi = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")
	host.facility_view.ship_summary = func(value: int, _menu_id: StringName) -> Dictionary:
		shown.append(value)
		return {}
	return host


func _open(host: GameUi) -> void:
	host.choose(_menu())
	HdMenuLayout._ship_rows(host)
	await wait_process_frames(3)


func test_clicked_ship_stays_selected_when_list_returns() -> void:
	var host: GameUi = _host()
	await _open(host)
	var answer: Array[int] = []
	host.answered.connect(func(choice: Choice) -> void: answer.append(choice.value))
	await RealInput.press(self, host._buttons[1])
	assert_eq(answer, [22], "作答的是所点的船")
	await _open(host)
	assert_true(host._buttons[1].has_focus(), "回到列表还选着它，不跳回第一行")
	assert_eq(shown[shown.size() - 1], 22)


## RC11 复测：点满耐久的船，流程随即提示“这船没有毛病”；提示期间右侧要已是所点的船，不等关掉提示。
func test_click_switches_detail_before_message() -> void:
	var host: GameUi = _host()
	await _open(host)
	assert_eq(shown[shown.size() - 1], 11, "打开时详情是焦点行")
	await RealInput.press(self, host._buttons[1])
	assert_eq(shown[shown.size() - 1], 22, "点下当即切到所点的船")


func test_unfocused_hover_keeps_ink_on_parchment_only() -> void:
	var scroll: FrameScrollController = FrameScrollController.new()
	add_child_autofree(scroll)
	var row: Button = Button.new()
	add_child_autofree(row)
	row.add_theme_color_override(&"font_color", ParchmentSkin.INK)
	scroll._sync_hover_ink(row)
	assert_eq(row.get_theme_color(&"font_hover_color"), ParchmentSkin.INK, "纸上保持深字")
	row.add_theme_color_override(&"font_color", UiSkinHd.CREAM)
	scroll._sync_hover_ink(row)
	assert_eq(row.get_theme_color(&"font_hover_color"), UiSkinHd.TITLE, "深底菜单照旧")
