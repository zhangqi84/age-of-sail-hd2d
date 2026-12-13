# A2 海战子层帧 08（定稿 local/ui-spec/a2-battle/final/08_命令·下令.png，用户 11-11 选 B）：个别下令面板。
# 指令面板原位换成“命令·2号舰”（同位置同宽，battle_menu.frame＋title 铭牌）：策略、战术、对象三行“标签 ◀ 值 ▶”，
# 下方“完成”“返回”。◀ ▶ 用字形（线 5 定，不出切图）。只是画面：作答交回视图（行号＝切换那一行，DONE、BACK）。
class_name HdBattleOrders
extends Control

signal picked(value: int)

const DONE: int = -1
const BACK: int = -2
## 版式（1920 像素，定稿帧 08：与指令面板同位置 (1564,96)，宽 346，高 664）。
const PANEL: Rect2 = Rect2(1564, 96, 346, 664)
const TITLE: Vector2 = Vector2(214, 46)
const TITLE_TEXT: float = 26.0
const ROW: Vector2 = Vector2(300, 56)
const ROW_GAP: float = 10.0
const LABEL: float = 24.0
const VALUE: float = 24.0
const BUTTON: Vector2 = Vector2(266, 54)
const BUTTON_TEXT: float = 28.0
const ARROWS: Array[String] = ["◀", "▶"]

## 宿主面板：偏好打开时（paused）不接键。
var host: HdCombatHud
var panel: PanelContainer
var title: Label
var rows: Array[Button] = []
## 每行四格标签平铺：第 i 行是 cells[i * 4 ..< i * 4 + 4]＝[标签, ◀, 值, ▶]。
var cells: Array[Label] = []
var done_button: Button
var back_button: Button
var open: bool = false
## 视图在等作答（选敌船等别的选格期间为 false，面板不抢键）。
var waiting: bool = false
var _k: float = 1.0
## 主界面给的倍率；_k 只在面板放不下时比它小。
var _host_k: float = 1.0
var _art: ArtResolver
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
	for index: int in 3:
		var row: Button = Button.new()
		row.focus_mode = Control.FOCUS_ALL
		row.pressed.connect(_emit.bind(index))
		column.add_child(row)
		rows.append(row)
		# 行内四格：标签靠左、◀、值居中、▶（定稿帧 08）。
		var line: HBoxContainer = HBoxContainer.new()
		line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(line)
		var parts: Array[Label] = []
		for part: int in 4:
			var cell: Label = Label.new()
			cell.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
			line.add_child(cell)
			parts.append(cell)
		parts[1].text = ARROWS[0]
		parts[3].text = ARROWS[1]
		parts[2].size_flags_horizontal = Control.SIZE_EXPAND_FILL
		parts[2].horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cells.append_array(parts)
		MenuFocus.follow_pointer(
			row, func() -> bool: return open and waiting and (host == null or not host.paused)
		)
		row.focus_entered.connect(_tint.bind(index))
		row.focus_exited.connect(_tint.bind(index))
		row.mouse_entered.connect(_tint.bind(index))
		row.mouse_exited.connect(_tint.bind(index))
	var spacer: Control = Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(spacer)
	done_button = Button.new()
	back_button = Button.new()
	for button: Button in [done_button, back_button]:
		MenuFocus.follow_pointer(
			button, func() -> bool: return open and waiting and (host == null or not host.paused)
		)
		button.focus_mode = Control.FOCUS_ALL
		column.add_child(button)
	done_button.pressed.connect(_emit.bind(DONE))
	back_button.pressed.connect(_emit.bind(BACK))
	title = Label.new()
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.hide()
	add_child(title)


func set_art(art: ArtResolver, k: float) -> void:
	_art = art
	_host_k = k
	_restyle(k)
	_layout()


## 按倍率 k 换样式；放不下时 _fit_height 用较小的 k 重排（规划 C3）。
func _restyle(k: float) -> void:
	_k = k
	if _art == null:
		return
	var art: ArtResolver = _art
	var frame: StyleBox = UiSkin.box(art, &"hd2d.battle_menu.frame")
	frame.set_content_margin(SIDE_LEFT, 22.0 * k)
	frame.set_content_margin(SIDE_RIGHT, 22.0 * k)
	frame.set_content_margin(SIDE_TOP, 52.0 * k)
	frame.set_content_margin(SIDE_BOTTOM, 26.0 * k)
	panel.add_theme_stylebox_override(&"panel", frame)
	var plaque: StyleBox = UiSkin.box(art, &"hd2d.battle_menu.title")
	plaque.set_content_margin_all(0.0)
	title.add_theme_stylebox_override(&"normal", plaque)
	title.add_theme_font_override(&"font", UiSkinHd.font(true))
	title.add_theme_font_size_override(&"font_size", ceili(TITLE_TEXT * k))
	title.add_theme_color_override(&"font_color", HdBattleHud.TEXT_SELECTED)
	_row_box = _flat(UiSkin.box(art, &"hd2d.battle_menu.row"), k)
	_select_box = _flat(UiSkin.box(art, &"hd2d.battle_menu.select"), k)
	(panel.get_child(0) as VBoxContainer).add_theme_constant_override(
		&"separation", roundi(ROW_GAP * k)
	)
	for index: int in rows.size():
		var row: Button = rows[index]
		row.custom_minimum_size = ROW * k
		_style(row, VALUE)
		var line: HBoxContainer = row.get_child(0) as HBoxContainer
		line.offset_left = 16.0 * k
		line.offset_right = -16.0 * k
		line.add_theme_constant_override(&"separation", roundi(10.0 * k))
		for cell: Label in cells.slice(index * 4, index * 4 + 4):
			cell.add_theme_font_override(&"font", UiSkinHd.font(true))
			cell.add_theme_font_size_override(&"font_size", ceili(LABEL * k))
		# 规划 C3：值（如“锁定 10号舰”）放不下先缩字、再加省略号，不把箭头挤出行外。
		var value_size: int = ceili(LABEL * k)
		var value: Label = cells[index * 4 + 2]
		TextFit.apply(value, TextFit.Mode.SHRINK, TextFit.shrink_floor(value_size), value_size)
		_tint(index)
	for button: Button in [done_button, back_button]:
		button.custom_minimum_size = BUTTON * k
		_style(button, BUTTON_TEXT)


## 打开或刷新：heading 为标题，lines 为三行 [标签, 值]。
func show_orders(heading: String, lines: Array[PackedStringArray]) -> void:
	var was_open: bool = open
	open = true
	title.text = heading
	for index: int in rows.size():
		var line: PackedStringArray = lines[index] if index < lines.size() else PackedStringArray()
		cells[index * 4].text = line[0] if line.size() > 0 else ""
		cells[index * 4 + 2].text = line[1] if line.size() > 1 else ""
		TextFit.refresh(cells[index * 4 + 2])
	panel.show()
	title.show()
	_layout()
	if not was_open:
		rows[0].grab_focus.call_deferred()


## 行内字色：行被选中（焦点或悬停，金底）时深字，否则金字。
func _tint(index: int) -> void:
	var row: Button = rows[index]
	var lit: bool = row.has_focus() or row.is_hovered()
	var ink: Color = HdBattleHud.TEXT_SELECTED if lit else HdBattleHud.TEXT_COLOR
	for cell: Label in cells.slice(index * 4, index * 4 + 4):
		cell.add_theme_color_override(&"font_color", ink)


func set_done_text(done: String, back: String) -> void:
	done_button.text = done
	back_button.text = back


func close() -> void:
	open = false
	panel.hide()
	title.hide()


func _style(button: Button, text_size: float) -> void:
	button.add_theme_font_override(&"font", UiSkinHd.font(true))
	button.add_theme_font_size_override(&"font_size", ceili(text_size * _k))
	button.add_theme_color_override(&"font_color", HdBattleHud.TEXT_COLOR)
	for part: StringName in [
		&"font_focus_color", &"font_hover_color", &"font_pressed_color", &"font_hover_pressed_color"
	]:
		button.add_theme_color_override(part, HdBattleHud.TEXT_SELECTED)
	if _row_box == null or _select_box == null:
		return
	for part: StringName in [&"normal", &"disabled"]:
		button.add_theme_stylebox_override(part, _row_box)
	for part: StringName in [&"hover", &"pressed", &"hover_pressed", &"focus"]:
		button.add_theme_stylebox_override(part, _select_box)


func _layout() -> void:
	var safe: Rect2 = DisplayLayout.safe_rect(get_viewport_rect().size)
	_fit_height(safe)
	title.size = TITLE * _k
	var rect: Rect2 = HdBattleHud.side_panel(safe, _k, PANEL, title.size.y * 0.3)
	panel.size = rect.size
	panel.position = rect.position
	title.position = Vector2(
		panel.position.x + (panel.size.x - title.size.x) * 0.5,
		panel.position.y - title.size.y * 0.3
	)


## 规划 C3：界面放大（如 150%）后可用高度不够放下全部行与按钮时，整面板按比例缩小到刚好放下，
## 不让“返回”掉出窗口；放得下时用主界面倍率（100% 画面不变）。内容高按倍率线性换算。
func _fit_height(safe: Rect2) -> void:
	if _art == null or not panel.visible or _k <= 0.0:
		return
	var need: float = panel.get_combined_minimum_size().y * _host_k / _k
	var room: float = HdBattleHud.side_panel(safe, _host_k, PANEL, TITLE.y * _host_k * 0.3).size.y
	var target: float = _host_k * minf(1.0, room / need) if need > 0.0 else _host_k
	if absf(target - _k) > 0.001:
		_restyle(target)


static func _flat(box: StyleBox, k: float) -> StyleBox:
	box.set_content_margin(SIDE_LEFT, 12.0 * k)
	box.set_content_margin(SIDE_RIGHT, 12.0 * k)
	box.set_content_margin(SIDE_TOP, 0.0)
	box.set_content_margin(SIDE_BOTTOM, 0.0)
	return box


func _emit(value: int) -> void:
	if open and waiting:
		picked.emit(value)


func _input(event: InputEvent) -> void:
	if not open or not waiting or (host != null and host.paused):
		return
	if GameInputActions.pressed(event, &"app_cancel", false):
		get_viewport().set_input_as_handled()
		_emit(BACK)
		return
	if event is InputEventMouse:
		return
	var focused: int = -1
	var buttons: Array[Button] = rows.duplicate()
	buttons.append(done_button)
	buttons.append(back_button)
	for index: int in buttons.size():
		if buttons[index].has_focus():
			focused = index
	if GameInputActions.pressed(event, &"app_confirm", false):
		get_viewport().set_input_as_handled()
		if focused >= 0:
			buttons[focused].pressed.emit()
		return
	# 行上按左右＝切换这一行（两态，左右同效）；上下在行与按钮间移焦点。
	for action: StringName in [&"app_left", &"app_right"]:
		if GameInputActions.pressed(event, action, true):
			get_viewport().set_input_as_handled()
			if focused >= 0 and focused < rows.size():
				_emit(focused)
			return
	var delta: int = 0
	if GameInputActions.pressed(event, &"app_up", true):
		delta = -1
	elif GameInputActions.pressed(event, &"app_down", true):
		delta = 1
	if delta != 0:
		get_viewport().set_input_as_handled()
		buttons[posmod(maxi(focused, 0) + delta, buttons.size())].grab_focus()
