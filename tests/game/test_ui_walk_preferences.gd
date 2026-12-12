# 需求：REQ-M13-HELP   验收：ACC-M13-HELP、ACC-X-DEVICE
# P0 界面可达性走查（主导 2026-10-26 派单）：HD 标题画面打开设置页（鼠标点齿轮、键盘按 F12），
# 四个分页逐页走，每个设置项按到转一圈回原值，再进按键设置、帮助（翻到最后一页）各自退出，最后关掉设置页回到标题菜单。
# 键盘只用移焦点、确认、取消；鼠标只点控件。检查面板能开能关、文字没有占位、关掉后标题菜单仍可操作。
extends UiWalkTest

## 循环项最多按这么多下回不到原值就算问题（语言、音量等选项最多 11 档）。
const CYCLE_LIMIT: int = 12
## 这些不是循环项，单独走。
const SPECIAL: Array[String] = ["InputBindings", "Help"]


func test_preferences_by_keyboard() -> void:
	await _walk(&"keyboard")


func test_preferences_by_mouse() -> void:
	await _walk(&"mouse")


func _walk(device: StringName) -> void:
	if not ready_to_walk():
		return
	session.phase = GameFlow.Phase.TITLE
	var walker: UiWalker = UiWalker.new(main, get_tree(), device)
	var steps: Array[int] = [0]
	# 标题菜单第一次出现时走设置页，之后选“新游戏”结束标题流程。
	var policy: Callable = func(w: UiWalker) -> Dictionary:
		steps[0] += 1
		if steps[0] == 1:
			return {"op": UiWalker.CALL, "call": _walk_preferences.bind(w)}
		return {"op": UiWalker.PICK, "value": 1}
	var task: Callable = func() -> void: await TitleFlow.run(session, SaveEntryFlow.run)
	var ended: bool = await walker.run(task, policy)
	report(walker, device, ended)
	assert_eq(steps[0], 2, "%s 关掉设置页后标题菜单还能选" % device)


func _walk_preferences(w: UiWalker) -> void:
	var coordinator: GameUiCoordinator = main.presentation
	var panel: PreferencesPanel = coordinator.preferences_panel
	w.where = "设置页"
	if w.mode == &"mouse":
		await w.click(coordinator.preference_button)
	else:
		await w.raw_key(KEY_F12)
	if not panel.visible:
		w.issue("设置页打不开")
		return
	w.check_tree("设置页", panel)
	# §6.13.1：四个分页逐页走；鼠标点页签，键盘按 E 翻页。
	for page: int in PreferencesPanel.PAGES.size():
		if page > 0:
			if w.mode == &"mouse":
				await w.click(panel._tabs[page])
			else:
				await w.raw_key(KEY_E)
		if panel.page != page:
			w.issue("翻不到第 %d 页" % (page + 1))
			return
		w.check_tree("设置页", panel)
		var count: int = _rows(panel).size()
		for index: int in count:
			var rows: Array[Button] = _rows(panel)
			if index >= rows.size():
				break
			var row: Button = rows[index]
			if row.name in SPECIAL or row.disabled:
				continue
			await _cycle(w, panel, index)
	await _walk_bindings(w, panel)
	await _walk_help(w, coordinator, panel)
	w.where = "设置页"
	if w.mode == &"mouse":
		await w.click(panel.back_button())
	else:
		await w.key(&"app_cancel")
	if panel.visible:
		w.issue("设置页关不掉")
	if not main.ui.active:
		w.issue("关掉设置页后标题菜单没有恢复")


## 第 index 行按到转一圈回到原文字。
func _cycle(w: UiWalker, panel: PreferencesPanel, index: int) -> void:
	var original: String = _rows(panel)[index].text
	w.where = "设置页/%s" % original
	for press: int in CYCLE_LIMIT:
		var rows: Array[Button] = _rows(panel)
		if index >= rows.size():
			w.issue("按下后这一行不见了")
			return
		var track: Node = rows[index].get_node_or_null(^"SettingsRow/Value/Track")
		var title: Control = rows[index].get_node_or_null(^"SettingsRow/Name") as Control
		if w.mode == &"mouse" and track != null and title != null:
			# RC-279：音量、刻度条自己接鼠标（点哪调到哪）；整行循环改点左边的名字。
			await w.click(title)
		else:
			await w.press(rows[index])
		rows = _rows(panel)
		if not panel.visible:
			w.issue("按设置项后设置页自己关了")
			await _reopen(w)
			return
		if index < rows.size():
			w.check_tree("设置项", rows[index])
			if rows[index].text == original:
				return
	w.issue("按 %d 下回不到原值" % CYCLE_LIMIT)


func _walk_bindings(w: UiWalker, panel: PreferencesPanel) -> void:
	w.where = "设置页/按键设置"
	var button: Button = panel.find_child("InputBindings", true, false) as Button
	if button == null:
		w.issue("没有按键设置入口")
		return
	await w.press(button)
	# 整屏的 HdBindingPage（A4）。
	var bindings: Control = panel.find_child("HdBindingPage", true, false) as Control
	var done: StringName = &"_back"
	if bindings == null or not bindings.visible:
		w.issue("按键设置打不开")
		return
	w.check_tree("按键设置", bindings)
	if w.mode == &"mouse":
		var leave: Button = bindings.get(done)
		await w.click(leave)
	else:
		await w.key(&"app_cancel")
	if bindings.visible:
		w.issue("按键设置关不掉")
	if not panel.visible:
		w.issue("关掉按键设置后设置页也关了")


func _walk_help(w: UiWalker, coordinator: GameUiCoordinator, panel: PreferencesPanel) -> void:
	w.where = "设置页/帮助"
	var button: Button = panel.find_child("Help", true, false) as Button
	await w.press(button)
	var help: ModernHelp = coordinator.help_panel
	if not help.visible:
		w.issue("帮助打不开")
		return
	for page: int in 8:
		w.check_tree("帮助", help)
		if w.mode == &"mouse":
			if help._next.disabled or not help._next.is_visible_in_tree():
				break
			await w.click(help._next)
		else:
			await w.key(&"app_page_down")
	if w.mode == &"mouse":
		await w.click(help._done)
	else:
		await w.key(&"app_cancel")
	if help.visible:
		w.issue("帮助关不掉")
	if not panel.visible:
		w.issue("关掉帮助后没有回到设置页")
		await _reopen(w)


func _reopen(w: UiWalker) -> void:
	var coordinator: GameUiCoordinator = main.presentation
	if not coordinator.preferences_panel.visible:
		await w.raw_key(KEY_F12)


func _rows(panel: PreferencesPanel) -> Array[Button]:
	var result: Array[Button] = []
	for child: Node in panel._column.get_children():
		if child is Button and (child as Button).is_visible_in_tree():
			result.append(child as Button)
	return result
