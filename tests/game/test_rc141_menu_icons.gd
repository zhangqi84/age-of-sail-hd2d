# 验收：无（RC-141：交易所菜单买进、卖出有图标，投资、物价没有，一列里不齐）
# 一列选项的图标要么全有、要么全无：缺一项就整列留透明占位，全部交图的菜单照常显示。
# 2026-10-31 第八批图标交齐后，设施菜单里已没有缺图的列：回退规则改用构造的按钮行验证。
extends GutTest


func after_each() -> void:
	UiScale.configure(1.0, 100)


func _rows(facility: StringName) -> Array[Button]:
	var rows: Array[Button] = []
	var commands: Array = FacilityMenuFlow.COMMANDS[facility]
	var art: ArtResolver = ArtResolver.new()
	for index: int in commands.size():
		var button: Button = Button.new()
		button.text = "命令"
		button.set_meta(
			&"option",
			MenuOption.make(index, TextRef.ui("facility.%s.%s" % [facility, commands[index]]))
		)
		UiSkinHd.dress_row(button, StringName("facility." + facility), art)
		rows.append(button)
	return rows


func _blank_count(rows: Array[Button]) -> int:
	var count: int = 0
	for button: Button in rows:
		if button.icon == UiSkinHd.blank_icon():
			count += 1
	return count


func _free(rows: Array[Button]) -> void:
	for button: Button in rows:
		button.free()


func test_partly_drawn_menu_falls_back_to_no_icons() -> void:
	UiScale.configure(1.0, 100, Vector2(1920, 1080))
	var rows: Array[Button] = _rows(&"market")
	rows[2].icon = UiSkinHd.blank_icon()
	rows[3].icon = UiSkinHd.blank_icon()
	assert_eq(_blank_count(rows), 2, "模拟投资、物价未交图")
	UiSkinHd.even_icons(rows)
	assert_eq(_blank_count(rows), 4, "整列留透明占位，行首对齐")
	_free(rows)


func test_rc141_menus_are_fully_drawn() -> void:
	UiScale.configure(1.0, 100, Vector2(1920, 1080))
	for facility: StringName in [&"market", &"shipyard", &"harbor", &"lodge", &"supply_port"]:
		var rows: Array[Button] = _rows(facility)
		UiSkinHd.even_icons(rows)
		assert_eq(_blank_count(rows), 0, "%s 各项都有图标（第八批交齐）" % facility)
		_free(rows)


func test_fully_drawn_menu_keeps_icons() -> void:
	UiScale.configure(1.0, 100, Vector2(1920, 1080))
	var rows: Array[Button] = _rows(&"pub")
	UiSkinHd.even_icons(rows)
	assert_eq(_blank_count(rows), 0, "酒馆六项都有图标")
	_free(rows)
