# A2 海战子层帧 06（定稿 local/ui-spec/a2-battle/final/06_信号.png，用户 11-11 选 B）：信号面板。
# 底部居中深底金线横排面板（battle_menu.frame＋title 铭牌）：撤离（开/关）、队形（集结/分散）、姿态（攻势/守势）
# 三组分段钮（row/select 拼），右上小字“对全舰队生效”；顶栏下深色短讯“已下达信号：集结”，约 2 秒后收起。
# 只是画面：当前开关与作答都由视图转来、交回视图（作答＝要切换的组号，-1 为收起），不读 core。
class_name HdBattleSignals
extends Control

## 点了与当前不同的一格：要切换的组号（0 撤离、1 队形、2 姿态）；-1 为收起（取消键、右键）。
signal picked(group: int)

## 面板版式（1920 像素，定稿帧 06：左缘 652（让开左下舰栏），底边距屏 18，宽 896，高 142）。
const PANEL_LEFT: float = 652.0
const PANEL: Vector2 = Vector2(896, 142)
const PANEL_BOTTOM: float = 18.0
const TITLE: Vector2 = Vector2(136, 46)
const TITLE_TEXT: float = 26.0
const LABEL: float = 24.0
const NOTE: float = 19.0
const BUTTON: Vector2 = Vector2(118, 46)
const BUTTON_TEXT: float = 24.0
const GROUP_GAP: float = 34.0
## 短讯（定稿帧 06：顶栏下 (600,68)，518×60）。
const TOAST: Vector2 = Vector2(518, 60)
const TOAST_TOP: float = 68.0
const TOAST_TEXT: float = 26.0
const TOAST_SECONDS: float = 2.0
const LABEL_COLOR: Color = Color("e8c478")
const NOTE_COLOR: Color = Color(0.91, 0.77, 0.47, 0.7)

## 宿主面板：偏好打开时（paused）不接键。
var host: HdCombatHud
var panel: PanelContainer
var title: Label
var note: Label
var labels: Array[Label] = []
## 六个钮，按组排：[组0第一项, 组0第二项, 组1…]；第一项是“置位”（开、集结、攻势）。
var buttons: Array[Button] = []
var toast: Label
var open: bool = false
## 三组当前是否置位（撤离开、集结、攻势）。
var state: Array[bool] = [false, false, false]
var _k: float = 1.0
## 主界面给的倍率；_k 只在面板放不下时比它小。
var _host_k: float = 1.0
var _art: ArtResolver
var _toast_token: int = 0
var _row_box: StyleBox
var _select_box: StyleBox


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel = PanelContainer.new()
	panel.hide()
	add_child(panel)
	var column: VBoxContainer = VBoxContainer.new()
	panel.add_child(column)
	var heads: HBoxContainer = HBoxContainer.new()
	column.add_child(heads)
	var row: HBoxContainer = HBoxContainer.new()
	column.add_child(row)
	for group: int in 3:
		var label: Label = Label.new()
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		heads.add_child(label)
		labels.append(label)
		var pair: HBoxContainer = HBoxContainer.new()
		pair.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(pair)
		for option: int in 2:
			var button: Button = Button.new()
			button.focus_mode = Control.FOCUS_ALL
			MenuFocus.follow_pointer(
				button, func() -> bool: return open and (host == null or not host.paused)
			)
			button.pressed.connect(_press.bind(group, option))
			pair.add_child(button)
			buttons.append(button)
	note = Label.new()
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heads.add_child(note)
	title = Label.new()
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.hide()
	add_child(title)
	toast = Label.new()
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast.hide()
	add_child(toast)


func set_art(art: ArtResolver, k: float) -> void:
	_art = art
	_host_k = k
	_style(k)
	_layout()


## 按倍率 k 换样式；放不下时 _fit_width 用较小的 k 重排（规划 C3）。
func _style(k: float) -> void:
	_k = k
	if _art == null:
		return
	var art: ArtResolver = _art
	var frame: StyleBox = UiSkin.box(art, &"hd2d.battle_menu.frame")
	frame.set_content_margin(SIDE_LEFT, 36.0 * k)
	frame.set_content_margin(SIDE_RIGHT, 36.0 * k)
	frame.set_content_margin(SIDE_TOP, 32.0 * k)
	frame.set_content_margin(SIDE_BOTTOM, 18.0 * k)
	panel.add_theme_stylebox_override(&"panel", frame)
	var plaque: StyleBox = UiSkin.box(art, &"hd2d.battle_menu.title")
	plaque.set_content_margin_all(0.0)
	title.add_theme_stylebox_override(&"normal", plaque)
	title.add_theme_font_override(&"font", UiSkinHd.font(true))
	title.add_theme_font_size_override(&"font_size", ceili(TITLE_TEXT * k))
	title.add_theme_color_override(&"font_color", HdBattleHud.TEXT_SELECTED)
	for label: Label in labels:
		label.add_theme_font_override(&"font", UiSkinHd.font(true))
		label.add_theme_font_size_override(&"font_size", ceili(LABEL * k))
		label.add_theme_color_override(&"font_color", LABEL_COLOR)
	note.add_theme_font_override(&"font", UiSkinHd.font(false))
	note.add_theme_font_size_override(&"font_size", ceili(NOTE * k))
	note.add_theme_color_override(&"font_color", NOTE_COLOR)
	_row_box = _flat(UiSkin.box(art, &"hd2d.battle_menu.row"), k)
	_select_box = _flat(UiSkin.box(art, &"hd2d.battle_menu.select"), k)
	for button: Button in buttons:
		button.custom_minimum_size = BUTTON * k
		button.add_theme_font_override(&"font", UiSkinHd.font(true))
		button.add_theme_font_size_override(&"font_size", ceili(BUTTON_TEXT * k))
		(button.get_parent() as HBoxContainer).add_theme_constant_override(
			&"separation", roundi(4.0 * k)
		)
	# 短讯不跟面板缩放，始终按界面倍率 _host_k（主导 12-07）。
	# 短讯是一行字的矮条：九宫格框太厚放不下，用细金线深底（同指令框的配色）。
	var strip: StyleBoxFlat = StyleBoxFlat.new()
	strip.bg_color = Color(0.05, 0.07, 0.12, 0.92)
	strip.border_color = Color("c9a04e")
	strip.set_border_width_all(maxi(1, roundi(2.0 * _host_k)))
	strip.set_corner_radius_all(roundi(4.0 * _host_k))
	strip.set_content_margin_all(10.0 * _host_k)
	strip.shadow_color = Color(0, 0, 0, 0.4)
	strip.shadow_size = roundi(4.0 * _host_k)
	toast.add_theme_stylebox_override(&"normal", strip)
	toast.add_theme_font_override(&"font", UiSkinHd.font(true))
	toast.add_theme_font_size_override(&"font_size", ceili(TOAST_TEXT * _host_k))
	toast.add_theme_color_override(&"font_color", Color("f3e3c0"))
	_restyle()


## 打开或刷新面板。texts：[标题, 三组名…, 六个钮字…, 说明]；current：三组当前是否置位。
func show_panel(texts: Array[String], current: Array[bool]) -> void:
	var was_open: bool = open
	open = true
	state = current.duplicate()
	title.text = texts[0]
	for group: int in 3:
		labels[group].text = texts[1 + group]
	for index: int in buttons.size():
		buttons[index].text = UiSkinHd.tighten(texts[4 + index])
	note.text = texts[10]
	panel.show()
	title.show()
	_restyle()
	_layout()
	if not was_open:
		buttons[0 if state[0] else 1].grab_focus.call_deferred()


func close() -> void:
	open = false
	panel.hide()
	title.hide()


## 短讯：顶栏下深色条，TOAST_SECONDS 后收起（计时挂在短讯自己身上）。
func show_toast(text: String) -> void:
	toast.text = text
	toast.show()
	_layout()
	_toast_token += 1
	var token: int = _toast_token
	if is_inside_tree():
		toast.create_tween().tween_interval(TOAST_SECONDS).finished.connect(_hide_toast.bind(token))


func _hide_toast(token: int) -> void:
	if token == _toast_token:
		toast.hide()


## 当前项是选中铭牌（金底深字），另一项是行底（深底金字）。
func _restyle() -> void:
	for index: int in buttons.size():
		var button: Button = buttons[index]
		var chosen: bool = state[index >> 1] == (index % 2 == 0)
		if _row_box != null and _select_box != null:
			for part: StringName in [&"normal", &"disabled"]:
				button.add_theme_stylebox_override(part, _select_box if chosen else _row_box)
			for part: StringName in [&"hover", &"pressed", &"hover_pressed", &"focus"]:
				button.add_theme_stylebox_override(part, _select_box)
		var ink: Color = HdBattleHud.TEXT_SELECTED if chosen else HdBattleHud.TEXT_COLOR
		button.add_theme_color_override(&"font_color", ink)
		for part: StringName in [
			&"font_focus_color",
			&"font_hover_color",
			&"font_pressed_color",
			&"font_hover_pressed_color"
		]:
			button.add_theme_color_override(part, HdBattleHud.TEXT_SELECTED)


func _layout() -> void:
	var safe: Rect2 = DisplayLayout.safe_rect(get_viewport_rect().size)
	var slot: Rect2 = _slot(safe)
	if _art != null and absf(slot.size.x / PANEL.x - _k) > 0.001:
		_style(slot.size.x / PANEL.x)
	panel.size = slot.size
	panel.position = slot.position
	title.size = TITLE * _k
	title.position = Vector2(
		panel.position.x + (panel.size.x - title.size.x) * 0.5,
		panel.position.y - title.size.y * 0.42
	)
	# 短讯不跟面板缩放，始终按界面倍率（主导 12-07）。
	toast.size = TOAST * _host_k
	toast.position = Vector2(
		safe.position.x + (safe.size.x - toast.size.x) * 0.5, safe.position.y + TOAST_TOP * _host_k
	)


## 规划 C3（主导 12-07 定）：面板放哪、多大。
## 甲：设计位置（底边贴安全区下缘），夹在我方舰栏右侧与安全区右缘之间，原大小放得下就用（100%、125%）。
## 乙：甲放不下（如 150%）时整块上移到我方舰栏上沿之上，底边离舰栏上沿 PANEL_BOTTOM（同 100% 下离屏幕下缘），
## 左避开风向标、右到指令框左缘，保持原大小；连这样也放不下（更窄的窗口）才等比缩，字号不小于 100% 档。
func _slot(safe: Rect2) -> Rect2:
	var k: float = _host_k
	var full: Vector2 = PANEL * k
	var hud: HdBattleHud = host as HdBattleHud
	var own: Rect2 = Rect2(safe.position + HdBattleHud.OWN.position * k, HdBattleHud.OWN.size * k)
	if hud != null and hud.own_panel != null:
		own = hud.own_panel.get_global_rect()
	var right: float = safe.end.x - PANEL_BOTTOM * k
	var left: float = own.end.x + HdBattleHud.GAP * k
	var design_x: float = safe.position.x + PANEL_LEFT * k
	if right - left >= full.x:
		var x: float = clampf(design_x, left, right - full.x)
		return Rect2(Vector2(x, safe.end.y - PANEL_BOTTOM * k - full.y), full)
	left = HdBattleHud.compass_box(own, k).end.x + HdBattleHud.GAP * k
	if hud != null and hud.command_panel != null:
		right = minf(right, hud.command_panel.get_global_rect().position.x - HdBattleHud.GAP * k)
	var lowest: float = k / maxf(UiScale.user_factor, 1.0)
	var fit: float = clampf((right - left) / PANEL.x, lowest, k)
	var size_now: Vector2 = PANEL * fit
	var at_x: float = clampf(design_x, left, maxf(right - size_now.x, left))
	return Rect2(Vector2(at_x, own.position.y - PANEL_BOTTOM * k - size_now.y), size_now)


static func _flat(box: StyleBox, k: float) -> StyleBox:
	box.set_content_margin(SIDE_LEFT, 8.0 * k)
	box.set_content_margin(SIDE_RIGHT, 8.0 * k)
	box.set_content_margin(SIDE_TOP, 0.0)
	box.set_content_margin(SIDE_BOTTOM, 0.0)
	return box


func _press(group: int, option: int) -> void:
	if not open:
		return
	# 点当前项不切换；点另一项＝切换这一组（原版每次作答切换一位）。
	if state[group] == (option == 0):
		return
	picked.emit(group)


func _input(event: InputEvent) -> void:
	if not open or (host != null and host.paused):
		return
	if GameInputActions.pressed(event, &"app_cancel", false):
		get_viewport().set_input_as_handled()
		picked.emit(-1)
		return
	if event is InputEventMouse:
		return
	if GameInputActions.pressed(event, &"app_confirm", false):
		for index: int in buttons.size():
			if buttons[index].has_focus():
				get_viewport().set_input_as_handled()
				_press(index >> 1, index % 2)
				return
		return
	var delta: int = 0
	if GameInputActions.pressed(event, &"app_left", true):
		delta = -1
	elif GameInputActions.pressed(event, &"app_right", true):
		delta = 1
	if delta == 0:
		return
	get_viewport().set_input_as_handled()
	var focused: int = 0
	for index: int in buttons.size():
		if buttons[index].has_focus():
			focused = index
	buttons[posmod(focused + delta, buttons.size())].grab_focus()
