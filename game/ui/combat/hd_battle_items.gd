# A2 海战子层帧 09（定稿 local/ui-spec/a2-battle/final/09_道具.png，用户 11-11 选 B）：海战道具面板。
# 指令面板原位换成“道具”面板（同位置同宽，battle_menu.frame＋title 铭牌）：每种道具一行“实物小图 名称 ×N”，
# 海战中用不上的行灰显、不可点；行下一句灰色说明，底部“返回”。只是画面：作答交回视图（行号、BACK）。
class_name HdBattleItems
extends Control

signal picked(value: int)

const BACK: int = -1
## 版式（1920 像素，定稿帧 09：与指令面板同位置 (1564,96)，宽 346，高 664）。
const PANEL: Rect2 = Rect2(1564, 96, 346, 664)
const TITLE: Vector2 = Vector2(214, 46)
const TITLE_TEXT: float = 26.0
const ROW: Vector2 = Vector2(300, 60)
const ROW_GAP: float = 12.0
const ICON: float = 44.0
const NAME_TEXT: float = 26.0
const NOTE_TEXT: float = 20.0
const BUTTON: Vector2 = Vector2(266, 54)
const BUTTON_TEXT: float = 28.0
## 小图底色与细金线边。
const TILE_COLOR: Color = Color(0.06, 0.07, 0.1, 0.92)
const TILE_EDGE: Color = Color(0.72, 0.58, 0.3, 0.7)
## 灰行字色（定稿帧 09 的灰金）。
const TEXT_DISABLED: Color = Color(0.62, 0.58, 0.5, 0.8)

## 宿主面板：偏好打开时（paused）不接键。
var host: HdCombatHud
var panel: PanelContainer
var title: Label
var list: VBoxContainer
var rows: Array[Button] = []
var note: Label
var back_button: Button
var open: bool = false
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
	list = VBoxContainer.new()
	column.add_child(list)
	note = Label.new()
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(note)
	var spacer: Control = Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(spacer)
	back_button = Button.new()
	back_button.focus_mode = Control.FOCUS_ALL
	MenuFocus.follow_pointer(
		back_button, func() -> bool: return open and (host == null or not host.paused)
	)
	back_button.pressed.connect(_emit.bind(BACK))
	column.add_child(back_button)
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
	_row_box = HdBattleOrders._flat(UiSkin.box(art, &"hd2d.battle_menu.row"), k)
	_select_box = HdBattleOrders._flat(UiSkin.box(art, &"hd2d.battle_menu.select"), k)
	(panel.get_child(0) as VBoxContainer).add_theme_constant_override(
		&"separation", roundi(ROW_GAP * k)
	)
	list.add_theme_constant_override(&"separation", roundi(ROW_GAP * k))
	note.add_theme_font_override(&"font", UiSkinHd.font(false))
	note.add_theme_font_size_override(&"font_size", ceili(NOTE_TEXT * k))
	note.add_theme_color_override(&"font_color", TEXT_DISABLED)
	back_button.custom_minimum_size = BUTTON * k
	_style(back_button, BUTTON_TEXT)
	for row: Button in rows:
		_style_row(row)


## 打开或刷新：heading 为标题；entries 每行 {name, count, icon（可空）, enabled}；
## note 为灰行说明（无灰行时空）。
func show_items(
	heading: String, entries: Array[Dictionary], note_text: String, back: String
) -> void:
	var was_open: bool = open
	open = true
	title.text = heading
	back_button.text = back
	note.text = note_text
	note.visible = not note_text.is_empty()
	for row: Button in rows:
		row.queue_free()
	rows.clear()
	for index: int in entries.size():
		rows.append(_row(index, entries[index]))
	panel.show()
	title.show()
	_layout()
	if not was_open or not _has_focus():
		var first: Control = back_button
		for row: Button in rows:
			if not row.disabled:
				first = row
				break
		first.grab_focus.call_deferred()


func close() -> void:
	open = false
	panel.hide()
	title.hide()


func _row(index: int, entry: Dictionary) -> Button:
	var row: Button = Button.new()
	row.name = "Item%d" % index
	row.focus_mode = Control.FOCUS_ALL
	var enabled: Variant = entry.get("enabled", true)
	var usable: bool = true
	if enabled is bool:
		usable = enabled
	row.disabled = not usable
	row.pressed.connect(_emit.bind(index))
	list.add_child(row)
	var line: HBoxContainer = HBoxContainer.new()
	line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(line)
	# 实物小图垫深色圆角小底、细金线边（定稿帧 09，用户 11-16 定）。
	var tile: PanelContainer = PanelContainer.new()
	tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(tile)
	var icon: TextureRect = TextureRect.new()
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var picture: Variant = entry.get("icon")
	if picture is Texture2D:
		icon.texture = picture
	tile.add_child(icon)
	var count: Variant = entry.get("count", 1)
	for text: String in [str(entry.get("name", "")), "×%s" % str(count)]:
		var cell: Label = Label.new()
		cell.text = text
		cell.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_child(cell)
	(line.get_child(1) as Label).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	MenuFocus.follow_pointer(row, func() -> bool: return open and (host == null or not host.paused))
	row.focus_entered.connect(_tint.bind(row))
	row.focus_exited.connect(_tint.bind(row))
	row.mouse_entered.connect(_tint.bind(row))
	row.mouse_exited.connect(_tint.bind(row))
	_style_row(row)
	return row


func _style_row(row: Button) -> void:
	row.custom_minimum_size = ROW * _k
	_style(row, NAME_TEXT)
	var line: HBoxContainer = row.get_child(0) as HBoxContainer
	line.offset_left = 10.0 * _k
	line.offset_right = -16.0 * _k
	line.add_theme_constant_override(&"separation", roundi(14.0 * _k))
	var tile: PanelContainer = line.get_child(0) as PanelContainer
	tile.add_theme_stylebox_override(&"panel", _tile_box())
	(tile.get_child(0) as TextureRect).custom_minimum_size = Vector2.ONE * ICON * _k
	for index: int in [1, 2]:
		var cell: Label = line.get_child(index) as Label
		cell.add_theme_font_override(&"font", UiSkinHd.font(true))
		cell.add_theme_font_size_override(&"font_size", ceili(NAME_TEXT * _k))
	# 规划 C3：道具名放不下先缩字（不低于 16 像素），再放不下加省略号；不再把“×数量”挤出行外。
	var name_size: int = ceili(NAME_TEXT * _k)
	var name_cell: Label = line.get_child(1) as Label
	TextFit.apply(name_cell, TextFit.Mode.SHRINK, TextFit.shrink_floor(name_size), name_size)
	_tint(row)


## 行内字色：选中（焦点或悬停，金底）深字，灰行灰字，其余金字；灰行图标一并压暗。
func _tint(row: Button) -> void:
	if not is_instance_valid(row) or row.get_child_count() == 0:
		return
	var lit: bool = not row.disabled and (row.has_focus() or row.is_hovered())
	var ink: Color = HdBattleHud.TEXT_SELECTED if lit else HdBattleHud.TEXT_COLOR
	if row.disabled:
		ink = TEXT_DISABLED
	var line: HBoxContainer = row.get_child(0) as HBoxContainer
	(line.get_child(0) as Control).modulate = TEXT_DISABLED if row.disabled else Color.WHITE
	for index: int in [1, 2]:
		(line.get_child(index) as Label).add_theme_color_override(&"font_color", ink)


## 小图底：深色圆角、细金线边，内边距 4（1920 像素）。
func _tile_box() -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = TILE_COLOR
	box.border_color = TILE_EDGE
	box.set_border_width_all(maxi(1, roundi(_k)))
	box.set_corner_radius_all(roundi(6.0 * _k))
	box.set_content_margin_all(4.0 * _k)
	return box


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


func _has_focus() -> bool:
	var owner: Control = get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	return owner != null and panel.is_ancestor_of(owner)


func _emit(value: int) -> void:
	if not open or (value >= 0 and value < rows.size() and rows[value].disabled):
		return
	picked.emit(value)


func _input(event: InputEvent) -> void:
	if not open or (host != null and host.paused):
		return
	if GameInputActions.pressed(event, &"app_cancel", false):
		get_viewport().set_input_as_handled()
		_emit(BACK)
		return
	if event is InputEventMouse:
		return
	var buttons: Array[Button] = []
	for row: Button in rows:
		if not row.disabled:
			buttons.append(row)
	buttons.append(back_button)
	var focused: int = -1
	for index: int in buttons.size():
		if buttons[index].has_focus():
			focused = index
	if GameInputActions.pressed(event, &"app_confirm", false):
		get_viewport().set_input_as_handled()
		if focused >= 0:
			buttons[focused].pressed.emit()
		return
	var delta: int = 0
	if GameInputActions.pressed(event, &"app_up", true):
		delta = -1
	elif GameInputActions.pressed(event, &"app_down", true):
		delta = 1
	if delta != 0:
		get_viewport().set_input_as_handled()
		buttons[posmod(maxi(focused, 0) + delta, buttons.size())].grab_focus()
