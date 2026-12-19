# 验收：无（A2 城市 06、09、12、16 定稿帧；主导 2026-11-11 转达用户批准还原计划）
# 港内子菜单换羊皮纸：纸面板、卷轴标题写根层命令名、行高 60、深墨字，摆在命令列左侧；
# 设施菜单与海上子菜单不受影响；收起命令列时标题清空。
extends HdReleaseTest

var host: GameUi
var saved: Array = []


func before_each() -> void:
	screen = Vector2i(1920, 1080)
	await super.before_each()
	saved = [
		HdMenuLayout.art,
		HdMenuLayout.anchor,
		HdMenuLayout.bottom_align,
		HdMenuLayout.row_height,
		HdMenuLayout.port_title,
	]
	HdMenuLayout.art = ArtResolver.new()
	HdMenuLayout.anchor = Rect2(1200, 128, 360, 800)
	HdMenuLayout.bottom_align = true
	HdMenuLayout.row_height = 60.0
	HdMenuLayout.port_title = "情报"
	host = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")


func after_each() -> void:
	if host.active:
		host.release_for_quit()
	HdMenuLayout.art = saved[0]
	HdMenuLayout.anchor = saved[1]
	HdMenuLayout.bottom_align = saved[2]
	HdMenuLayout.row_height = saved[3]
	HdMenuLayout.port_title = saved[4]
	await super.after_each()


func _open(key: StringName, count: int) -> void:
	var options: Array[MenuOption] = []
	for index: int in count:
		options.append(MenuOption.make(index, TextRef.ui("common.yes")))
	var task: Callable = func() -> void: await host.choose(MenuSpec.make(key, options))
	task.call()
	await wait_process_frames(3)


func test_port_submenu_is_parchment_with_scroll_title() -> void:
	await _open(&"fleet.information", 10)
	assert_true(host._panel.get_theme_stylebox(&"panel") is StyleBoxTexture, "纸面板")
	assert_true(host._title.visible, "顶上卷轴标题")
	assert_eq(host._title.text, "情报", "写根层命令名")
	var row: Button = host._buttons[0]
	assert_eq(row.get_theme_color(&"font_color"), ParchmentSkin.INK)
	assert_eq(row.get_theme_color(&"font_focus_color"), ParchmentSkin.INK, "选中行仍深墨")
	assert_true(row.get_theme_stylebox(&"normal") is StyleBoxEmpty, "普通行不画底")
	assert_almost_eq(row.size.y, 60.0, 1.0, "行高 60")


func test_port_submenu_sits_left_of_root_column() -> void:
	await _open(&"fleet.information", 3)
	var rect: Rect2 = host._panel.get_global_rect()
	assert_lte(rect.end.x, 1576.0, "不压右侧命令列")
	assert_gt(rect.position.x, 960.0, "在右半边")
	assert_almost_eq(rect.end.y, 928.0, 2.0, "底边对齐命令列")


func test_no_title_without_root_command() -> void:
	HdMenuLayout.port_title = ""
	await _open(&"fleet.information", 3)
	assert_false(host._title.visible)
	assert_true(host._panel.get_theme_stylebox(&"panel") is StyleBoxTexture)


func test_sea_submenu_unchanged() -> void:
	HdMenuLayout.bottom_align = false
	HdMenuLayout.anchor = Rect2(288, 40, 356, 790)
	await _open(&"fleet.information", 3)
	assert_ne(host._title.text, "情报", "海上不写港内根层命令名")
	assert_false(host._panel.get_theme_stylebox(&"panel") is StyleBoxTexture, "海上不换纸")
	assert_ne(host._buttons[0].get_theme_color(&"font_color"), ParchmentSkin.INK)


func test_hud_sets_and_clears_port_title() -> void:
	var hud: GameHud = GameHud.new()
	add_child_autofree(hud)
	hud.set_skin(Theme.new(), ArtResolver.new())
	hud.set_labels(["情报", "人事", "舰队", "指令", "随身物", "系统"] as Array[String], false, "菜单")
	hud.set_phase(GameFlow.Phase.PORT)
	hud.set_menu_open(true)
	await wait_process_frames(1)
	hud._command_pressed(1)
	assert_eq(HdMenuLayout.port_title, hud.command_buttons[1].text)
	hud.set_menu_open(false)
	assert_eq(HdMenuLayout.port_title, "")


func _rations() -> InfoPanelSpec:
	var spec: InfoPanelSpec = InfoPanelSpec.new()
	spec.id = &"city.sidebar.rations"
	spec.title = TextRef.ui("common.yes")
	var fields: Array[Dictionary] = []
	for base: int in [RationFlow.SET_WATER, RationFlow.SET_FOOD]:
		var step: int = 0 if base == RationFlow.SET_WATER else 2
		(
			fields
			. append(
				{
					"label": TextRef.ui("common.yes"),
					"value": TextRef.ui("common.yes"),
					"minus": step,
					"plus": step + 1,
					"set": base,
					"current": 50 if base == RationFlow.SET_WATER else 80,
					"presets": RationFlow.PRESETS,
				}
			)
		)
	spec.fields.assign(fields)
	for value: int in 4:
		spec.options.append(MenuOption.make(value, TextRef.ui("common.yes")))
	return spec


# A2 城市 12：港内配给面板换羊皮纸，行首图标、深墨数量、预设档写“半量”“正常”，居中并让开底边提示；
# 滑条保留（RC-276）。
func test_port_rations_on_parchment() -> void:
	var spec: InfoPanelSpec = _rations()
	var task: Callable = func() -> void: await host.choose(spec)
	task.call()
	await wait_process_frames(3)
	var info: HdArchiveSheet = A3Screens.of(host).duty.sheet
	assert_true(info.paper.get_theme_stylebox(&"panel") is StyleBoxTexture, "纸面板")
	assert_eq(
		(
			info
			. find_children("*", "TextureRect", false, false)
			. filter(func(node: Node) -> bool: return String(node.name).begins_with("RowIcon"))
			. size()
		),
		2,
		"淡水、粮食行首图标"
	)
	var half: Button = info.find_child("preset_%d" % (RationFlow.SET_WATER + 50), true, false)
	assert_eq(half.text, "半量", "预设档写成半量")
	var slider: HSlider = info.find_children("*", "HSlider", true, false)[0] as HSlider
	assert_true(slider.visible, "RC-276：港内仍能拖滑条直接设值")
	var rect: Rect2 = info.paper.get_global_rect()
	assert_lte(rect.end.x, 1576.0, "不压命令列")
	assert_false(rect.intersects(info.hints.get_global_rect()), "提示条独立")
	assert_true(rect.encloses(info.back.get_global_rect()), "纸面返回常驻")


# A2 城市 09：从子菜单再往下的选船菜单是叶子，摆在子菜单左侧、底边对齐；确认稿的选船表不放卷轴标题。
func test_leaf_menu_sits_left_of_submenu_with_own_title() -> void:
	var options: Array[MenuOption] = []
	for index: int in 3:
		options.append(MenuOption.make(index, TextRef.ui("common.yes")))
	var menu: MenuSpec = MenuSpec.make(&"city.sidebar.scrap.ship", options)
	menu.title = TextRef.ui("common.no")
	var task: Callable = func() -> void: await host.choose(menu)
	task.call()
	await wait_process_frames(3)
	assert_false(host._title.visible, "选船表不放卷轴标题（表头条在最上面）")
	var footer: Label = host._menu_column.get_node_or_null(^"HdSubFooter") as Label
	assert_not_null(footer, "底边说明")
	assert_eq(footer.text, host.label(TextRef.ui("fleet.scrap_footer")))
	var rect: Rect2 = host._panel.get_global_rect()
	assert_lte(rect.end.x, 1200.0 - HdSubPanel.GAP + 1.0, "在子菜单左侧")
	assert_almost_eq(rect.end.y, 928.0, 2.0, "底边对齐")
	assert_true(host._panel.get_theme_stylebox(&"panel") is StyleBoxTexture)


# A2 城市 09：选船表船名后分列船型、耐久、水手，列表上方有表头。
func test_scrap_ship_leaf_has_columns_and_header() -> void:
	var option: MenuOption = MenuOption.make(1, TextRef.ui("common.yes"))
	option.cells = [
		TextRef.ui("fleet.ship_cell.unknown"),
		TextRef.ui("fleet.ship_cell.durability", [70, 80]),
		TextRef.ui("fleet.ship_cell.count", [18]),
	]
	var menu: MenuSpec = MenuSpec.make(&"city.sidebar.scrap.ship", [option] as Array[MenuOption])
	var task: Callable = func() -> void: await host.choose(menu)
	task.call()
	await wait_process_frames(3)
	var cells: Node = host._buttons[0].get_node_or_null(^"Cells")
	assert_not_null(cells, "名字后分列")
	assert_eq(cells.get_child_count(), 3)
	assert_eq((cells.get_child(1) as Label).text, "70/80")
	var header: Control = host._menu_column.get_node_or_null(^"HdCellHeader") as Control
	assert_not_null(header, "表头")
	assert_not_null(header.get_node_or_null(^"Bar"), "表头条")
	# 主导 11-12：列距照确认稿（船型、耐久、水手各列左缘相对名字 185、365、475）。
	var k: float = UiScale.factor / 1.5
	var name_x: float = host._buttons[0].global_position.x + HdRowCells.name_left()
	var fixed: Array = HdRowCells.COLUMNS["city.sidebar.scrap.ship"]
	for index: int in 3:
		var at: float = (cells.get_child(index) as Control).global_position.x - name_x
		var want: float = fixed[index]
		assert_almost_eq(at, want * k, 2.0, "第 %d 列左缘" % (index + 1))
	# 选中行是浅底金线框（同悬停），不是菜单的实心金底。
	assert_eq(
		host._buttons[0].get_theme_stylebox(&"focus"), host._buttons[0].get_theme_stylebox(&"hover")
	)


# A2 城市 16：港内存档列表换羊皮纸，不压暗、不画页签，摆在子菜单左侧、底边对齐。
func test_port_save_list_on_parchment_beside_submenu() -> void:
	var spec: SaveMenuSpec = SaveMenuSpec.new()
	spec.id = &"app.save"
	spec.title = TextRef.ui("common.yes")
	for index: int in 4:
		spec.options.append(MenuOption.make(index, TextRef.ui("save.empty_slot", ["%d" % index])))
		spec.slots.append(SaveSlotStatus.new())
	var task: Callable = func() -> void: await host.choose(spec)
	task.call()
	await wait_process_frames(4)
	assert_true(HdSaveLayout.paper())
	assert_true(host._panel.get_theme_stylebox(&"panel") is StyleBoxTexture, "纸面板")
	var dim: Control = host._root.get_node_or_null(^"HdDim") as Control
	assert_true(dim == null or not dim.visible, "港内不压暗")
	var tabs: Control = host._menu_column.get_node_or_null(^"HdSaveTabs") as Control
	assert_true(tabs == null or not tabs.visible, "不画页签")
	var rect: Rect2 = host._panel.get_global_rect()
	assert_lte(rect.end.x, 1200.0 - HdSubPanel.GAP + 1.0, "在子菜单左侧")
	assert_almost_eq(rect.end.y, 928.0, 2.0, "底边对齐")
	# 原型 16 一屏四行整行（两行字加缩略图）。
	assert_eq(host._slot_list.rows_per_page, HdSaveLayout.PAPER_ROWS, "一屏整行数")
	var shown: int = 0
	for button: Button in host._slot_list._all_buttons:
		if button.is_visible_in_tree():
			shown += 1
		# 行高与行距同一取整：1280 档 104×2/3 不取整时末行多出小数像素被当成半行藏掉。
		assert_eq(int(button.custom_minimum_size.y), host._slot_list._pitch, "行高等于行距")
	assert_eq(shown, 4, "四个槽都在画面上")


# A2 城市 07：目标在本港海港地图上时 HUD 记下，点目标条走海港地图；没有目标时不记。
func test_hud_goal_on_map_flag() -> void:
	var hud: GameHud = GameHud.new()
	add_child_autofree(hud)
	hud.set_skin(Theme.new(), ArtResolver.new())
	var word: Callable = func(ref: TextRef) -> String: return String(ref.id)
	hud.set_goal(word, TextRef.ui("goal.sample"), true)
	assert_true(hud.goal_on_map)
	hud.set_goal(word, null, true)
	assert_false(hud.goal_on_map, "没有目标时不跳地图")


# A2（主导 11-12 定②）：港内命令列展开／收起时 HUD 发 menu_toggled，只通知开关状态。
func test_hud_menu_toggled_signal() -> void:
	var hud: GameHud = GameHud.new()
	add_child_autofree(hud)
	hud.set_skin(Theme.new(), ArtResolver.new())
	watch_signals(hud)
	hud.set_menu_open(true)
	assert_signal_emitted_with_parameters(hud, "menu_toggled", [true])
	hud.set_menu_open(false)
	assert_signal_emitted_with_parameters(hud, "menu_toggled", [false])


func _city_hud() -> GameHud:
	var hud: GameHud = GameHud.new()
	add_child_autofree(hud)
	hud.set_skin(Theme.new(), ArtResolver.new())
	hud.set_labels(["情报", "人事", "舰队", "指令", "随身物", "系统"] as Array[String], true, "菜单")
	hud.set_phase(GameFlow.Phase.PORT)
	# 与组合根同一接法（GameUiCoordinator.configure）。
	hud.city_menu.busy = func() -> bool: return host.active
	# 用 set 接：还原修复（没有这两个回调）时用例照样能跑，按行为判失败。
	hud.city_menu.set(&"submenu", func() -> bool: return host.active and host._cancel)
	hud.city_menu.set(&"back", host.cancel)
	hud.set_goal(host.label, null)
	return hud


## RC-293（台账）：命令列打开子菜单后，底边提示条不消失，右键／Esc／B 写“返回”；回到根层写“收起”。
func test_hints_stay_in_city_submenu() -> void:
	var hud: GameHud = _city_hud()
	hud.set_menu_open(true)
	await wait_process_frames(2)
	var close: String = host.label(TextRef.ui("hud.hint.close"))
	var back: String = host.label(TextRef.ui("preferences.hint.back"))
	assert_true(hud.key_hints.visible, "根层有提示条")
	assert_eq(_last_action(hud), close, "根层右键收起")
	await _open(&"fleet.information", 3)
	await wait_process_frames(2)
	assert_true(hud.key_hints.visible, "子菜单里提示条仍在")
	assert_false(hud.key_hints.items().is_empty(), "提示条有内容")
	assert_eq(_last_action(hud), back, "子菜单里右键返回")
	host.cancel()
	await wait_process_frames(3)
	assert_eq(_last_action(hud), close, "回到根层又写收起")


func _last_action(hud: GameHud) -> String:
	var list: Array = hud.key_hints.items()
	if list.is_empty():
		return ""
	var last: Array = list[list.size() - 1]
	return str(last[2])


## RC-291（台账）：情报、系统等子菜单（含下一层）开着时点锚钮，命令列和各层子菜单一起收起，能继续行走。
func test_anchor_closes_nested_submenus() -> void:
	var hud: GameHud = _city_hud()
	hud.set_menu_open(true)
	var trail: Array[String] = []
	var options: Array[MenuOption] = []
	for index: int in 3:
		options.append(MenuOption.make(index, TextRef.ui("common.yes")))
	# 子菜单选一项进下一层，下一层取消后流程回到子菜单（原版逐级返回）。
	var flow: Callable = func() -> void:
		var parent: Choice = await host.choose(MenuSpec.make(&"fleet.information", options))
		trail.append("parent:%s" % parent.cancelled)
		if parent.cancelled:
			return
		var leaf: Choice = await host.choose(MenuSpec.make(&"fleet.information", options))
		trail.append("leaf:%s" % leaf.cancelled)
		var again: Choice = await host.choose(MenuSpec.make(&"fleet.information", options))
		trail.append("again:%s" % again.cancelled)
	flow.call()
	await wait_process_frames(3)
	host.submit(Choice.answer(0))
	await wait_process_frames(3)
	assert_true(host.active, "第二层子菜单开着")
	# 点锚钮（入口按钮）：命令列收起。
	await RealInput.press(self, hud.city_menu.button)
	await wait_process_frames(10)
	assert_false(hud.city_menu.open, "命令列收起")
	assert_false(host.active, "各层子菜单都退掉")
	assert_eq(trail, ["parent:false", "leaf:true", "again:true"] as Array[String], "逐级取消")
	await wait_process_frames(40)
	assert_false(host.active, "之后不再追退")


## RC-291 复测（RC11）：城内“系统→取出存档”读档后，流程直接进码头；港内子菜单留下的快照不能跟进设施，
## 否则“系统”快照会随码头菜单的面板一起显示，浮在店员前面。
func test_port_ghost_released_in_facility_menu() -> void:
	await _open(&"fleet.information", 3)
	var stale: TextureRect = TextureRect.new()
	stale.name = HdNumberGhost.PORT_NAME
	host._panel.get_parent().add_child(stale)
	assert_not_null(HdNumberGhost.port_ghost(host), "前提：留着港内快照")
	host.release_for_quit()
	await get_tree().process_frame
	host.facility_view.open_facility(ArtResolver.new(), &"harbor", 0, "伦敦", "码头", "", 1)
	await _open(&"harbor.root", 3)
	assert_false(is_instance_valid(stale) and stale.is_inside_tree(), "进设施菜单时撤掉港内快照")
	host.facility_view.close_facility()
