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
	host.text_service = TextService.load_from("res://content/text")
	var value: TextRef = TextRef.ui("common.yes")
	var sailing: PackedStringArray = host.info_dossier._split({"key": &"nav_exp", "value": value})
	var fighting: PackedStringArray = host.info_dossier._split(
		{"key": &"battle_exp", "value": value}
	)
	assert_eq(sailing[0], "航海经验")
	assert_eq(fighting[0], "战斗经验")
