# 验收：无（A2 共用件，城市 01、05 与海上 01 定稿帧；主导 2026-11-11 转达用户批准还原计划）
# 顶栏改羊皮纸细条、深墨字；港内命令列是羊皮纸面板，焦点行金底、字始终深墨；右下菜单钮展开时停在展开态；
# 底边操作提示条按设备换键帽、菜单与对白在场时让位、数秒后淡出；目标条、齿轮、提示条都报进占用区。
extends GutTest

var _hud: GameHud
var _size: Vector2i
var _busy: bool = false
var _gear: Button


func before_each() -> void:
	_size = get_tree().root.size
	GameInputActions.ensure()
	get_tree().root.size = Vector2i(1920, 1080)
	UiScale.configure(1.0, 100, Vector2(1920, 1080))
	_hud = GameHud.new()
	add_child_autofree(_hud)
	_hud.set_skin(Theme.new(), ArtResolver.new())
	_hud.set_labels(["情报", "人事", "指令", "行动"] as Array[String], false, "菜单（Esc）")
	_hud.city_menu.busy = func() -> bool: return _busy
	_gear = Button.new()
	add_child_autofree(_gear)
	_gear.position = Vector2(1840, 16)
	_gear.size = Vector2(64, 64)
	_hud.gear = func() -> Control: return _gear
	_hud.set_goal(_word, TextRef.ui("goal.sample"))
	_hud.set_phase(GameFlow.Phase.PORT)
	await wait_process_frames(2)


func after_each() -> void:
	get_tree().root.size = _size
	UiScale.configure(1.0, 100)
	_busy = false
	await wait_process_frames(1)


func _word(ref: TextRef) -> String:
	return String(ref.id)


func test_top_bar_is_parchment_with_dark_ink() -> void:
	var bar: HdTopBar = _hud.top_bar
	assert_true(bar.parchment, "城市、海上顶栏是羊皮纸")
	assert_eq(bar.ink(), ParchmentSkin.INK, "羊皮纸上深墨字")
	_hud.set_status("里斯本", ["1522年5月17日 08:00", "0 金币"] as Array[String])
	await wait_process_frames(1)
	assert_eq(bar.left_label.get_theme_color(&"font_color"), ParchmentSkin.INK)
	for label: Label in bar.right_labels:
		assert_eq(label.get_theme_color(&"font_color"), ParchmentSkin.INK)


func test_facility_top_bar_stays_gold_line() -> void:
	var bar: HdTopBar = HdTopBar.new()
	add_child_autofree(bar)
	bar.set_art(ArtResolver.new())
	assert_false(bar.parchment, "设施、海战顶栏不随 A2 改")
	assert_eq(bar.ink(), UiSkinHd.CREAM)


func test_city_column_is_parchment_rows_with_dark_ink() -> void:
	_hud.set_menu_open(true)
	await wait_process_frames(2)
	var panel: StyleBox = _hud.command_panel.get_theme_stylebox(&"panel")
	assert_true(panel is StyleBoxTexture, "命令列是羊皮纸面板")
	var first: Button = _hud.command_buttons[1]
	assert_true(first.has_focus(), "唤出时焦点落到第一个可用命令（情报灰掉）")
	var focus: StyleBox = first.get_theme_stylebox(&"focus")
	var normal: StyleBox = first.get_theme_stylebox(&"normal")
	assert_true(focus is StyleBoxTexture, "焦点行用选中金底")
	assert_true(normal is StyleBoxEmpty, "普通行不另画底")
	assert_eq(first.get_theme_color(&"font_focus_color"), ParchmentSkin.INK, "选中行仍是深墨字")
	assert_eq(first.get_theme_color(&"font_color"), ParchmentSkin.INK)
	assert_eq(_hud.command_buttons[0].get_theme_color(&"font_disabled_color"), ParchmentSkin.OFF)


func test_menu_button_stays_in_open_look_while_open() -> void:
	var button: Button = _hud.city_menu.button
	var idle: StyleBox = button.get_theme_stylebox(&"normal")
	var pressed: StyleBox = button.get_theme_stylebox(&"pressed")
	var opened: Texture2D = UiSkinHd.icon(ArtResolver.new(), "open", "menu_button")
	_hud.set_menu_open(true)
	await wait_process_frames(1)
	var shown: StyleBox = button.get_theme_stylebox(&"normal")
	assert_ne(shown, idle, "展开时不再是平时态")
	assert_same(button.get_theme_stylebox(&"hover"), shown, "悬停也停在展开态")
	if opened != null:
		# 切图每次按倍率另生成一张，比不了同一对象：只确认用的不是按下态那张。
		assert_ne(shown, pressed, "有 menu_button.open 切图时用它，不借按下态")
	else:
		assert_same(shown, pressed, "缺 open 切图时用按下态")
	_hud.set_menu_open(false)
	await wait_process_frames(1)
	assert_same(button.get_theme_stylebox(&"normal"), idle, "收起后恢复")


func test_hints_follow_device_and_menu_state() -> void:
	var hints: HdKeyHints = _hud.key_hints
	assert_false(hints.visible, "走路时底边不再常驻提示（用户 11-24）")
	_hud.set_device(&"keyboard")
	assert_false(hints.visible, "换设备也不出")
	_hud.set_menu_open(true)
	await wait_process_frames(1)
	assert_true(hints.visible, "命令列展开时有提示")
	var caps: Array[Node] = hints.find_children("Keycap", "", true, false)
	assert_eq(caps.size(), 3, "键盘用 ↑↓、Enter、Esc 键帽")
	assert_eq(hints.items().size(), 3, "展开时 选择 / 确定 / 收起")
	assert_eq(str(hints.items()[2][2]), "ui:hud.hint.close")
	_hud.set_device(&"controller")
	assert_eq(str(hints.items()[1][0]), "a")
	_busy = true
	await wait_process_frames(2)
	assert_false(hints.visible, "菜单、对白在场时让位")
	_busy = false
	await wait_process_frames(2)
	assert_true(hints.visible, "让位结束后回来")


func test_hints_sit_bottom_center_and_fade() -> void:
	_hud.set_menu_open(true)
	await wait_process_frames(1)
	var hints: HdKeyHints = _hud.key_hints
	var view: Rect2 = DisplayLayout.safe_rect(get_viewport().get_visible_rect().size)
	var rect: Rect2 = hints.get_global_rect()
	assert_almost_eq(rect.get_center().x, view.get_center().x, 1.0, "水平居中")
	assert_gt(rect.position.y, view.size.y * 0.85, "贴底边")
	assert_true(view.encloses(rect))
	hints._process(HdKeyHints.HOLD + HdKeyHints.FADE + 0.1)
	assert_eq(hints.modulate.a, 0.0, "停留数秒后淡出")
	_hud.set_device(&"keyboard")
	assert_eq(hints.modulate.a, 1.0, "换设备再亮")


func test_occupied_rects_include_goal_gear_and_hints() -> void:
	_hud.set_menu_open(true)
	await wait_process_frames(1)
	var rects: Array[Rect2] = _hud.occupied_rects()
	assert_has(rects, _hud.goal_strip.get_global_rect(), "目标条")
	assert_has(rects, _gear.get_global_rect(), "齿轮")
	assert_has(rects, _hud.key_hints.get_global_rect(), "底边提示条")
	_hud.key_hints._process(HdKeyHints.HOLD + HdKeyHints.FADE + 0.1)
	assert_does_not_have(_hud.occupied_rects(), _hud.key_hints.get_global_rect(), "淡出后不占")
