# 验收：无（11-02 审计缺口 #3：追加的台词一遇到菜单就被收起，女侍宝物提示 1018/1019 等看不到）
# 追加页（append_text，不等键）后紧接着开菜单或是/否窗：台词留在框里只读显示，确认键落到菜单上，
# 作答后才收起；直接 show_text 的下一句照常新开一页。键盘、鼠标都走一遍。
extends UiWalkTest


func _menu() -> MenuSpec:
	var options: Array[MenuOption] = [
		MenuOption.make(0, TextRef.ui("common.yes")), MenuOption.make(1, TextRef.ui("common.no"))
	]
	return MenuSpec.make(&"test.linger", options)


func _hint() -> TextRef:
	return PubText.message(1019, ["假面地图"])


func _walk(device: StringName, ask: StringName) -> void:
	var walker: UiWalker = UiWalker.new(main, get_tree(), device)
	var seen: Array = []
	var answers: Array[Choice] = []
	var task: Callable = func() -> void:
		await main.interaction.append_text(_hint())
		if ask == &"menu":
			answers.append(await main.interaction.choose(_menu()))
		else:
			answers.append(await main.interaction.confirm(TextRef.ui("common.yes")))
	var policy: Callable = func(_w: UiWalker) -> Dictionary:
		var box: GameTextBox = main.text_box
		for frame: int in 30:
			box.tick(1.0)
		seen.append_array([box.active, box.lingering, box.rendered, box._panel.visible])
		if ask == &"menu":
			return {"op": UiWalker.PICK, "value": 1}
		return {"op": UiWalker.YES}
	var ended: bool = await walker.run(task, policy)
	report(walker, device, ended)
	var hint: String = main.ui.label(_hint())
	assert_eq(seen.slice(0, 2), [true, true], "%s %s：追加页留着只读显示" % [device, ask])
	var shown: String = str(seen[2])
	var visible: bool = seen[3] == true
	assert_true(shown.contains(hint.substr(0, 4)), "台词还在框里：%s" % shown)
	assert_true(visible, "文字框可见")
	assert_eq(answers.size(), 1)
	if ask == &"menu":
		assert_eq(answers[0].value, 1, "%s 确认键落到菜单上" % device)
	else:
		assert_eq(answers[0].value, 1, "%s 是/否窗作答" % device)
	assert_false(main.text_box.active, "作答后收起")
	assert_false(main.text_box.lingering)


func test_keyboard_menu_keeps_appended_line() -> void:
	if ready_to_walk():
		await _walk(&"keyboard", &"menu")


func test_mouse_menu_keeps_appended_line() -> void:
	if ready_to_walk():
		await _walk(&"mouse", &"menu")


func test_keyboard_confirm_keeps_appended_line() -> void:
	if ready_to_walk():
		await _walk(&"keyboard", &"confirm")


## 留着的追加页不吃确认键；下一句 show_text 新开一页，不和旧页拼在一起。
func test_lingering_page_ignores_confirm_and_next_text_starts_fresh() -> void:
	var box: GameTextBox = GameTextBox.new()
	add_child_autofree(box)
	box.speed = 0
	var first: FormattedText = FormattedText.new()
	first.text = "这就是假面地图呀"
	box.append(first)
	box.tick(1.0)
	box.linger()
	assert_true(box.lingering)
	var key: InputEventAction = InputEventAction.new()
	key.action = &"app_confirm"
	key.pressed = true
	box._unhandled_input(key)
	assert_true(box.active, "只读页不收确认")
	box.dismiss()
	assert_false(box.lingering)
	var second: FormattedText = FormattedText.new()
	second.text = "下一句"
	box.append(second)
	box.tick(1.0)
	assert_eq(box.rendered, "下一句", "新开一页")
