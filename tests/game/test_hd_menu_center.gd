# 验收：无（菜单盘点改动点 A，用户 2026-11-05 定：面板按内容收窄，行内容居中）
extends GutTest


func _host(menu: StringName, texts: Array[String]) -> GameUi:
	var host: GameUi = GameUi.new()
	add_child_autofree(host)
	host._kind = &"menu"
	host.menu_id = menu
	host._panel.size = Vector2(500, 300)
	for text: String in texts:
		var button: Button = Button.new()
		button.text = text
		button.size = Vector2(400, 50)
		button.icon = UiSkinHd.blank_icon()
		add_child_autofree(button)
		host._buttons.append(button)
	return host


func _left(button: Button) -> float:
	return button.get_theme_stylebox(&"normal").get_margin(SIDE_LEFT)


func test_rows_without_icons_drop_blank_slot_and_narrow() -> void:
	var host: GameUi = _host(&"test.short_menu", ["二十一点", "骰子"])
	HdMenuCenter.apply(host)
	assert_null(host._buttons[0].icon, "整列透明占位时撤掉图标位")
	assert_gt(_left(host._buttons[1]), _left(host._buttons[0]), "短的一行起点更靠右")
	var chrome: float = (
		host._panel.get_combined_minimum_size().x - host._list.get_combined_minimum_size().x
	)
	var k: float = UiScale.factor / 1.5
	var row: float = host._panel.size.x - chrome
	var font: Font = host._buttons[0].get_theme_font(&"font")
	var size: int = host._buttons[0].get_theme_font_size(&"font_size")
	var width: float = font.get_string_size("二十一点", HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	assert_almost_eq(_left(host._buttons[0]), floorf((row - width) * 0.5), 1.0)
	assert_gte(host._panel.size.x, HdMenuCenter.min_width * k, "不窄过最窄限度")


func test_root_menu_stays_left_before_facility_view_shows() -> void:
	var host: GameUi = _host(&"facility.bank", ["存款", "提款"])
	assert_false(host.facility_view.visible, "进设施后第一次排版时画面还没显示")
	var left: float = _left(host._buttons[0])
	HdMenuCenter.apply(host)
	assert_eq(_left(host._buttons[0]), left, "根菜单保持图标列靠左")
	assert_eq(host._panel.size.x, 500.0, "根菜单不收窄")


func test_width_ignores_rows_caught_mid_layout() -> void:
	var host: GameUi = _host(&"test.short_menu", ["二十一点", "骰子"])
	HdMenuCenter.apply(host)
	var width: float = host._panel.size.x
	for lagging: float in [120.0, 248.0, 330.0]:
		host._buttons[0].size.x = lagging
		HdMenuCenter.apply(host)
		assert_eq(host._panel.size.x, width, "重排途中行宽不同步，面板宽度也不变，否则列表一直重排")


func test_long_rows_keep_side_gap_up_to_cap() -> void:
	var host: GameUi = _host(&"test.short_menu", ["这是一行相当相当相当长的菜单项"])
	HdMenuCenter.apply(host)
	var k: float = UiScale.factor / 1.5
	var left: float = _left(host._buttons[0])
	assert_lte(host._panel.size.x, 500.0, "不超过原来的宽度")
	if host._panel.size.x < 500.0:
		assert_gte(left, HdMenuCenter.side_gap * k - 1.0, "左右留白够")


func test_title_table_and_amount_rows_stay() -> void:
	var host: GameUi = _host(&"app.title", ["开始"])
	assert_false(HdMenuCenter.applies(host), "标题菜单有自己的居中")
	var other: GameUi = _host(&"market.buy", ["胡椒"])
	var amount: Label = Label.new()
	amount.name = "Amount"
	other._buttons[0].add_child(amount)
	assert_false(HdMenuCenter.applies(other), "带金额的行保持左名右值")
