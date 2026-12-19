# 验收：无（用户 10-26 选城市菜单 L1 乙，docs/art/ui-hd2d.md §6.3）
# 港内主命令平时隐藏，只留右下角入口按钮；按钮、Esc、Start 唤出，再按、右键或点空白收起（用户 11-24：右键不再唤出）；
# 菜单等在场时让位（右键交给它们逐级返回）；展开时上下键选命令、确认键执行，方向键不再交给行走。
extends HdReleaseTest

var _hud: GameHud
var _busy: bool = false
var _requested: Array[StringName] = []


func before_each() -> void:
	screen = Vector2i(1920, 1080)
	await super.before_each()
	_hud = GameHud.new()
	add_child_autofree(_hud)
	_hud.set_skin(Theme.new(), ArtResolver.new())
	_hud.set_labels(["情报", "人事", "舰队", "指令", "随身物", "系统"] as Array[String], false, "菜单（Esc）")
	_hud.city_menu.busy = func() -> bool: return _busy
	_requested.clear()
	_hud.sidebar_requested.connect(func(action: StringName) -> void: _requested.append(action))
	_hud.set_phase(GameFlow.Phase.PORT)


func after_each() -> void:
	_busy = false
	await super.after_each()


func _key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		get_viewport().push_input(event)


func _right_click() -> void:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_RIGHT
	event.position = Vector2(400, 500)
	event.pressed = true
	get_viewport().push_input(event)


func test_collapsed_shows_only_corner_button() -> void:
	assert_false(_hud.city_menu.open)
	assert_true(_hud.city_menu.button.visible)
	for button: Button in _hud.command_buttons:
		assert_false(button.visible, "平时不显示主命令")
	var viewport: Vector2 = get_viewport().get_visible_rect().size
	var corner: Rect2 = _hud.city_menu.button.get_global_rect()
	assert_gt(corner.position.x, viewport.x * 0.85, "入口在右下")
	assert_gt(corner.position.y, viewport.y * 0.8)


func test_button_esc_right_click_and_start_toggle() -> void:
	await RealInput.press(self, _hud.city_menu.button)
	assert_true(_hud.city_menu.open, "点按钮唤出")
	assert_true(_hud.city_menu.dim.visible, "唤出时画面稍暗")
	assert_almost_eq(_hud.city_menu.dim.color.a, CityMenu.DIM, 0.001, "命令列那档不变")
	var corner: Rect2 = _hud.city_menu.button.get_global_rect()
	for button: Button in _hud.command_buttons:
		assert_true(button.visible)
		assert_lt(button.get_global_rect().end.y, corner.position.y, "命令列在入口按钮上方")
	_key(KEY_ESCAPE)
	assert_false(_hud.city_menu.open, "Esc 收起")
	_right_click()
	assert_false(_hud.city_menu.open, "右键不再唤出（右键是跑到目的地）")
	_key(KEY_ESCAPE)
	_right_click()
	assert_false(_hud.city_menu.open, "展开时右键收起")
	_key(KEY_TAB)
	assert_true(_hud.city_menu.open, "Tab（手柄 Start 同一动作）唤出")


func test_yields_to_open_menu() -> void:
	_hud.set_menu_open(true)
	_busy = true
	_key(KEY_ESCAPE)
	assert_true(_hud.city_menu.open, "子菜单在场时 Esc 交给子菜单返回")
	_busy = false
	_key(KEY_ESCAPE)
	assert_false(_hud.city_menu.open, "回到根层后再按才收起")


func test_keys_pick_commands_and_skip_disabled() -> void:
	_hud.set_menu_open(true)
	assert_true(_hud.command_buttons[1].has_focus(), "情报灰掉时焦点落在人事")
	_key(KEY_UP)
	# A2② + DEC-FLEET-MENU-SPLIT：港内根层六项，末项是“系统”。
	assert_true(_hud.command_buttons[5].has_focus(), "上键循环到系统，跳过灰项")
	_key(KEY_ENTER)
	assert_eq(_requested, [&"system"] as Array[StringName])
	assert_eq(_hud.active_command, 5, "所选命令高亮")


func test_click_blank_closes() -> void:
	_hud.set_menu_open(true)
	# 空白处（左上，离右侧命令列远）：真实点击要落在压暗层上。
	var blank: Vector2 = Vector2(240, 240)
	var top: Control = await RealInput.hovered(get_tree(), get_viewport(), blank)
	assert_eq(top, _hud.city_menu.dim, "空白处最上面是压暗层")
	await RealInput.click(get_tree(), get_viewport(), blank)
	assert_false(_hud.city_menu.open)


## 海上用自己的“菜单”钮（A2 海上 B 版）：港内入口不显示，指令列平时收起、点开才显示。
func test_sea_uses_its_own_menu_button() -> void:
	_hud.set_phase(GameFlow.Phase.SEA)
	assert_false(_hud.city_menu.button.visible)
	assert_true(_hud.sea_menu.button.visible)
	for button: Button in _hud.command_buttons.slice(0, _hud.action_count()):
		assert_false(button.visible, "指令列平时收起")
	_hud.set_sea_open(true)
	for button: Button in _hud.command_buttons.slice(0, _hud.action_count()):
		assert_true(button.visible, "点开后四个主命令都在")


## 主导 11-20（定稿帧 15）：居中确认卡在场时港内街景压暗（同命令列那一档，顶栏不压），卡收起就撤；海上不压。
func test_street_dims_while_centered_card_open() -> void:
	assert_false(_hud.city_menu.dim.visible)
	ConfirmCardView.centered_open = true
	await get_tree().process_frame
	assert_true(_hud.city_menu.dim.visible, "确认卡在场压暗")
	assert_almost_eq(_hud.city_menu.dim.color.a, CityMenu.CARD_DIM, 0.001, "确认卡这一档按定稿帧 15")
	assert_lt(_hud.city_menu.dim.get_index(), _hud.top_bar.get_index(), "压暗层在顶栏下面，顶栏不压")
	ConfirmCardView.centered_open = false
	await get_tree().process_frame
	assert_false(_hud.city_menu.dim.visible, "卡收起即撤")
	_hud.set_phase(GameFlow.Phase.SEA)
	ConfirmCardView.centered_open = true
	await get_tree().process_frame
	assert_false(_hud.city_menu.dim.visible, "海上不压")
	ConfirmCardView.centered_open = false


func test_hover_moves_city_command_focus_only_at_root() -> void:
	_hud.set_menu_open(true)
	await _hud.city_menu._unfold.finished
	var buttons: Array[Button] = _hud.command_buttons
	await RealInput.move(get_tree(), get_viewport(), buttons[5].get_global_rect().get_center())
	assert_true(buttons[5].has_focus())
	assert_true(_requested.is_empty())
	_busy = true
	await RealInput.move(get_tree(), get_viewport(), buttons[2].get_global_rect().get_center())
	assert_true(buttons[5].has_focus(), "子菜单打开时主命令不能抢焦点")
	_busy = false
	_key(KEY_ENTER)
	assert_eq(_requested, [&"system"] as Array[StringName])
	await RealInput.move(get_tree(), get_viewport(), buttons[1].get_global_rect().get_center())
	assert_true(buttons[1].has_focus())
	assert_eq(_hud.active_command, -1, "回到根层改选后撤掉上次命令的金底")
