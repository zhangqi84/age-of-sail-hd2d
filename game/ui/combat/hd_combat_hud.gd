# HD-2D 海战、单挑界面面板的公共部分（docs/art/ui-hd2d.md §6.8、§6.9）：指令按钮与键盘、手柄作答。
# 面板只吃视图转来的只读状态（BattleHudState、DuelHudState），作答经 command 交回视图，由视图走
# 原有命令通道；不读 core 状态，不改规则。动作词表与 CombatOverlay.selected 相同。
# 宿主（CombatViewHost）只在 HD 皮肤下创建面板，经视图的 attach_hud 挂上。
class_name HdCombatHud
extends CanvasLayer

signal command(action: StringName, value: int)

## 发出后仍等输入的动作（选格光标移动）；其余动作发出后停止接键，等视图下一次 show_state。
const CONTINUING: Array[StringName] = [&"grid", &"cursor"]
## 选格模式方向键的值，与 CombatOverlay 相同。
const GRID_KEYS: Dictionary[StringName, int] = {
	&"app_right": 0x1c, &"app_left": 0x1d, &"app_up": 0x1e, &"app_down": 0x1f
}
const KEYS: Array[StringName] = [
	&"app_cancel",
	&"app_confirm",
	&"app_up",
	&"app_down",
	&"app_left",
	&"app_right",
	&"app_page_up",
	&"app_page_down"
]
const NATIVE_KEYS: Array[StringName] = [
	&"ui_accept",
	&"ui_cancel",
	&"ui_up",
	&"ui_down",
	&"ui_left",
	&"ui_right",
	&"ui_page_up",
	&"ui_page_down"
]

## 战况条墨色（同羊皮纸卡片的深字）。
const STRIP_INK: Color = Color("3b2416")
var root: Control
var paused: bool = false
var labeler: Callable
var art: ArtResolver
## RC-043：人物号 → 头像框用的脸（宿主按存档注入 UiSkinHd.person_face）；没注入时只认主角脸。
var face_of: Callable
var buttons: Array[Button] = []
var _menu: CombatHudMenu
var _waiting: bool = false


func _init() -> void:
	root = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 视图第一次 show_state 前不显示（classic 视图不转发，面板也就不出现）。
	root.hide()
	add_child(root)


func _ready() -> void:
	GameInputActions.register()
	UiScale.listen(_layout)
	_layout()


## 宿主在挂上视图前调用：切图、与界面同一 Theme、文案格式化与层号。
func setup(resolver: ArtResolver, skin: Theme, label_fn: Callable, canvas_layer: int) -> void:
	art = resolver
	root.theme = skin
	labeler = label_fn
	layer = canvas_layer
	_apply_art()
	_layout()


## 界面倍率或语言变化后重取切图与文字并重排。
func refresh() -> void:
	_apply_art()
	_layout()


func label(ref: TextRef) -> String:
	return labeler.call(ref) if labeler.is_valid() else String(ref.id)


## 是否在等指令或选格输入（视图的 is_menu_waiting 转用它）。
func is_waiting() -> bool:
	return _waiting


## 常驻偏好入口需避让的面板区域。
func rects() -> Array[Rect2]:
	var result: Array[Rect2] = []
	for control: Control in _panels():
		if control.is_visible_in_tree():
			result.append(control.get_global_rect())
	return result


func _panels() -> Array[Control]:
	return []


func _apply_art() -> void:
	pass


func _layout() -> void:
	pass


## 1920 像素到当前像素的换算。
func _k() -> float:
	return UiScale.factor / 1.5


## 按设计稿矩形（1920×1080）换到安全区内：右半边的贴右缘，下半边的贴下缘。
func _place(control: Control, rect: Rect2) -> void:
	var safe: Rect2 = DisplayLayout.safe_rect(get_viewport().get_visible_rect().size)
	var k: float = _k()
	var x: float = safe.position.x + rect.position.x * k
	if rect.get_center().x > 960.0:
		x = safe.end.x - (1920.0 - rect.position.x) * k
	var y: float = safe.position.y + rect.position.y * k
	if rect.get_center().y > 540.0:
		y = safe.end.y - (1080.0 - rect.position.y) * k
	control.position = Vector2(x, y)
	control.size = rect.size * k


## 重建指令按钮；menu 为 null 时清空并停止接键。framed：带框按钮（单挑），否则为菜单行（海战）。
func _set_menu(menu: CombatHudMenu, holder: Container, framed: bool) -> void:
	_menu = menu
	for button: Button in buttons:
		holder.remove_child(button)
		button.queue_free()
	buttons.clear()
	_waiting = menu != null and not menu.held
	if menu == null:
		return
	for option: CombatHudOption in menu.options:
		var button: Button = Button.new()
		# 原版指令名带对齐用空格（如“劈  刺”），只在显示时去掉。
		button.text = UiSkinHd.tighten(option.text)
		button.disabled = not option.enabled
		button.icon = _option_icon(option, framed)
		if framed:
			button.theme_type_variation = &"HdFramedButton"
		var action: StringName = option.action
		var value: int = option.value
		MenuFocus.follow_pointer(button, func() -> bool: return _waiting and not paused)
		button.pressed.connect(func() -> void: _emit(action, value))
		holder.add_child(button)
		buttons.append(button)
	_focus_first.call_deferred()


## 选项的图标。单挑带框按钮的图标较大：有 icon_lg（96 源像素）就用，否则用 48 源像素版。
func _option_icon(option: CombatHudOption, framed: bool) -> Texture2D:
	var key: String = option.icon_key
	if key.is_empty():
		key = _default_icon(option)
	var large: Texture2D = UiSkinHd.icon(art, key, "icon_lg") if framed else null
	return large if large != null else UiSkinHd.icon_or_blank(art, key)


## 选项未给图标键时的默认键；空串或图标未交付时留空位。单挑的攻防选项由视图在 icon_key 里给。
func _default_icon(_option: CombatHudOption) -> String:
	return ""


func _focus_first() -> void:
	if _menu != null and _menu.rows_idle:
		return
	for button: Button in buttons:
		if is_instance_valid(button) and not button.disabled:
			button.grab_focus()
			return


func _emit(action: StringName, value: int) -> void:
	if not _waiting or paused:
		return
	if not action in CONTINUING:
		_waiting = false
	command.emit(action, value)


func _unhandled_input(event: InputEvent) -> void:
	if not _waiting or paused or _menu == null or not _menu.cancellable:
		return
	# 鼠标右键也经 app_cancel；键盘保留按住重复。
	if GameInputActions.pressed(event, &"app_cancel", event is InputEventKey):
		get_viewport().set_input_as_handled()
		_emit(&"cancel", 0)


func _input(event: InputEvent) -> void:
	if (
		not _waiting
		or paused
		or event is InputEventMouse
		or event is InputEventScreenTouch
		or event is InputEventScreenDrag
	):
		return
	# 与 CombatOverlay 相同：当前映射在原生 GUI 之前处理，松开也不漏给旧 ui_* 动作。
	var recognized: bool = false
	for action: StringName in KEYS:
		if GameInputActions.matches(event, action):
			recognized = true
			break
	if not recognized:
		for action: StringName in NATIVE_KEYS:
			if GameInputActions.matches(event, action):
				get_viewport().set_input_as_handled()
				return
		return
	get_viewport().set_input_as_handled()
	if not event.is_pressed():
		return
	if GameInputActions.pressed(event, &"app_cancel", true):
		if _menu.cancellable:
			_emit(&"cancel", 0)
	elif _menu.grid:
		for action: StringName in GRID_KEYS:
			if GameInputActions.pressed(event, action, true):
				_emit(&"grid", GRID_KEYS[action])
				return
		if GameInputActions.pressed(event, &"app_confirm", true):
			_emit(&"pick", 0)
	elif GameInputActions.pressed(event, &"app_confirm", true):
		for button: Button in buttons:
			if not button.has_focus():
				continue
			if button.disabled:
				DisabledHint.refuse(button)
			else:
				button.pressed.emit()
			return
	else:
		var delta: int = 0
		if (
			GameInputActions.pressed(event, &"app_up", true)
			or GameInputActions.pressed(event, &"app_left", true)
		):
			delta = -1
		elif (
			GameInputActions.pressed(event, &"app_down", true)
			or GameInputActions.pressed(event, &"app_right", true)
		):
			delta = 1
		if delta != 0:
			_move_focus(delta)


func _move_focus(delta: int) -> void:
	var focused: int = -1
	for index: int in buttons.size():
		if buttons[index].has_focus():
			focused = index
	for offset: int in range(1, buttons.size() + 1):
		var next: int = posmod(focused + offset * delta, buttons.size())
		if not buttons[next].disabled or buttons[next].has_meta(&"lock_hint"):
			buttons[next].grab_focus()
			return


## 战斗记录条：顶部居中的一行，空串时隐藏。丙级系统框（用户 2026-11-03“甲”）：羊皮纸细条，宋体墨字
## （效果图 local/notice-cards/c/c_a_3_battle_strip.png；羊皮纸类一律宋体）。
## 战况条一类横条（规划 C3）：设计位置伸出安全区右缘（界面放大到 150% 等）时改为在安全区内居中，
## 宽度收到安全区减两侧 margin；放得下时不动（100% 画面不变）。
static func center_if_spills(strip: Control, safe: Rect2, margin: float) -> void:
	if strip.position.x + strip.size.x <= safe.end.x - margin:
		return
	strip.size.x = minf(strip.size.x, safe.size.x - margin * 2.0)
	strip.position.x = safe.get_center().x - strip.size.x * 0.5


static func message_strip() -> Label:
	var strip: Label = Label.new()
	strip.name = "Message"
	strip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	strip.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	strip.clip_text = true
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_theme_color_override(&"font_color", STRIP_INK)
	strip.add_theme_font_override(&"font", UiSkinHd.serif(true))
	strip.add_theme_stylebox_override(&"normal", UiSkinHd.parchment_strip(UiScale.factor / 1.5))
	strip.hide()
	return strip


func face(person_id: int) -> Texture2D:
	if person_id < 0:
		return null
	if face_of.is_valid():
		var found: Texture2D = face_of.call(person_id)
		return found
	return UiSkinHd.hero_face(art, person_id)
