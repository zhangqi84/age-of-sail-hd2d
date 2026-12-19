# 验收：无（主导 10-29 派：海上“下锚 / 起锚”按钮，只用鼠标也能切换锚位；#755 下锚当帧生效）
# 展开的指令列第五行（A2 海上 05 定稿帧），与四个主命令同宽同高、配锚图标：未下锚显示原版 29 号菜单的“停船”，
# 下锚后显示 46 号的“出航”；鼠标点下发 &"stop"（并收起指令列），与 app_stop 键同一出口（TravelInput 海上排队动作）。
extends GutTest

var _hud: GameHud
var _size: Vector2i
var _sent: Array[StringName] = []


func before_each() -> void:
	GameInputActions.register()
	_size = get_tree().root.size
	get_tree().root.size = Vector2i(1920, 1080)
	_sent.clear()
	_hud = GameHud.new()
	add_child_autofree(_hud)
	_hud.set_skin(Theme.new(), ArtResolver.new())
	_hud.set_labels(["情报", "人事", "舰队", "指令", "航海"] as Array[String], true)
	_hud.set_goal(_label, null)
	_hud.sidebar_requested.connect(func(action: StringName) -> void: _sent.append(action))


func after_each() -> void:
	get_tree().root.size = _size


func test_anchor_button_is_fifth_command_in_open_column_at_sea_only() -> void:
	_hud.set_phase(GameFlow.Phase.PORT)
	assert_false(_hud.anchor_button.visible, "港内不显示")
	_hud.set_phase(GameFlow.Phase.SEA)
	assert_false(_hud.anchor_button.visible, "指令列收起时不显示")
	_hud.set_sea_open(true)
	var button: Rect2 = _hud.anchor_button.get_global_rect()
	var last_button: Button = _hud.command_buttons[_hud.action_count() - 1]
	var last: Rect2 = last_button.get_global_rect()
	assert_true(_hud.anchor_button.visible)
	assert_gt(button.position.y, last.end.y, "排在“航海”之下")
	assert_almost_eq(button.position.x, last.position.x, 0.5, "同一列")
	assert_almost_eq(button.size, last.size, Vector2.ONE * 0.5, "与四个主命令同宽同高")
	assert_eq(
		_hud.anchor_button.get_theme_stylebox(&"normal"),
		last_button.get_theme_stylebox(&"normal"),
		"同一套羊皮纸小钮"
	)
	assert_lt(button.end.y, _hud.fleet_bar.get_global_rect().position.y, "不压舰队栏")
	var icon: Texture2D = _hud.anchor_button.icon
	var reference: Texture2D = _hud.command_buttons[0].icon
	if icon != null and reference != null:
		assert_eq(icon.get_size(), reference.get_size(), "锚图标与主命令图标一样大")
	assert_true(_hud.occupied_rects().any(func(r: Rect2) -> bool: return r.encloses(button)))


func test_label_follows_anchor_state() -> void:
	var voyage: VoyageControl = VoyageControl.new()
	_hud.voyage = voyage
	_hud.set_phase(GameFlow.Phase.SEA)
	_hud.set_sea_open(true)
	await get_tree().process_frame
	assert_eq(_hud.anchor_button.text, "停船", "未下锚显示停船，去掉原文空格")
	voyage.anchored = true
	await get_tree().process_frame
	assert_eq(_hud.anchor_button.text, "出航", "下锚后当帧换成出航")
	voyage.anchored = false
	await get_tree().process_frame
	assert_eq(_hud.anchor_button.text, "停船")


func test_mouse_click_requests_stop() -> void:
	_hud.set_phase(GameFlow.Phase.SEA)
	_hud.set_sea_open(true)
	await get_tree().process_frame
	await _click(_hud.anchor_button.get_global_rect().get_center())
	assert_eq(_sent, [&"stop"] as Array[StringName], "鼠标点一下发一次 stop")
	assert_false(_hud.sea_menu.open, "发完命令指令列收起")
	assert_has(TravelInput.SEA_QUEUED, &"stop", "航行输入在海上接受 stop")


## 原版 MENU.DAT 的“停  船”“出  航”（中间带空格），其他键原样返回。
func _label(ref: TextRef) -> String:
	var texts: Dictionary = {
		&"ui:voyage.menu.29.anchor": "停  船", &"ui:voyage.menu.46.anchor": "出  航"
	}
	return texts.get(ref.id, String(ref.id))


func _click(point: Vector2) -> void:
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	get_viewport().push_input(motion)
	await get_tree().process_frame
	for pressed: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		event.position = point
		event.global_position = point
		get_viewport().push_input(event)
		await get_tree().process_frame
