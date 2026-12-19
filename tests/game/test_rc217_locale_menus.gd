# 验收：无（RC-217：同一进程切到繁体后，主命令列、菜单按钮提示和正开着的菜单都要当场换字）
# 真实内容、HD 皮肤：城内与海上主命令列；切换时开着的子菜单（含标题、返回）。
extends UiWalkTest


## 真实切换之间总有帧：控件要等主题通知重排，旧字体才能释放。
func _locale(code: String) -> void:
	var values: Dictionary = main.presentation.preferences.duplicate(true)
	values["locale"] = code
	main.presentation._save_preferences(values)
	await get_tree().process_frame


func _commands() -> Array[String]:
	var result: Array[String] = []
	for button: Button in main.presentation.hud.command_buttons:
		result.append(button.text)
	return result


func test_command_column_follows_locale_in_port_and_at_sea() -> void:
	if not ready_to_walk():
		return
	var coordinator: GameUiCoordinator = main.presentation
	for phase: int in [GameFlow.Phase.PORT, GameFlow.Phase.SEA]:
		await _locale("zh_hans")
		coordinator.attach_view(null, phase)
		assert_eq(_commands()[0], "情报")
		await _locale("zh_hant")
		assert_eq(_commands()[0], "情報", "阶段 %d：切繁体后主命令当场换字" % phase)
		# A2② + DEC-FLEET-MENU-SPLIT：第 3 项为“舰队”；港内第 5、6 项是“随身物”“系统”，海上第 5 项仍是“航海”。
		assert_eq(_commands()[2], "艦隊")
		var fifth: String = "隨身物" if phase == GameFlow.Phase.PORT else "航海"
		assert_eq(_commands()[4], fifth)
		if phase == GameFlow.Phase.PORT:
			assert_eq(_commands()[5], "系統")
		var tip: String = coordinator.hud.city_menu._tip_label.text
		assert_eq(tip, main.ui.label(TextRef.ui("hud.menu_button")), "右下提示同步换字")
	await _locale("zh_hans")
	assert_eq(_commands()[0], "情报", "切回简体")


func test_port_submenu_title_keeps_switched_locale_after_relayout() -> void:
	if not ready_to_walk():
		return
	var coordinator: GameUiCoordinator = main.presentation
	await _locale("zh_hans")
	coordinator.attach_view(null, GameFlow.Phase.PORT)
	coordinator.hud.set_menu_open(true)
	coordinator.hud.active_command = 2
	HdMenuLayout.port_title = coordinator.hud.command_buttons[2].text
	assert_eq(HdMenuLayout.port_title, "舰队")
	await _locale("zh_hant")
	assert_eq(HdMenuLayout.port_title, "艦隊", "港内热切繁体后缓存标题同步更新")
	await _locale("zh_hans")


func test_open_menu_relabels_in_place() -> void:
	if not ready_to_walk():
		return
	var option: MenuOption = MenuOption.make(0, TextRef.ui("sea.information"))
	option.note = TextRef.ui("pub.waitress_price", [10])
	var options: Array[MenuOption] = [option]
	var menu: MenuSpec = MenuSpec.make(&"test.locale", options)
	menu.title = TextRef.ui("sea.information")
	await _locale("zh_hans")
	main.ui.choose(menu)
	await get_tree().process_frame
	assert_eq(main.ui._buttons[0].text, "情报")
	await _locale("zh_hant")
	assert_eq(main.ui._buttons[0].text, "情報", "开着的菜单按钮当场换字")
	assert_eq(main.ui._title.text, "情報", "标题同步")
	var note: String = main.ui._buttons[0].get_meta(&"note_text", "")
	assert_true(note.contains("金幣"), "附注同步：" + note)
	var back: Button = null
	for child: Node in main.ui._list.get_children():
		if child is Button and not main.ui._buttons.has(child):
			back = child
	assert_eq(back.text, main.ui.label(TextRef.ui("common.back")))
	main.ui.submit(Choice.answer(0))
	await _locale("zh_hans")


## HD 设施行：附注与靠右金额是子控件，换字后不能写回名字里。
func test_row_note_and_amount_stay_in_their_labels() -> void:
	if not ready_to_walk():
		return
	var button: Button = Button.new()
	add_child_autofree(button)
	var note: Label = Label.new()
	note.name = "Note"
	button.add_child(note)
	var option: MenuOption = MenuOption.make(0, TextRef.ui("sea.information"))
	option.note = TextRef.ui("pub.waitress_price", [10])
	MenuRelabel._row(main.ui, button, option)
	assert_eq(button.text, "情报")
	assert_eq(note.text, main.ui.label(option.note))
	var amount: Label = Label.new()
	add_child_autofree(amount)
	assert_eq(MenuRelabel._split_amount("胡椒　120", amount), "胡椒", "名字里没有金额")
	assert_eq(amount.text, "120", "金额留在靠右的标签")
	assert_eq(MenuRelabel._split_amount("胡椒　120", null), "胡椒　120", "没有金额标签时不拆")
