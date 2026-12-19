# DEC-REBIND / #298 的 HD 版式：A4 按键设置页（分镜 local/ui-spec/A4-其余四项分镜.md 第 4 节，
# 定稿帧 键-02、03、04、06、08、08b；用户 2026-11-18 选 键-1 A 三列一张表）。
# 羊皮纸面板里一张“动作｜键盘｜手柄”表，各动作分四组；点格子等待新键，冲突拒绝并出红字纸签，
# 按错设备提示该按哪种；“恢复全部默认按键”先过系统确认框（深底金线、纯问句、默认“否”）。
# 只改应用偏好里的键位（GameInputBindings），不经规则、不取随机。矩形按 1920×1080 写，乘界面倍率 k。
class_name HdBindingPage
extends Control

signal changed(keymaps: Dictionary)
signal closed
signal ui_sound(kind: StringName)

## 四组及其动作顺序；动作表里新增而这里没列的动作排进最后一组（不写死数量）。
const GROUPS: Array[Array] = [
	[
		"common",
		[
			&"app_confirm",
			&"app_cancel",
			&"app_up",
			&"app_down",
			&"app_left",
			&"app_right",
			&"app_page_up",
			&"app_page_down",
			&"app_menu",
			&"app_preferences",
		]
	],
	[
		"travel",
		[
			&"app_dir_0",
			&"app_dir_1",
			&"app_dir_2",
			&"app_dir_3",
			&"app_dir_4",
			&"app_dir_5",
			&"app_dir_6",
			&"app_dir_7",
			&"app_run",
			&"app_harbor_map",
		]
	],
	["sea", [&"app_destination", &"app_stop"]],
	[
		"sidebar",
		[
			&"app_info",
			&"app_sidebar_0",
			&"app_sidebar_1",
			&"app_fleet",
			&"app_sidebar_2",
			&"app_sidebar_3"
		]
	],
]
const DEVICES: Array[String] = ["keyboard", "gamepad"]
const PANEL: Rect2 = Rect2(260, 110, 1400, 860)
const TITLE_HEIGHT: float = 64.0
const TITLE_LIFT: float = 26.0
const HEADER: Rect2 = Rect2(300, 194, 1320, 52)
## 三列宽：动作、键盘、手柄。
const COLUMNS: Array[float] = [420.0, 460.0, 440.0]
const VIEW: Rect2 = Rect2(300, 252, 1310, 548)
## 翻页铆扣中心（RC-387）：上沿骑表头下边，下沿钉在说明栏横线上。
const RIVET_UP: Vector2 = Vector2(960, 243)
const RIVET_DOWN: Vector2 = Vector2(960, 811)
const GROUP_HEIGHT: float = 50.0
const ROW_HEIGHT: float = 64.0
## 行高下限（像素）：1280 档 64 × 2/3 不到 44 的触点下限。
const ROW_FLOOR: float = 44.0
const CHAIN: float = 26.0
const RULE_Y: float = 810.0
const NOTE: Rect2 = Rect2(320, 816, 1280, 52)
const FOOT_Y: float = 878.0
const FOOT_HEIGHT: float = 64.0
const WARN_INK: Color = Color8(170, 30, 24)
const DIM: float = 0.6

var values: Dictionary = {}
var text_service: TextService
var _art: ArtResolver
var _k: float = 1.0
var _origin: Vector2 = Vector2.ZERO
var _area: Rect2 = Rect2()
var _clip: Control
var _rows: Control
var _pager: RivetPager
var _note: Label
var _warn: PanelContainer
var _warn_text: Label
var _cancel: Button
var _reset: Button
var _back: Button
var _hints: HdKeyHints
var _veil: ColorRect
var _ask: Control
var _yes: Button
var _no: Button
## 每行两格 [键盘, 手柄]，与 _order 同序。
var _cells: Array[Array] = []
var _order: Array[StringName] = []
var _row_nodes: Array[Control] = []
var _heads: Array[Control] = []
## 每行露出时要一并露出的顶边（组内第一行带上分区小标题）。
var _reveal_top: Array[float] = []
var _waiting: HdKeyCell
var _alert: String = ""
var _quiet: bool = false


## area 为页面可用的整屏矩形（宿主给，全局像素）。
func open(keymaps: Variant, text: TextService, area: Rect2 = Rect2()) -> void:
	text_service = text
	values = GameInputBindings.apply(keymaps)
	_waiting = null
	_alert = ""
	if is_instance_valid(_pager):
		_pager.first = 0
	if area.has_area():
		_area = area
	_build()
	show()
	_focus_cell(0, 0)


func fit_area(area: Rect2) -> void:
	if area == _area:
		return
	_area = area
	if is_instance_valid(_rows):
		var held: Vector2i = _focused_cell()
		_build()
		if visible and held.x >= 0:
			_focus_cell(held.x, held.y)


## 第 action 行、device 列的格子。
func cell(action: StringName, device: String) -> HdKeyCell:
	var row: int = _order.find(action)
	return _cells[row][DEVICES.find(device)] if row >= 0 and device in DEVICES else null


func waiting_action() -> StringName:
	return _waiting.action if is_instance_valid(_waiting) else &""


func is_asking() -> bool:
	return is_instance_valid(_ask)


func _label(key: String, args: Array = []) -> String:
	return text_service.plain(TextRef.ui(key, args))


func _px(rect: Rect2) -> Rect2:
	return Rect2(_origin + rect.position * _k, rect.size * _k)


func _put(node: Control, rect: Rect2) -> void:
	var placed: Rect2 = _px(rect)
	node.position = placed.position.round()
	node.size = placed.size.round()


func _build() -> void:
	_quiet = true
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	_ask = null
	_veil = null
	_waiting = null
	# 旧行容器挂在刚摘掉的旧裁切区下，随它一起释放；不能再从新裁切区上摘（重开会报父节点不符）。
	_rows = null
	if _art == null:
		_art = ArtResolver.new()
	if not _area.has_area():
		_area = get_viewport().get_visible_rect() if is_inside_tree() else Rect2(0, 0, 1920, 1080)
	top_level = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	global_position = _area.position
	size = _area.size
	_k = minf(_area.size.x / 1920.0, _area.size.y / 1080.0)
	_origin = ((_area.size - Vector2(1920, 1080) * _k) * 0.5).round()
	var paper: Panel = Panel.new()
	paper.name = "Paper"
	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	paper.add_theme_stylebox_override(&"panel", HdPaper.panel(_art, _k, Vector2.ZERO))
	add_child(paper)
	_put(paper, PANEL)
	_title()
	_header()
	_clip = Control.new()
	_clip.name = "Table"
	_clip.clip_contents = true
	_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_clip)
	_put(_clip, VIEW)
	var rule: Control = HdWidgets.rule(self, _art, _k)
	_put(rule, Rect2(HEADER.position.x, RULE_Y, HEADER.size.x, 3))
	_note = HdWidgets.line(self, "", 24, ParchmentSkin.OFF, _k)
	_note.name = "Note"
	TextFit.apply(_note, TextFit.Mode.ELLIPSIS)
	_put(_note, NOTE)
	_warn = PanelContainer.new()
	_warn.name = "Warn"
	_warn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var slip: StyleBoxTexture = HdPaper.nine(_art, "tag.paper", 0.6, _k)
	slip.content_margin_left = 20 * _k
	slip.content_margin_right = 20 * _k
	slip.content_margin_top = 4 * _k
	slip.content_margin_bottom = 6 * _k
	_warn.add_theme_stylebox_override(&"panel", slip)
	_warn_text = HdWidgets.line(_warn, "", 24, WARN_INK, _k, true)
	add_child(_warn)
	_warn.hide()
	_footer()
	var kept: int = _pager.first if is_instance_valid(_pager) else 0
	_pager = RivetPager.make(_art, _k)
	_pager.first = kept
	add_child(_pager)
	_pager.place(_origin + RIVET_UP * _k, _origin + RIVET_DOWN * _k)
	_pager.moved.connect(_show_units)
	_pager.turned.connect(_focus_first_shown)
	_hints = HdKeyHints.new()
	_hints.steady = true
	_hints.follows_input = true
	_hints.drawn_caps = true
	_hints.min_width = 0.0
	add_child(_hints)
	_hints.set_art(_art)
	_build_rows()
	_refresh()
	_quiet = false


func _title() -> void:
	var bar: PanelContainer = PanelContainer.new()
	bar.name = "Title"
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override(&"panel", HdPaper.scroll(_art, _k, 75.0))
	var words: Label = HdWidgets.line(
		bar, _label("bindings.title"), 28, ParchmentSkin.INK, _k, true
	)
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(bar)
	var wide: float = maxf(220.0 * _k, bar.get_combined_minimum_size().x)
	bar.size = Vector2(wide, TITLE_HEIGHT * _k).round()
	bar.position = (
		(_origin + Vector2(960.0 * _k - wide * 0.5, (PANEL.position.y - TITLE_LIFT) * _k)).round()
	)


func _header() -> void:
	var strip: Panel = Panel.new()
	strip.name = "Header"
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if HdWidgets.has_cut(_art, "table.header"):
		strip.add_theme_stylebox_override(&"panel", HdPaper.nine(_art, "table.header", 0.7, _k))
	else:
		strip.add_theme_stylebox_override(&"panel", StyleBoxEmpty.new())
	add_child(strip)
	_put(strip, HEADER)
	var x: float = 0.0
	var keys: Array[String] = ["action", "keyboard", "gamepad"]
	for index: int in COLUMNS.size():
		var head: Label = HdWidgets.line(
			strip, _label("bindings.column." + keys[index]), 24, ParchmentSkin.INK, _k, true
		)
		head.name = "Column_" + keys[index]
		head.position = Vector2((x + 22.0) * _k, 0).round()
		head.size = Vector2((COLUMNS[index] - 22.0) * _k, HEADER.size.y * _k).round()
		x += COLUMNS[index]


func _footer() -> void:
	_cancel = _foot_button("CancelCapture", "bindings.cancel_rebind", "quiet", 220.0, _stop_capture)
	_reset = _foot_button("ResetBindings", "bindings.reset", "quiet", 300.0, _ask_reset)
	_back = _foot_button("CloseBindings", "common.back", "primary", 220.0, _close)
	_cancel.pressed.connect(func() -> void: ui_sound.emit(&"cancel"))
	_place_footer()


func _foot_button(
	node: String, key: String, kind: String, width: float, action: Callable
) -> Button:
	var button: Button = Button.new()
	button.name = node
	button.text = _label(key)
	button.focus_mode = Control.FOCUS_ALL
	ParchmentSkin.button(button, _art, kind, TextFit.font_size(26 if kind == "primary" else 24, _k))
	if kind == "quiet":
		for pair: Array in ParchmentSkin.STATES:
			var state: StringName = pair[0]
			var style: StyleBoxTexture = HdPaper.nine(
				_art, "parchment.quiet." + str(pair[1]), 1.0, _k
			)
			style.set_content_margin_all(0)
			button.add_theme_stylebox_override(state, style)
	button.add_theme_stylebox_override(&"focus", HdKeyCell.frame(_k, 4.0))
	button.size = Vector2(width, FOOT_HEIGHT) * _k
	button.pressed.connect(action)
	button.focus_entered.connect(_focus_changed)
	button.mouse_entered.connect(_hover.bind(button))
	add_child(button)
	return button


## 等待按键时页脚左起“取消改键”“恢复全部默认按键”（禁用），右“返回”（禁用）。
func _place_footer() -> void:
	var busy: bool = is_instance_valid(_waiting)
	var left: float = PANEL.position.x + 48.0
	_cancel.visible = busy
	_cancel.position = (_origin + Vector2(left, FOOT_Y) * _k).round()
	_reset.position = (_origin + Vector2(left + (242.0 if busy else 0.0), FOOT_Y) * _k).round()
	_back.position = (_origin + Vector2(PANEL.end.x - 268.0, FOOT_Y) * _k).round()
	_reset.disabled = busy
	_back.disabled = busy


func _actions() -> Array[Array]:
	var listed: Array[StringName] = []
	var groups: Array[Array] = []
	var known: Array[StringName] = GameInputBindings.actions()
	for group: Array in GROUPS:
		var members: Array[StringName] = []
		for action: StringName in group[1]:
			if action in known:
				members.append(action)
				listed.append(action)
		groups.append([group[0], members])
	for action: StringName in known:
		if action not in listed:
			var rest: Array[StringName] = groups[groups.size() - 1][1]
			rest.append(action)
	return groups


func _build_rows() -> void:
	if is_instance_valid(_rows):
		_clip.remove_child(_rows)
		_rows.queue_free()
	_rows = Control.new()
	_rows.name = "Rows"
	_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clip.add_child(_rows)
	_cells.clear()
	_order.clear()
	_row_nodes.clear()
	_heads.clear()
	_reveal_top.clear()
	var wide: float = (COLUMNS[0] + COLUMNS[1] + COLUMNS[2]) * _k
	var y: float = 4.0 * _k
	for group: Array in _actions():
		var head: Control = _group_head(str(group[0]), wide)
		head.position = Vector2(0, y).round()
		var head_top: float = y
		y += GROUP_HEIGHT * _k
		var first: bool = true
		for action: StringName in group[1]:
			var row: Control = _row(action, wide)
			row.position = Vector2(0, y).round()
			_reveal_top.append(head_top if first else y)
			first = false
			y += row.size.y
	_rows.size = Vector2(wide, y + 8.0 * _k)
	var units: Array[Vector2] = []
	for index: int in _row_nodes.size():
		var row: Control = _row_nodes[index]
		units.append(Vector2(_reveal_top[index] if index > 0 else 0.0, row.position.y + row.size.y))
	_pager.set_units(units, VIEW.size.y * _k)


func _group_head(key: String, wide: float) -> Control:
	var head: Control = Control.new()
	head.name = "Group_" + key
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.size = Vector2(wide, GROUP_HEIGHT * _k)
	_rows.add_child(head)
	var words: Label = HdWidgets.line(
		head, _label("bindings.group." + key), 24, ParchmentSkin.INK, _k, true
	)
	words.position = Vector2(12.0 * _k, 0).round()
	words.size = Vector2(words.get_combined_minimum_size().x, GROUP_HEIGHT * _k)
	var line: ColorRect = ColorRect.new()
	line.color = Color(ParchmentSkin.INK, 0.3)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var from: float = words.position.x + words.size.x + 14.0 * _k
	line.position = Vector2(from, GROUP_HEIGHT * _k * 0.5).round()
	line.size = Vector2(maxf(0.0, wide - 12.0 * _k - from), maxf(1.0, roundf(_k)))
	head.add_child(line)
	_heads.append(head)
	return head


func _row(action: StringName, wide: float) -> Control:
	var row: Control = Control.new()
	row.name = String(action)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rows.add_child(row)
	var pair: Array = []
	var tallest: float = 0.0
	for index: int in DEVICES.size():
		var made: HdKeyCell = HdKeyCell.make(
			_art,
			_k,
			roundf((COLUMNS[index + 1] - 24.0) * _k),
			GameInputBindings.binding_caps(action, DEVICES[index], text_service),
			_label("modern.unassigned"),
			_label("bindings.capture_prompt")
		)
		made.name = DEVICES[index]
		made.action = action
		made.device = DEVICES[index]
		tallest = maxf(tallest, made.custom_minimum_size.y)
		pair.append(made)
	var tall: float = ceilf(maxf(maxf(ROW_HEIGHT * _k, ROW_FLOOR), tallest + 14.0 * _k))
	row.size = Vector2(wide, tall)
	var title: Label = HdWidgets.line(
		row, _label("bindings." + String(action)), 24, ParchmentSkin.INK, _k
	)
	title.name = "Action"
	title.position = Vector2(22.0 * _k, 0).round()
	title.size = Vector2((COLUMNS[0] - 22.0 - 52.0) * _k, tall)
	TextFit.apply(title, TextFit.Mode.ELLIPSIS)
	if GameInputBindings.linked_actions(action).size() > 1:
		var chain: Control = Control.new()
		chain.name = "Chain"
		chain.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chain.size = Vector2(CHAIN, CHAIN) * _k
		chain.position = Vector2((COLUMNS[0] - 44.0) * _k, (tall - CHAIN * _k) * 0.5).round()
		chain.draw.connect(_draw_chain.bind(chain))
		row.add_child(chain)
	var x: float = COLUMNS[0]
	for index: int in pair.size():
		var made: HdKeyCell = pair[index]
		made.size = Vector2(made.custom_minimum_size.x, tall - 14.0 * _k).round()
		made.fit()
		made.position = Vector2((x + 6.0) * _k, 7.0 * _k).round()
		row.add_child(made)
		made.pressed.connect(_begin_capture.bind(made))
		made.focus_entered.connect(_focus_changed)
		made.mouse_entered.connect(_hover.bind(made))
		x += COLUMNS[index + 1]
	_cells.append(pair)
	_order.append(action)
	_row_nodes.append(row)
	return row


## 链环记号（共用键位的行）：两个圆角环斜着相扣。美术切图入库前由程序画。
func _draw_chain(target: Control) -> void:
	var side: float = target.size.x
	var cut: Texture2D = HdWidgets._texture(_art, "a0.chain")
	if cut != null:
		target.draw_texture_rect(cut, Rect2(Vector2.ZERO, target.size), false)
		return
	var ring: StyleBoxFlat = StyleBoxFlat.new()
	ring.draw_center = false
	ring.border_color = Color(ParchmentSkin.INK, 0.86)
	ring.set_border_width_all(maxi(2, roundi(3 * _k)))
	ring.set_corner_radius_all(roundi(7 * _k))
	ring.anti_aliasing_size = 0.6
	target.draw_set_transform(Vector2(side, side) * 0.5, deg_to_rad(35.0), Vector2.ONE)
	var tall: float = side * 0.4
	target.draw_style_box(ring, Rect2(-side * 0.5, -tall * 0.5, side * 0.6, tall))
	target.draw_style_box(ring, Rect2(-side * 0.1, -tall * 0.5, side * 0.6, tall))
	target.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## 表停在整行上：摆行、把表区裁到最后一条整行（RC-387）。
func _show_units() -> void:
	_rows.position.y = -roundf(_pager.offset())
	_clip.size.y = ceilf(_pager.shown_height())


func _focused_cell() -> Vector2i:
	var focus: Control = get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	for row: int in _cells.size():
		var column: int = _cells[row].find(focus)
		if column >= 0:
			return Vector2i(row, column)
	return Vector2i(-1, -1)


func _focus_cell(row: int, column: int) -> void:
	if _cells.is_empty():
		return
	row = clampi(row, 0, _cells.size() - 1)
	_pager.reveal(row)
	var target: HdKeyCell = _cells[row][clampi(column, 0, 1)]
	target.grab_focus()


## 鼠标悬停即焦点（不滚表）。
func _hover(target: Button) -> void:
	if visible and not target.disabled and not target.has_focus() and not is_asking():
		target.grab_focus()


func _focus_changed() -> void:
	if _quiet:
		return
	ui_sound.emit(&"cursor")
	_refresh_note()


func _refresh() -> void:
	_place_footer()
	_refresh_note()
	_refresh_hints()


## 说明栏随焦点换一句话；等待按键时写等待提示，出错时换成红字纸签。
func _refresh_note() -> void:
	if not is_instance_valid(_note):
		return
	var words: String = _label("bindings.note.cell")
	if is_instance_valid(_waiting):
		words = _label("bindings.note.waiting", [_label("bindings." + String(_waiting.action))])
	else:
		var focus: Control = get_viewport().gui_get_focus_owner() if is_inside_tree() else null
		if focus == _reset:
			words = _label("bindings.note.reset")
		elif focus is HdKeyCell:
			var held: HdKeyCell = focus
			var linked: Array[StringName] = GameInputBindings.linked_actions(
				held.action, held.device
			)
			for other: StringName in linked:
				if other != held.action:
					words = _label("bindings.note.linked", [_label("bindings." + String(other))])
			if GameInputBindings.is_fixed(held.action, held.device):
				words = _label("bindings.reserved")
	_note.text = words
	_note.visible = _alert.is_empty()
	_warn.visible = not _alert.is_empty()
	if not _alert.is_empty():
		_warn_text.text = _alert
		_warn.reset_size()
		_warn.position = (_origin + Vector2(316.0, RULE_Y + 8.0) * _k).round()


func _cap_item(action: StringName, device: String, words: String) -> Array:
	var caps: Array[PackedStringArray] = GameInputBindings.binding_caps(
		action, device, text_service
	)
	if caps.is_empty():
		return ["", _label("modern.unassigned"), words]
	return [caps[0][0], caps[0][1], words]


func _refresh_hints() -> void:
	if not is_instance_valid(_hints):
		return
	var sets: Dictionary = {}
	if is_asking():
		var choose: String = _label("bindings.hint.choose")
		for pair: Array in [[&"keyboard", "keyboard"], [&"controller", "gamepad"]]:
			var kind: String = pair[1]
			var left: Array = _cap_item(&"app_left", kind, "")
			var right: Array = _cap_item(&"app_right", kind, choose)
			right.append_array([left[0], left[1]])
			sets[pair[0]] = [
				right,
				_cap_item(&"app_confirm", kind, _label("bindings.hint.ok")),
				_cap_item(&"app_cancel", kind, _label("common.no")),
			]
		sets[&"mouse"] = [
			["mouse_left", "", _label("bindings.hint.ok")],
			["mouse_right", "", _label("common.no")],
		]
	elif is_instance_valid(_waiting):
		var stop: String = _label("bindings.cancel_rebind")
		sets[&"keyboard"] = [["", _label("bindings.cap.escape"), stop]]
		sets[&"controller"] = [["b", _label("bindings.cap.pad.b"), stop]]
		sets[&"mouse"] = [["mouse_left", "", stop]]
	else:
		var back: String = _label("bindings.hint.back")
		for pair: Array in [[&"keyboard", "keyboard"], [&"controller", "gamepad"]]:
			var kind: String = pair[1]
			var up: Array = _cap_item(&"app_page_up", kind, "")
			var down: Array = _cap_item(&"app_page_down", kind, _label("bindings.hint.page"))
			down.append_array([up[0], up[1]])
			sets[pair[0]] = [
				_cap_item(&"app_confirm", kind, _label("bindings.hint.rebind")),
				down,
				_cap_item(&"app_cancel", kind, back),
			]
		sets[&"mouse"] = [
			["mouse_left", "", _label("bindings.hint.rebind")],
			["mouse_wheel", "", _label("bindings.hint.scroll")],
			["mouse_right", "", back],
		]
	_hints.show_hints(sets)
	_hints.fit(Rect2(Vector2.ZERO, size), _k)


func _begin_capture(target: HdKeyCell) -> void:
	if is_instance_valid(_waiting) or is_asking():
		return
	if GameInputBindings.is_fixed(target.action, target.device):
		ui_sound.emit(&"reject")
		return
	_waiting = target
	_alert = ""
	target.set_waiting(true)
	target.grab_focus()
	for row: int in _cells.size():
		var mine: bool = target in _cells[row]
		_row_nodes[row].modulate.a = 1.0 if mine else DIM
		for other: HdKeyCell in _cells[row]:
			other.disabled = other != target
	for head: Control in _heads:
		head.modulate.a = DIM
	_refresh()
	ui_sound.emit(&"confirm")


func _stop_capture() -> void:
	if not is_instance_valid(_waiting):
		return
	var target: HdKeyCell = _waiting
	_waiting = null
	_alert = ""
	target.set_waiting(false)
	for row: int in _cells.size():
		_row_nodes[row].modulate.a = 1.0
		for other: HdKeyCell in _cells[row]:
			other.disabled = false
	for head: Control in _heads:
		head.modulate.a = 1.0
	_place_footer()
	target.grab_focus()
	_refresh()


func _capture_input(event: InputEvent) -> void:
	# 系统 F11 留给全屏拥有者；其余键盘、手柄输入只供采集，不穿透到别处。
	if event is InputEventKey:
		var typed: InputEventKey = event
		if typed.keycode == KEY_F11 or typed.physical_keycode == KEY_F11:
			if typed.pressed and not typed.echo:
				_reject(_label("bindings.reserved"))
			return
	get_viewport().set_input_as_handled()
	if not event.is_pressed() or event.is_echo() or event is InputEventJoypadMotion:
		return
	# 固定取消不依赖已改绑的 app_cancel，也不受当前采集设备限制。
	var cancel: bool = false
	if event is InputEventKey:
		var typed: InputEventKey = event
		cancel = typed.keycode == KEY_ESCAPE or typed.physical_keycode == KEY_ESCAPE
	elif event is InputEventJoypadButton:
		cancel = (event as InputEventJoypadButton).button_index == JOY_BUTTON_B
	if cancel:
		_stop_capture()
		ui_sound.emit(&"cancel")
		return
	var keyboard: bool = _waiting.device == "keyboard"
	if (event is InputEventKey) != keyboard:
		# 键-6 B：按了另一种设备的键，提示该按哪种。
		_reject(_label("bindings.note.need_keyboard" if keyboard else "bindings.note.need_gamepad"))
		return
	var action: StringName = _waiting.action
	var device: String = _waiting.device
	var result: Dictionary = GameInputBindings.rebind(values, action, device, event)
	var accepted: bool = result.ok
	if not accepted:
		var error: String = result.error
		var conflict: String = result.conflict
		var args: Array = [_label("bindings." + conflict)] if not conflict.is_empty() else []
		_reject(_label("bindings." + error, args))
		# 被占用那一行的格子闪一下；看不到那行时不滚过去。
		var taken: HdKeyCell = (
			cell(StringName(conflict), device) if not conflict.is_empty() else null
		)
		if taken != null:
			taken.flash()
		return
	var keymaps: Dictionary = result.keymaps
	values = GameInputBindings.apply(keymaps)
	changed.emit(values.duplicate(true))
	_waiting = null
	_alert = ""
	_quiet = true
	_build_rows()
	_quiet = false
	var row: int = _order.find(action)
	_focus_cell(row, DEVICES.find(device))
	for member: StringName in GameInputBindings.linked_actions(action, device):
		var same: HdKeyCell = cell(member, device)
		if same != null:
			same.flash()
	_refresh()
	ui_sound.emit(&"confirm")


func _reject(words: String) -> void:
	_alert = words
	_refresh_note()
	ui_sound.emit(&"reject")


func _ask_reset() -> void:
	if is_asking() or is_instance_valid(_waiting):
		return
	ui_sound.emit(&"confirm")
	_veil = ColorRect.new()
	_veil.name = "Veil"
	_veil.color = Color(0, 0, 0, 0.25)
	_veil.mouse_filter = Control.MOUSE_FILTER_STOP
	_veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_veil)
	var parts: Array = HdConfirm.system(
		_art, _label("bindings.reset_confirm"), _label("common.yes"), _label("common.no"), _k, 640.0
	)
	_ask = parts[0]
	_yes = parts[1]
	_no = parts[2]
	_ask.name = "ResetPrompt"
	_yes.name = "Yes"
	_no.name = "No"
	add_child(_ask)
	_settle_ask()
	_settle_ask.call_deferred()
	_yes.pressed.connect(_answer_reset.bind(true))
	_no.pressed.connect(_answer_reset.bind(false))
	for choice: Button in [_yes, _no]:
		choice.mouse_entered.connect(choice.grab_focus)
	# 默认停在“否”，误按确认不会清掉改好的键位。
	_no.grab_focus()
	move_child(_hints, get_child_count() - 1)
	_refresh_hints()


## 问句按词折行，折行前最小高度偏大：先定宽、下一帧再收到实际高度并居中。
func _settle_ask() -> void:
	if not is_asking():
		return
	_ask.size = Vector2(_ask.custom_minimum_size.x, 0)
	_ask.position = ((size - _ask.size) * 0.5).round()


func _answer_reset(yes: bool) -> void:
	if not is_asking():
		return
	for old: Control in [_ask, _veil]:
		remove_child(old)
		old.queue_free()
	_ask = null
	_veil = null
	if not yes:
		ui_sound.emit(&"cancel")
		_reset.grab_focus()
		_refresh()
		return
	var before: Dictionary = _snapshot()
	values = GameInputBindings.reset()
	changed.emit(values.duplicate(true))
	_quiet = true
	_build_rows()
	_quiet = false
	# 改过的格同时闪一下回到默认键帽；不出短讯。
	var after: Dictionary = _snapshot()
	for key: String in after:
		if after[key] != before.get(key):
			var parts: PackedStringArray = key.split("|")
			cell(StringName(parts[0]), parts[1]).flash()
	_reset.grab_focus()
	_refresh()
	ui_sound.emit(&"confirm")


func _snapshot() -> Dictionary:
	var result: Dictionary = {}
	for action: StringName in _order:
		for device: String in DEVICES:
			result[String(action) + "|" + device] = var_to_str(
				GameInputBindings.binding_caps(action, device, text_service)
			)
	return result


func _close() -> void:
	_stop_capture()
	hide()
	closed.emit()
	ui_sound.emit(&"cancel")


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventMouseButton:
		_mouse_button(event as InputEventMouseButton)
		return
	if event is InputEventMouse or event is InputEventScreenTouch or event is InputEventScreenDrag:
		return
	if is_asking():
		_ask_input(event)
	elif is_instance_valid(_waiting):
		_capture_input(event)
	else:
		_idle_input(event)


## 鼠标固定：滚轮滚表、右键返回一层（等待按键时鼠标键不参与，只能点“取消改键”）。
func _mouse_button(click: InputEventMouseButton) -> void:
	if not click.pressed:
		return
	if click.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		if not is_asking():
			_pager.step(-1 if click.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
		get_viewport().set_input_as_handled()
	elif click.button_index == MOUSE_BUTTON_RIGHT:
		get_viewport().set_input_as_handled()
		if is_asking():
			_answer_reset(false)
		elif not is_instance_valid(_waiting):
			_close()


func _ask_input(event: InputEvent) -> void:
	get_viewport().set_input_as_handled()
	if GameInputActions.pressed(event, &"app_cancel"):
		_answer_reset(false)
	elif GameInputActions.pressed(event, &"app_confirm"):
		_answer_reset(_yes.has_focus())
	elif (
		GameInputActions.pressed(event, &"app_left", true)
		or GameInputActions.pressed(event, &"app_right", true)
	):
		(_no if _yes.has_focus() else _yes).grab_focus()
		ui_sound.emit(&"cursor")


func _idle_input(event: InputEvent) -> void:
	var handled: bool = true
	var focus: Control = get_viewport().gui_get_focus_owner()
	var at: Vector2i = _focused_cell()
	if GameInputActions.pressed(event, &"app_cancel"):
		_close()
	elif GameInputActions.pressed(event, &"app_confirm"):
		if focus is Button and is_ancestor_of(focus) and not (focus as Button).disabled:
			if at.x >= 0:
				_pager.reveal(at.x)
			(focus as Button).pressed.emit()
	elif (
		GameInputActions.pressed(event, &"app_page_up")
		or GameInputActions.pressed(event, &"app_page_down")
	):
		_turn_page(-1 if GameInputActions.pressed(event, &"app_page_up") else 1, at)
	elif (
		GameInputActions.pressed(event, &"app_up", true)
		or GameInputActions.pressed(event, &"app_down", true)
	):
		_step_rows(-1 if GameInputActions.pressed(event, &"app_up", true) else 1, at, focus)
	elif (
		GameInputActions.pressed(event, &"app_left", true)
		or GameInputActions.pressed(event, &"app_right", true)
	):
		if at.x >= 0:
			_focus_cell(at.x, 1 - at.y)
		else:
			(_back if focus == _reset else _reset).grab_focus()
	elif _pager.jump(event):
		_focus_first_shown()
	else:
		handled = false
	for action: StringName in [&"ui_accept", &"ui_up", &"ui_down", &"ui_left", &"ui_right"]:
		handled = handled or GameInputActions.matches(event, action)
	if handled:
		get_viewport().set_input_as_handled()


## 上下换行：最后一行再往下到页脚（键盘列到“恢复全部默认按键”，手柄列到“返回”），首尾相接。
func _step_rows(delta: int, at: Vector2i, focus: Control) -> void:
	if at.x >= 0:
		var next: int = at.x + delta
		if next < 0 or next >= _cells.size():
			(_reset if at.y == 0 else _back).grab_focus()
		else:
			_focus_cell(next, at.y)
	else:
		var column: int = 1 if focus == _back else 0
		_focus_cell(_cells.size() - 1 if delta < 0 else 0, column)


## 整屏翻：焦点落到翻过去后第一条露出的行（列不变）。
func _turn_page(direction: int, at: Vector2i) -> void:
	_pager.page(direction)
	var target: HdKeyCell = _cells[_pager.first][maxi(at.y, 0)]
	target.grab_focus()


## 点铆扣翻页：焦点跟到新页第一行，免得留在看不见的行上。
func _focus_first_shown() -> void:
	var at: Vector2i = _focused_cell()
	if at.x >= 0 and not is_instance_valid(_waiting):
		var target: HdKeyCell = _cells[_pager.first][at.y]
		target.grab_focus()
