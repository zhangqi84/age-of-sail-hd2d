# 验收：无（菜单盘点改动点 C，用户 2026-11-05 定信息窗版式 B）
extends GutTest


func test_split_row_separates_label_and_value() -> void:
	assert_eq(InfoDossierView.split_row("统御力 78"), PackedStringArray(["统御力", "78"]))
	assert_eq(InfoDossierView.split_row("年龄: 18岁"), PackedStringArray(["年龄", "18岁"]))
	assert_eq(InfoDossierView.split_row("耐久度   80/ 80"), PackedStringArray(["耐久度", "80 / 80"]))
	assert_eq(InfoDossierView.split_row("统御力　78"), PackedStringArray(["统御力", "78"]), "全角空格")
	assert_eq(InfoDossierView.split_row("提督"), PackedStringArray(["提督", ""]), "没有数值的行整句当标签")


func test_two_experience_rows_say_which_is_which() -> void:
	var host: GameUi = GameUi.new()
	add_child_autofree(host)
	await wait_process_frames(2)
	host.text_service = TextService.load_from("res://content/text")
	var value: TextRef = TextRef.ui("common.yes")
	var sailing: PackedStringArray = host.info_dossier._split({"key": &"nav_exp", "value": value})
	var fighting: PackedStringArray = host.info_dossier._split(
		{"key": &"battle_exp", "value": value}
	)
	assert_eq(sailing[0], "航海经验")
	assert_eq(fighting[0], "战斗经验")


func test_detail_hints_and_nearest_enabled_fallback() -> void:
	var host: GameUi = GameUi.new()
	add_child_autofree(host)
	await wait_process_frames(2)
	host.text_service = TextService.load_from("res://content/text")
	for key: String in ["", "goal.switch_person", "goal.switch_ship"]:
		var rows: Array = HdKeyHints.detail_sets(host, key)[&"keyboard"]
		assert_eq(rows.size(), 2 if key.is_empty() else 3)
		assert_false(str(rows).contains("选择"))
		assert_eq(str(rows[-2][2]), "收起")
	var menu: PickListSpec = PickListSpec.new()
	for value: int in [9, 4, 13, 20]:
		menu.options.append(MenuOption.make(value, null))
	var cursor: MenuSpec.Cursor = MenuSpec.Cursor.new()
	cursor.remember(menu, 13)
	menu.options.remove_at(2)
	cursor.restore(menu)
	assert_eq(menu.focus_value, 20)
	menu.options[2].enabled = false
	cursor.restore(menu)
	assert_eq(menu.initial_focus, 4)
	menu.options.clear()
	cursor.restore(menu)
	assert_eq(menu.focus_value, -1)
