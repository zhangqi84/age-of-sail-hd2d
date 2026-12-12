# 需求：REQ-M13-INPUT   验收：ACC-M13-INPUT、ACC-X-DEVICE
# 线4（ui-hd2d.md §6.8、§6.9）：HD 海战、单挑面板只按视图转来的只读状态画，作答经 command 交回视图；
# 动作词表与 CombatOverlay 相同；面板在第一次 show_state 前不显示。
extends HdReleaseTest

var _commands: Array = []
var _text: TextService


func before_each() -> void:
	_commands.clear()
	screen = Vector2i(1920, 1080)
	await super.before_each()


func after_each() -> void:
	await super.after_each()


func test_battle_hud_hidden_until_view_sends_state() -> void:
	var hud: HdBattleHud = _battle_hud()
	assert_false(hud.root.visible, "classic 视图不转发时面板不出现")
	assert_true(hud.rects().is_empty())
	assert_false(hud.is_waiting())
	hud.show_state(_battle_state(null))
	assert_true(hud.root.visible)
	assert_false(hud.command_panel.visible, "不等输入时不显示指令面板")
	assert_true(hud.own_panel.visible)
	assert_false(hud.enemy_panel.visible, "没有目标时隐藏敌舰栏")
	hud.show_state(null)
	assert_false(hud.root.visible)


func test_battle_hud_draws_state_fields() -> void:
	var hud: HdBattleHud = _battle_hud()
	var state: BattleHudState = _battle_state(_menu(&"combat.command", 5))
	state.enemy = _unit("黑鹰号", 30, 80)
	state.message = "炮击命中"
	hud.show_state(state)
	assert_eq(hud.top_bar.left_label.text, "海战 第3回合")
	assert_eq(hud.top_bar.right_labels[0].text, "风向 ↗　风力 4")
	assert_eq(hud.top_bar.right_labels[1].text, "我方 3 / 敌方 2")
	assert_eq(hud.own_panel.name_label.text, "圣玛丽亚号")
	assert_eq(hud.enemy_panel.name_label.text, "敌舰 黑鹰号")
	assert_eq(hud.own_panel.bars[0].value_label.text, "62/80")
	assert_eq(hud.own_panel.bars[2].value_label.text, "12", "炮门上限未知时只写数值")
	assert_eq(hud.message.text, "炮击命中")
	assert_true(hud.message.visible)
	assert_eq(hud.command_title.text, "指令")
	assert_eq(hud.buttons.size(), 5)
	assert_true(hud.is_waiting())


## RC-270：有友军援军时顶栏写“我方 8（友军 7）/ 敌方 6”。
func test_battle_hud_counts_allied_reinforcements() -> void:
	var hud: HdBattleHud = _battle_hud()
	var state: BattleHudState = _battle_state(_menu(&"combat.command", 5))
	state.own_ships = 8
	state.friend_ships = 7
	state.enemy_ships = 6
	hud.show_state(state)
	assert_eq(hud.top_bar.right_labels[1].text, "我方 8（友军 7）/ 敌方 6")


func test_battle_hud_layout_follows_design_rects() -> void:
	var hud: HdBattleHud = _battle_hud()
	var state: BattleHudState = _battle_state(_menu(&"combat.command", 5))
	state.enemy = _unit("黑鹰号", 30, 80)
	hud.show_state(state)
	await wait_process_frames(2)
	# 1920×1080 下设计稿像素即屏幕像素。
	assert_eq(hud.own_panel.position, Vector2(16, 784))
	assert_eq(hud.enemy_panel.position, Vector2(1392, 784))
	# 用户 11-16：顶边让到右上角齿轮下方 GAP 处（齿轮底 96 + 16 = 112），不再贴齿轮。
	assert_eq(hud.command_panel.position, Vector2(1662, 112))
	assert_eq(hud.command_panel.size.x, 250.0, "窄竖排宽 250")
	assert_eq(hud.command_panel.size.y, 473.0, "面板高 = 86 + 行数 × 73 + 22")
	assert_eq(hud.top_bar.size, Vector2(1920 - PreferenceGear.slot_width(), 56), "右上角让给偏好齿轮")
	assert_eq(hud.buttons[0].custom_minimum_size.y, 71.0, "行距 73，行高 71")
	assert_eq(hud.rects().size(), 4)


func test_battle_hud_command_goes_back_once_and_stops_waiting() -> void:
	var hud: HdBattleHud = _battle_hud()
	hud.show_state(_battle_state(_menu(&"combat.command", 3)))
	await RealInput.press(self, hud.buttons[1])
	await RealInput.press(self, hud.buttons[2])
	assert_eq(_commands, [[&"attack", 1]], "发出后停止接键，等视图下一次 show_state")
	assert_false(hud.is_waiting())


func test_disabled_option_and_paused_hud_send_nothing() -> void:
	var hud: HdBattleHud = _battle_hud()
	var menu: CombatHudMenu = _menu(&"combat.command", 3)
	menu.options[0].enabled = false
	hud.show_state(_battle_state(menu))
	assert_true(hud.buttons[0].disabled)
	hud.paused = true
	await RealInput.press(self, hud.buttons[1])
	assert_eq(_commands, [], "暂停时不作答")
	hud.paused = false
	await RealInput.press(self, hud.buttons[1])
	assert_eq(_commands, [[&"attack", 1]])


func test_grid_menu_keys_move_cursor_and_keep_waiting() -> void:
	var hud: HdBattleHud = _battle_hud()
	var menu: CombatHudMenu = _menu(&"combat.pick", 0)
	menu.grid = true
	hud.show_state(_battle_state(menu))
	hud._input(_key(KEY_RIGHT))
	hud._input(_key(KEY_UP))
	assert_true(hud.is_waiting(), "光标移动后仍等输入")
	hud._input(_key(KEY_ENTER))
	assert_eq(_commands, [[&"grid", 0x1c], [&"grid", 0x1e], [&"pick", 0]], "值同 CombatOverlay")
	assert_false(hud.is_waiting())


func test_keyboard_moves_focus_confirms_and_cancels() -> void:
	var hud: HdBattleHud = _battle_hud()
	hud.show_state(_battle_state(_menu(&"combat.command", 3)))
	await wait_process_frames(1)
	assert_true(hud.buttons[0].has_focus(), "第一项先得焦点")
	hud._input(_key(KEY_DOWN))
	assert_true(hud.buttons[1].has_focus())
	hud._input(_key(KEY_UP))
	hud._input(_key(KEY_UP))
	assert_true(hud.buttons[2].has_focus(), "上移到头后绕回末项")
	hud._input(_key(KEY_ENTER))
	assert_eq(_commands, [[&"information", 2]])
	hud.show_state(_battle_state(_menu(&"combat.command", 3)))
	hud._input(_key(KEY_ESCAPE))
	var last: Array = _commands.back()
	assert_eq(last, [&"cancel", 0])


func test_duel_hud_plates_round_and_buttons() -> void:
	var hud: HdDuelHud = _duel_hud()
	var state: DuelHudState = _duel_state(0)
	hud.show_state(state)
	assert_false(hud.round_plate.visible, "交锋前不显示回合牌")
	assert_eq(hud.names[0].text, "若昂")
	assert_eq(hud.names[1].text, "罗伯托")
	assert_eq(hud.bars[0].value_label.text, "体力　86/100", "数值写在条内")
	assert_eq(hud.bars[0].value_label.get_parent(), hud.bars[0].get_child(0))
	assert_eq(hud.bars[1].value_label.text, "体力　54/100")
	assert_eq(hud.buttons.size(), 3)
	state.exchange = 4
	hud.show_state(state)
	await wait_process_frames(2)
	assert_true(hud.round_plate.visible)
	assert_eq(hud.round_plate.text, "第 4 回合")
	assert_eq(hud.plates[0].position, Vector2(16, 16))
	assert_eq(hud.plates[1].position, Vector2(1264, 16))
	assert_eq(hud.round_plate.position, Vector2(848, 72))
	assert_eq(hud.buttons[0].custom_minimum_size, Vector2(232, 136))
	# 三个按钮：宽 3×232+2×16=728，横向居中。
	assert_eq(hud.button_row.position, Vector2((1920 - 728) / 2.0, 888))
	await RealInput.press(self, hud.buttons[2])
	assert_eq(_commands, [[&"choice", 2]])


func test_duel_hud_mirrors_opponent_plate() -> void:
	var hud: HdDuelHud = _duel_hud()
	hud.show_state(_duel_state(1))
	var player_row: HBoxContainer = hud.plates[0].get_child(0) as HBoxContainer
	var opponent_row: HBoxContainer = hud.plates[1].get_child(0) as HBoxContainer
	assert_true(player_row.get_child(1) is VBoxContainer, "我方头像在左")
	assert_true(opponent_row.get_child(0) is VBoxContainer, "敌方头像在右")
	assert_eq(hud.names[1].horizontal_alignment, HORIZONTAL_ALIGNMENT_RIGHT)


## RC-103：回合结果长句在名牌下方换行显示，不被名牌挡、不截两头（含 1280×720 窗口）。
func test_duel_message_wraps_below_plates() -> void:
	for size: Vector2i in [Vector2i(1920, 1080), Vector2i(1280, 720)]:
		await use_size(size)
		var hud: HdDuelHud = _duel_hud()
		var state: DuelHudState = _duel_state(3)
		state.message = ("布律内尔·罗耀拉以“横斩”进攻，奥托·斯皮诺拉以“化解”应对·命中，" + "奥托·斯皮诺拉体力减少 12，布律内尔·罗耀拉体力减少 0")
		hud.show_state(state)
		await wait_process_frames(2)
		assert_false(hud.message.clip_text, "%s：不截两头" % size)
		var top: float = hud.message.position.y
		for plate: PanelContainer in hud.plates:
			assert_gte(top, plate.get_rect().end.y, "%s：结果行在名牌下方" % size)
		var line: float = hud.message.get_line_height()
		assert_gt(hud.message.get_line_count(), 1, "%s：长句换行" % size)
		assert_gte(hud.message.size.y, line * hud.message.get_line_count(), "%s：行高够放" % size)
		hud.free()


func _battle_hud() -> HdBattleHud:
	var hud: HdBattleHud = HdBattleHud.new()
	add_child_autofree(hud)
	hud.setup(ArtResolver.new(), _theme(), _label, 5)
	hud.command.connect(_record)
	return hud


func _duel_hud() -> HdDuelHud:
	var hud: HdDuelHud = HdDuelHud.new()
	add_child_autofree(hud)
	hud.setup(ArtResolver.new(), _theme(), _label, 6)
	hud.command.connect(_record)
	return hud


func _record(action: StringName, value: int) -> void:
	_commands.append([action, value])


func _theme() -> Theme:
	var theme: Theme = Theme.new()
	UiSkin.apply(theme, ArtResolver.new())
	return theme


## 文案取仓库里的界面文本源（只含 ui: 键，够面板用）。
func _label(ref: TextRef) -> String:
	if _text == null:
		var raw: Dictionary = JSON.parse_string(
			PackFiles.read_text("res://content/text/ui/zh_hans.json")
		)
		_text = TextService.new()
		_text._packages = {"zh_Hans": raw["entries"]}
	return _text.plain(ref)


func _battle_state(menu: CombatHudMenu) -> BattleHudState:
	var state: BattleHudState = BattleHudState.new()
	state.round = 3
	state.wind_direction = 1
	state.wind_strength = 4
	state.own_ships = 3
	state.enemy_ships = 2
	state.own = _unit("圣玛丽亚号", 62, 80)
	state.menu = menu
	return state


func _unit(display_name: String, durability: int, maximum: int) -> CombatHudUnit:
	var unit: CombatHudUnit = CombatHudUnit.new()
	unit.display_name = display_name
	unit.durability = durability
	unit.max_durability = maximum
	unit.crew = 48
	unit.max_crew = 60
	unit.cannons = 12
	return unit


func _menu(id: StringName, count: int) -> CombatHudMenu:
	var menu: CombatHudMenu = CombatHudMenu.new()
	menu.id = id
	for index: int in count:
		var action: StringName = (
			CommandRules.ACTIONS[index] if id == &"combat.command" else &"choice"
		)
		menu.options.append(CombatHudOption.make("选项%d" % index, action, index))
	return menu


func _duel_state(exchange: int) -> DuelHudState:
	var state: DuelHudState = DuelHudState.new()
	state.exchange = exchange
	state.max_exchanges = 10
	state.player = _side("若昂", 86)
	state.opponent = _side("罗伯托", 54)
	state.menu = _menu(&"duel.attack", 3)
	return state


func _side(display_name: String, value: int) -> DuelHudSide:
	var side: DuelHudSide = DuelHudSide.new()
	side.display_name = display_name
	side.value = value
	side.max_value = 100
	return side


func _key(code: Key) -> InputEventKey:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	return event


## 单挑指令按原版攻守各三项配图标键；原版指令名的对齐空格只在显示时去掉。
func test_duel_icons_follow_original_options() -> void:
	var hud: HdDuelHud = _duel_hud()
	var state: DuelHudState = _duel_state(1)
	state.menu.options[1].text = "横  斩"
	hud.show_state(state)
	assert_eq(hud.buttons[1].text, "横斩")
	var option: CombatHudOption = state.menu.options[2]
	assert_eq(hud._default_icon(option), "duel.cleave")
	state.menu.id = &"duel.defend"
	hud.show_state(state)
	assert_eq(hud._default_icon(option), "duel.dodge")


## 指令菜单第 1 款：行距 73，字号 38，没有图标，文字居中。顶边让齿轮后（用户 11-16）可用高度少 16：
## 八项收到 68（原 70），九项收到 60（原 62）。
func test_battle_command_rows_follow_spec() -> void:
	var hud: HdBattleHud = _battle_hud()
	var menu: CombatHudMenu = _menu(&"combat.command", 8)
	menu.options[0].text = "移动"
	hud.show_state(_battle_state(menu))
	await wait_process_frames(2)
	assert_eq(hud.buttons[0].get_theme_font_size(&"font_size"), 38)
	assert_eq(hud.command_panel.size.y, 652.0, "八项行距收到 68")
	assert_null(hud.buttons[0].icon, "指令不放图标")
	assert_eq(hud.buttons[0].alignment, HORIZONTAL_ALIGNMENT_CENTER)
	var font: FontVariation = hud.buttons[0].get_theme_font(&"font") as FontVariation
	assert_eq(font.spacing_glyph, 10, "两字项加字距")
	hud.show_state(_battle_state(_menu(&"combat.move", 9)))
	await wait_process_frames(2)
	assert_eq(hud.buttons[0].custom_minimum_size.y, 58.0, "九项行距 60")
	assert_eq(hud.command_panel.size.y, 648.0)
	assert_eq(hud.command_title.text, "移动")


## 选格和转向有自己的标题；菜单变矮时面板跟着变矮。
func test_battle_submenu_titles_and_height() -> void:
	var hud: HdBattleHud = _battle_hud()
	var pick: CombatHudMenu = _menu(&"combat.pick", 2)
	hud.show_state(_battle_state(pick))
	await wait_process_frames(2)
	assert_eq(hud.command_title.text, "选择目标")
	assert_eq(hud.command_panel.size.y, 254.0)
	hud.show_state(_battle_state(_menu(&"combat.turn", 3)))
	await wait_process_frames(2)
	assert_eq(hud.command_title.text, "转向")


## 子菜单沿用同一面板：长名字缩字号、截断，面板不变宽。
func test_battle_submenu_long_names_keep_panel_width() -> void:
	var hud: HdBattleHud = _battle_hud()
	var menu: CombatHudMenu = _menu(&"combat.choice", 3)
	menu.options[1].text = "圣玛丽亚与圣徒之光荣无敌号大帆船"
	hud.show_state(_battle_state(menu))
	await wait_process_frames(2)
	assert_eq(hud.command_panel.size.x, 250.0)
	assert_eq(hud.buttons[0].get_theme_font_size(&"font_size"), 24, "缩到下限")
	assert_eq(hud.buttons[1].text_overrun_behavior, TextServer.OVERRUN_TRIM_ELLIPSIS)
	assert_lte(hud.command_panel.get_global_rect().end.x, 1912.0, "不出屏")


## 八项指令也不让指令框贴住下方敌舰框：两框之间留 16 设计单位的间隙（#453 用户意见）。
func test_battle_command_box_keeps_gap_above_enemy_panel() -> void:
	var hud: HdBattleHud = _battle_hud()
	var state: BattleHudState = _battle_state(_menu(&"combat.command", 8))
	state.enemy = _unit("黑鹰号", 30, 80)
	hud.show_state(state)
	await get_tree().process_frame
	var gap: float = (
		hud.enemy_panel.get_global_rect().position.y - hud.command_panel.get_global_rect().end.y
	)
	assert_gte(gap, HdBattleHud.GAP * UiScale.factor / 1.5 - 0.5)
