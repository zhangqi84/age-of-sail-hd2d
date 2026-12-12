# 验收：无（丙级系统框换皮，用户 2026-11-03 定稿“甲 金线深底”，效果图 local/notice-cards/c/c_a_*）
# 确认框焦点在哪个钮哪个金底深棕字、其余深底金细边（用户 11-19 定），问句下一道金细线；数量上限写成深底金边小签；
# 战况条是羊皮纸细条、宋体墨字；载入提示是正中的罗盘加一句话。
extends GutTest


## 用户 11-19 定：焦点在哪个，哪个就是金色；非焦点钮深底金细边奶油字，不留白框。
func test_choice_buttons_gold_follows_focus() -> void:
	var yes: Button = Button.new()
	var no: Button = Button.new()
	add_child_autofree(yes)
	add_child_autofree(no)
	var pair: Array[Button] = [yes, no]
	UiSkinHd.style_choices_by_focus(pair, 1.5)
	no.grab_focus()
	_assert_gold(no, "默认焦点“否”金底")
	_assert_dark(yes, "“是”深底")
	yes.grab_focus()
	_assert_gold(yes, "焦点移到“是”就换它金底")
	_assert_dark(no, "“否”退回深底")
	assert_true(yes.get_theme_stylebox(&"focus") is StyleBoxEmpty, "焦点不另画白框")


func _assert_gold(button: Button, message: String) -> void:
	var box: StyleBoxFlat = button.get_theme_stylebox(&"normal") as StyleBoxFlat
	assert_eq(box.bg_color, UiSkinHd.PRIMARY_FILL, message)
	assert_eq(button.get_theme_color(&"font_color"), UiSkinHd.PRIMARY_INK, message + "：深棕字")


func _assert_dark(button: Button, message: String) -> void:
	var box: StyleBoxFlat = button.get_theme_stylebox(&"normal") as StyleBoxFlat
	assert_eq(box.border_color, UiSkinHd.GOLD_LINE, message + "：金细边")
	assert_eq(button.get_theme_color(&"font_color"), UiSkinHd.CREAM, message + "：奶油字")
	assert_eq(button.get_theme_color(&"font_focus_color"), UiSkinHd.CREAM, message + "：不留白字")


func test_confirm_rule_is_thin_gold_line() -> void:
	var rule: Control = HdConfirmLayout.rule(1.0)
	add_child_autofree(rule)
	assert_eq(rule.name, &"HdConfirmRule")
	var line: ColorRect = rule.get_child(0) as ColorRect
	assert_eq(line.color, UiSkinHd.GOLD_LINE)
	assert_eq(line.custom_minimum_size.y, 1.0, "1 像素")


func test_number_cap_note_is_tag() -> void:
	var list: VBoxContainer = VBoxContainer.new()
	add_child_autofree(list)
	var number: SpinBox = SpinBox.new()
	number.max_value = 99
	list.add_child(number)
	var note: Label = NumberCap.attach(list, number, func(_ref: TextRef) -> String: return "已改为上限")
	var box: StyleBoxFlat = note.get_theme_stylebox(&"normal") as StyleBoxFlat
	assert_not_null(box, "小签底")
	assert_eq(box.border_color, UiSkinHd.GOLD_LINE)
	assert_eq(note.size_flags_horizontal, Control.SIZE_SHRINK_CENTER, "按文字收宽")
	number.get_line_edit().text_changed.emit("150")
	assert_true(note.visible)
	assert_eq(number.value, 99.0)


func test_battle_strip_is_parchment_serif() -> void:
	var strip: Label = HdCombatHud.message_strip()
	add_child_autofree(strip)
	var box: StyleBoxFlat = strip.get_theme_stylebox(&"normal") as StyleBoxFlat
	assert_eq(box.bg_color, Color("ecdcb4"), "羊皮纸底")
	assert_eq(strip.get_theme_color(&"font_color"), HdCombatHud.STRIP_INK, "墨字")
	assert_eq(strip.get_theme_font(&"font"), UiSkinHd.serif(true), "宋体")


func test_loading_card_centres_compass_above_line() -> void:
	var card: LoadingCard = LoadingCard.new()
	add_child_autofree(card)
	var safe: Rect2 = Rect2(0, 0, 1920, 1080)
	card.text = "正在载入……"
	card.place(safe)
	var line: Rect2 = card.get_global_rect()
	assert_almost_eq(line.get_center().x, 960.0, 1.0, "文字居中")
	var dial: Rect2 = card.dial.get_global_rect()
	assert_almost_eq(dial.get_center().x, 960.0, 1.0, "罗盘居中")
	assert_lt(dial.end.y, line.position.y, "罗盘在文字上方")
	var before: float = card.needle.rotation
	card._process(0.3)
	assert_ne(card.needle.rotation, before, "指针在转")
