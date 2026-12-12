# 需求：A2-1 选目标卡（#1303）   验收：无（线 2 查出的回归）
# 出处：目标卡 fit() 先于 set_art() 时，取到的是默认主题里共用的 PanelContainer 框体并原地改边距，
# 同进程之后所有没自设主题的 PanelContainer 内边距都变成 40/6/26/6，海战菜单焦点行不再整行可见（rc174）。
extends GutTest


func _default_margins() -> Array[float]:
	var box: StyleBox = ThemeDB.get_default_theme().get_stylebox(&"panel", &"PanelContainer")
	var result: Array[float] = []
	for side: int in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		result.append(box.get_content_margin(side))
	return result


func test_fit_before_art_leaves_default_panel_alone() -> void:
	var before: Array[float] = _default_margins()
	var card: HdBattleTargetCard = HdBattleTargetCard.new()
	add_child_autofree(card)
	card.fit(1.0)
	assert_eq(_default_margins(), before, "fit 不改默认主题的 PanelContainer 框体")
	var plain: PanelContainer = PanelContainer.new()
	add_child_autofree(plain)
	var box: StyleBox = plain.get_theme_stylebox(&"panel")
	assert_eq(box.get_content_margin(SIDE_LEFT), before[0], "别的面板内边距不受影响")
	assert_eq(card.get_theme_stylebox(&"panel").get_content_margin(SIDE_TOP), 26.0, "卡片自己的边距生效")
	assert_eq(
		card.action_row.get_theme_stylebox(&"panel").get_content_margin(SIDE_LEFT),
		40.0,
		"动作行自己的边距生效"
	)
