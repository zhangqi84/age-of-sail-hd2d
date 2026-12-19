# 航海日志窗口（原版 MENU26 第 8 项）。A4 版式：摊开的日志本（分镜 local/ui-spec/A4-其余四项分镜.md 第 2 节，
# 定稿帧 志-02、03a、03b、07；用户 2026-11-18 选 志-1 B）。
# - 皮革封皮里左右两页，每页 6 条、一摊 12 条，旧在上；打开总是看到最近的 12 条（末摊补满，与前一摊可重叠）；
# - 每条：类别图标、日期“1522 年 5 月 17 日”（粗体）、记事（最多两行）；不足的行只留行线；
# - 翻页做在书页下角“◀ 前页”“后页 ▶”，没有时压淡不隐藏；书下方纸签写“第 a–b 条／共 n 条”，右下“返回”。
# 记事里数字与汉字间按线 3 规则加不断行空格（DisplayFormat.space_digits，只改显示）。
# 规则仍在 VoyageLogFlow（只读，不取随机、不推进时间）：流程把全部条目随 VoyageLogSpec.entries 下发，
# 分摊只在本视图里做，不再向流程回答翻页，返回即 cancel。记事全是 core 下发的原版句子，表现层不拼字；
# 未列出的类别只印日期，图标与记事留空。皮革封皮、书页等切图未入库时程序画。
# 坐标按 1920×1080 设计稿，整体等比放进安全区并居中；背景是当前场景压暗。
class_name VoyageLogView
extends UiScreen

const MENU: StringName = &"fleet.information.log"
const DESIGN: Vector2 = Vector2(1920, 1080)
const BOOK: Rect2 = Rect2(140, 52, 1640, 860)
## 书页：封皮内缩 50（左右）、32（上下）；左右两页在书脊相接。
const PAGE_INSET: Vector2 = Vector2(50, 32)
const TITLE: Rect2 = Rect2(720, 22, 480, 76)
const TITLE_ICON: float = 38.0
## 每页条目：左距 56、首条顶 64、宽为页宽减 100。条高随记事行数变（_flow）：
## 日期占 34，记事每行至少 32（按实际字行高撑）、最多两行；条间留白把余下高度均分，
## 挤时最少 2（720 档字号有 16 的下限，整页两行长句时最挤）；翻页钮上方再留 ENTRY_FOOT。
const ENTRY_LEFT: float = 56.0
const ENTRY_TOP: float = 64.0
const ENTRY_TEXT_Y: float = 34.0
const ENTRY_LINE_SPACING: int = 0
const ENTRY_LINE: float = 32.0
const ENTRY_LINES: int = 2
const ENTRY_PAD_MIN: float = 2.0
const ENTRY_FOOT: float = 2.0
## 记事框比字行多留的高，防取整把第二行挤掉；算进条高，不占下一条。
const ENTRY_SLACK: float = 2.0
const ROWS: int = 6
const SPREAD: int = ROWS * 2
const ICON: float = 40.0
## 日期与记事字号（设计稿像素）：22 让原版最长的海战句一行放下（定稿帧每条一行）。
const ENTRY_FONT: int = 22
const TEXT_X: float = 52.0
const TURN_Y: float = 58.0
const TURN: Vector2 = Vector2(150, 48)
const FOOT_GAP: float = 22.0
const BACK: Vector2 = Vector2(200, 64)
## 背后画面压暗比例：0.4 即留六成亮度（定稿帧 志-02 背景仍看得出海图）。
const DIM: float = 0.4
## 触点下限（像素）。
const TOUCH: float = 44.0
const LEATHER: Color = Color8(92, 52, 30)
const LEATHER_LINE: Color = Color8(176, 132, 64)
const PAPER: Color = Color8(222, 204, 162)
const PAPER_EDGE: Color = Color8(150, 124, 86)
const SPINE: Color = Color8(40, 22, 10)
## 条目类别 → 图标键（log 组）。其余类别原版只印日期，不配图标。
const KIND_ICONS: Dictionary[int, String] = {
	VoyageLogRules.KIND_ARRIVAL: "log.arrival",
	VoyageLogRules.KIND_DEPARTURE: "log.departure",
	VoyageLogRules.KIND_BATTLE: "log.battle",
	VoyageLogRules.KIND_PORT_FOUND: "log.port_found",
	VoyageLogRules.KIND_PURCHASE: "log.purchase",
}

var _art: ArtResolver
var _spec: VoyageLogSpec
var _scale: float = 1.0
var _origin: Vector2 = Vector2.ZERO
## 这一摊第一条在全部条目里的下标。
var _first: int = 0
var _entries: Array[Dictionary] = []
var _root: Control
var _dates: Array[Label] = []
var _icons: Array[TextureRect] = []
var _texts: Array[Label] = []
var _previous: Button
var _next: Button
var _back: Button
var _range: Label
var _title: Label
var _hints: HdKeyHints


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	UiScale.listen(_relayout)
	hide()


## 接管航海日志一页；缺切图时交回信息窗。
func owns_hints() -> bool:
	return visible


func present(menu: MenuSpec) -> bool:
	if menu.id != MENU or not menu is VoyageLogSpec:
		return false
	if HdMenuLayout.art == null:
		return false
	_spec = menu as VoyageLogSpec
	_art = HdMenuLayout.art
	_entries = _spec.entries
	# 只给了当页 fields 的调用方（没有 entries）：就摊这一页的条目。
	if _entries.is_empty():
		_entries = _spec.fields
	_first = _last_first()
	show()
	_build()
	_back.grab_focus()
	return true


## 这一摊显示的条目范围 [起, 止)。
func shown_range() -> Vector2i:
	return Vector2i(_first, mini(_first + SPREAD, _entries.size()))


func has_previous() -> bool:
	return _first > 0


func has_next() -> bool:
	return _first < _last_first()


## 翻一摊（-1 前、1 后）；到头不动，返回是否翻了。
func turn(delta: int) -> bool:
	var target: int = clampi(_first + delta * SPREAD, 0, _last_first())
	if target == _first:
		return false
	_first = target
	var held: Control = get_viewport().gui_get_focus_owner()
	var again: StringName = held.name if held != null and is_ancestor_of(held) else &"Back"
	_build()
	var focus: Button = _root.find_child(String(again), true, false) as Button
	(focus if focus != null and not focus.disabled else _back).grab_focus()
	return true


## 左右、翻页键翻摊；上下在三个钮间移动焦点；确认按下焦点所在的钮。返回交 GameUi 取消。
func handle_input(event: InputEvent) -> bool:
	var step: int = _turn_step(event)
	if step != 0:
		turn(step)
		return true
	if event is InputEventMouseButton:
		return false
	for action: StringName in [&"app_up", &"app_down"]:
		if GameInputActions.pressed(event, action, true):
			_cycle_focus(-1 if action == &"app_up" else 1)
			return true
	if GameInputActions.pressed(event, &"app_confirm"):
		var focused: Button = get_viewport().gui_get_focus_owner() as Button
		if focused in [_previous, _next, _back] and not focused.disabled:
			focused.pressed.emit()
		return true
	return false


## 这个输入要翻哪边：-1 前一摊、1 后一摊、0 不是翻页输入。滚轮向上是前。
func _turn_step(event: InputEvent) -> int:
	if event is InputEventMouseButton:
		var click: InputEventMouseButton = event
		if not click.pressed:
			return 0
		if click.button_index == MOUSE_BUTTON_WHEEL_UP:
			return -1
		return 1 if click.button_index == MOUSE_BUTTON_WHEEL_DOWN else 0
	for action: StringName in [&"app_left", &"app_page_up"]:
		if GameInputActions.pressed(event, action, true):
			return -1
	for action: StringName in [&"app_right", &"app_page_down"]:
		if GameInputActions.pressed(event, action, true):
			return 1
	return 0


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and handle_input(event):
		accept_event()


func _last_first() -> int:
	return maxi(0, _entries.size() - SPREAD)


func _relayout() -> void:
	if visible and _spec != null:
		var held: Control = get_viewport().gui_get_focus_owner()
		var keep: bool = held != null and is_ancestor_of(held)
		_build()
		if keep:
			_back.grab_focus()


func _at(rect: Rect2) -> Rect2:
	# 两角各自取整再相减：位置、尺寸分别取整会让相邻两块差出 1 像素而相叠。
	var start: Vector2 = (_origin + rect.position * _scale).round()
	return Rect2(start, (_origin + rect.end * _scale).round() - start)


func _put(node: Control, rect: Rect2) -> void:
	var placed: Rect2 = _at(rect)
	node.position = placed.position
	node.size = placed.size


func _build() -> void:
	if is_instance_valid(_root):
		remove_child(_root)
		_root.queue_free()
	_dates.clear()
	_icons.clear()
	_texts.clear()
	var viewport: Vector2 = get_viewport().get_visible_rect().size
	var safe: Rect2 = DisplayLayout.safe_rect(viewport)
	_scale = minf(safe.size.x / DESIGN.x, safe.size.y / DESIGN.y)
	_origin = safe.position + ((safe.size - DESIGN * _scale) * 0.5).round()
	_root = Control.new()
	_root.name = "Book"
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	# 背后画面压暗加模糊（与设置面板同一着色器）。本视图的父节点可能是零尺寸容器，
	# 锚点铺满不可靠，按视口大小直接摆。
	var dim: ColorRect = ColorRect.new()
	dim.name = "Shade"
	dim.color = Color(0, 0, 0, DIM)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader: Shader = Shader.new()
	shader.code = PreferencesPanel.BLUR_SHADER
	var blur: ShaderMaterial = ShaderMaterial.new()
	blur.shader = shader
	blur.set_shader_parameter(&"dim", 1.0 - DIM)
	dim.material = blur
	_root.add_child(dim)
	dim.global_position = Vector2.ZERO
	dim.size = viewport
	_cover()
	var page_wide: float = BOOK.size.x * 0.5 - PAGE_INSET.x
	for side: int in 2:
		var left: float = BOOK.position.x + (PAGE_INSET.x if side == 0 else BOOK.size.x * 0.5)
		_page(side, Rect2(left, BOOK.position.y + PAGE_INSET.y, page_wide, BOOK.size.y - 64))
		var parts: Array[Dictionary] = []
		for row: int in ROWS:
			parts.append(_entry(_first + side * ROWS + row, page_wide - 100.0))
		_flow(parts, left + ENTRY_LEFT, page_wide - 100.0)
	_spine()
	_title_bar()
	_turn_buttons()
	_footer()
	_hint_bar()


## 皮革封皮：有切图 logbook.cover 用切图（九宫 48），没有就画深棕底加两道金线。
func _cover() -> void:
	var cover: Panel = Panel.new()
	cover.name = "Cover"
	cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cut: Texture2D = HdWidgets._texture(_art, "logbook.cover")
	if cut != null:
		var skin: StyleBoxTexture = StyleBoxTexture.new()
		skin.texture = UiSkin._scaled_texture(cut, _scale, true)
		for side: int in 4:
			skin.set_texture_margin(side, roundi(48.0 * _scale))
		cover.add_theme_stylebox_override(&"panel", skin)
	else:
		var leather: StyleBoxFlat = StyleBoxFlat.new()
		leather.bg_color = LEATHER
		leather.set_corner_radius_all(roundi(26 * _scale))
		cover.add_theme_stylebox_override(&"panel", leather)
		var line: Panel = Panel.new()
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var gold: StyleBoxFlat = StyleBoxFlat.new()
		gold.draw_center = false
		gold.border_color = LEATHER_LINE
		gold.set_border_width_all(maxi(1, roundi(3 * _scale)))
		gold.set_corner_radius_all(roundi(18 * _scale))
		line.add_theme_stylebox_override(&"panel", gold)
		line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		for margin: StringName in [&"offset_left", &"offset_top"]:
			line.set(margin, roundf(14 * _scale))
		for margin: StringName in [&"offset_right", &"offset_bottom"]:
			line.set(margin, -roundf(14 * _scale))
		cover.add_child(line)
	_root.add_child(cover)
	_put(cover, BOOK)


## 一页羊皮纸：有切图 logbook.page 用切图（右页水平镜像），没有就画纸色底加外沿厚边。
func _page(side: int, rect: Rect2) -> void:
	var cut: Texture2D = HdWidgets._texture(_art, "logbook.page")
	if cut != null:
		var sheet: TextureRect = TextureRect.new()
		sheet.name = "Page%d" % side
		sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sheet.texture = cut
		sheet.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		sheet.stretch_mode = TextureRect.STRETCH_SCALE
		sheet.flip_h = side == 1
		_root.add_child(sheet)
		_put(sheet, rect)
		# 外沿书页厚边（logbook.page_edge，竖向拉伸）：左页贴左、右页贴右，右页水平镜像。
		var edge_cut: Texture2D = HdWidgets._texture(_art, "logbook.page_edge")
		if edge_cut != null:
			var edge: TextureRect = TextureRect.new()
			edge.name = "Edge%d" % side
			edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
			edge.texture = edge_cut
			edge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			edge.stretch_mode = TextureRect.STRETCH_SCALE
			edge.flip_h = side == 1
			_root.add_child(edge)
			var wide: float = edge_cut.get_width()
			var x: float = rect.position.x - wide if side == 0 else rect.end.x
			_put(edge, Rect2(x, rect.position.y, wide, rect.size.y))
		return
	for layer: int in range(4, -1, -1):
		var paper: Panel = Panel.new()
		paper.name = "Page%d" % side if layer == 0 else "Edge%d_%d" % [side, layer]
		paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var flat: StyleBoxFlat = StyleBoxFlat.new()
		flat.bg_color = PAPER if layer == 0 else PAPER.darkened(0.06)
		flat.border_color = PAPER_EDGE
		flat.set_border_width_all(1 if layer > 0 else 0)
		paper.add_theme_stylebox_override(&"panel", flat)
		_root.add_child(paper)
		var shift: float = layer * 2.0 * (-1.0 if side == 0 else 1.0)
		_put(
			paper, Rect2(rect.position + Vector2(shift, layer), rect.size - Vector2(0, layer * 2.0))
		)


## 书脊阴影：盖在两页中缝的竖条，中间最深、两侧淡出。
func _spine() -> void:
	var shadow: TextureRect = TextureRect.new()
	shadow.name = "Spine"
	shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shadow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shadow.stretch_mode = TextureRect.STRETCH_SCALE
	var cut: Texture2D = HdWidgets._texture(_art, "logbook.spine")
	if cut != null:
		shadow.texture = cut
	else:
		var ramp: Gradient = Gradient.new()
		ramp.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
		ramp.colors = PackedColorArray([Color(SPINE, 0.0), Color(SPINE, 0.45), Color(SPINE, 0.0)])
		var fill: GradientTexture2D = GradientTexture2D.new()
		fill.gradient = ramp
		fill.width = 64
		fill.height = 4
		shadow.texture = fill
	_root.add_child(shadow)
	_put(
		shadow,
		Rect2(
			BOOK.position.x + BOOK.size.x * 0.5 - 40.0,
			BOOK.position.y + PAGE_INSET.y,
			80.0,
			BOOK.size.y - 64.0
		)
	)


## 第 index 条的图标、日期、记事、行线；超出条目数的只留行线。位置由 _flow 按记事行数排。
func _entry(index: int, width: float) -> Dictionary:
	var field: Dictionary = _entries[index] if index < _entries.size() else {}
	var icon: TextureRect = TextureRect.new()
	icon.name = "Icon"
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var kind: int = field.get("kind", -1)
	if not field.is_empty() and KIND_ICONS.has(kind):
		icon.texture = UiSkinHd.icon_or_blank(_art, KIND_ICONS[kind])
	_root.add_child(icon)
	_icons.append(icon)
	var date: Label = HdWidgets.line(
		_root, _date_text(field), ENTRY_FONT, ParchmentSkin.INK, _scale, true
	)
	date.name = "Date"
	_dates.append(date)
	var text: Label = HdWidgets.line(
		_root,
		DisplayFormat.space_digits(_shown(field.get("value", ""))),
		ENTRY_FONT,
		ParchmentSkin.INK,
		_scale
	)
	text.name = "Entry"
	text.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.max_lines_visible = ENTRY_LINES
	text.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	text.clip_text = true
	# 记事两行之间收紧行距，整页六条都是两行时也放得下（_flow 的最坏情况）。
	text.add_theme_constant_override(&"line_spacing", ENTRY_LINE_SPACING)
	_texts.append(text)
	# 按实际宽度量行数（Label 取行数时就地排版）。
	text.size = Vector2((width - TEXT_X) * _scale, 0.0)
	var lines: int = clampi(text.get_line_count(), 1, ENTRY_LINES)
	# 实际一行的高（含行距），换回设计稿像素；记事框按它撑高，否则第二行放不进框会被省略号截掉。
	var spacing: int = text.get_theme_constant(&"line_spacing")
	var line: float = maxf(ENTRY_LINE, (text.get_line_height() + spacing) / _scale)
	# 日期一行的实际高（粗体在 720 档有字号下限，可能高过设计值），记事从它下面起。
	var head: float = maxf(ENTRY_TEXT_Y, date.get_minimum_size().y / _scale + 2.0)
	var rule: ColorRect = ColorRect.new()
	rule.color = Color(ParchmentSkin.INK, 0.24)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(rule)
	return {
		"icon": icon,
		"date": date,
		"text": text,
		"rule": rule,
		"lines": lines,
		"line": line,
		"head": head
	}


## 一页六条自上而下排：每条高 = 记事起点 + 行数 × 行高 + 条间留白；记事换行时这一条撑高、
## 下面的日期顺延。全页放不下时先均匀收窄条间留白（最少 ENTRY_PAD_MIN），两行封顶保证不出页。
func _flow(parts: Array[Dictionary], left: float, width: float) -> void:
	# 翻页钮顶：钮按触点下限撑高时以中线为准上下各长一半（_floor_height），条目要停在它上面。
	var grow: float = maxf(0.0, (_touch_least() / _scale - TURN.y) * 0.5)
	var bottom: float = BOOK.end.y - TURN_Y - TURN.y * 0.5 - grow - ENTRY_FOOT
	var room: float = bottom - (BOOK.position.y + ENTRY_TOP)
	var body: float = 0.0
	for part: Dictionary in parts:
		var count: int = part["lines"]
		var each: float = part["line"]
		var top: float = part["head"]
		body += top + count * each + ENTRY_SLACK
	# 留白均分到六条，铺满到翻页钮上方（定稿每页六条上下有呼吸，不留半页空）。
	var pad: float = maxf((room - body) / parts.size(), ENTRY_PAD_MIN)
	var y: float = BOOK.position.y + ENTRY_TOP
	for part: Dictionary in parts:
		var lines: int = part["lines"]
		var each: float = part["line"]
		var head: float = part["head"]
		var height: float = head + lines * each + ENTRY_SLACK + pad
		var icon: TextureRect = part["icon"]
		var date: Label = part["date"]
		var text: Label = part["text"]
		_put(icon, Rect2(left, y + 6.0, ICON, ICON))
		_put(date, Rect2(left + TEXT_X, y, width - TEXT_X, head - 2.0))
		_put(text, Rect2(left + TEXT_X, y + head, width - TEXT_X, lines * each + ENTRY_SLACK))
		var rule: ColorRect = part["rule"]
		_put(rule, Rect2(left, y + height - 2.0, width, 1.0))
		rule.size.y = maxf(1.0, roundf(_scale))
		y += height


func _title_bar() -> void:
	var bar: PanelContainer = PanelContainer.new()
	bar.name = "Title"
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override(&"panel", HdPaper.scroll(_art, _scale * 1.19, 0.0))
	_root.add_child(bar)
	_put(bar, TITLE)
	var row: HBoxContainer = HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", roundi(12 * _scale))
	bar.add_child(row)
	var icon: TextureRect = TextureRect.new()
	icon.texture = UiSkinHd.icon_or_blank(_art, "info.log")
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(TITLE_ICON, TITLE_ICON) * _scale
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon)
	_title = HdWidgets.line(row, _text(_spec.title), 28, ParchmentSkin.INK, _scale, true)
	_title.name = "TitleText"


## 书页下角的“◀ 前页”“后页 ▶”：细框文字钮，没有时压淡不隐藏。
func _turn_buttons() -> void:
	var y: float = BOOK.end.y - TURN_Y - TURN.y * 0.5
	_previous = _turn_button("Previous", "◀ " + _text(TextRef.of(VoyageLogFlow.PREVIOUS_PAGE)), -1)
	_put(_previous, Rect2(BOOK.position.x + PAGE_INSET.x + ENTRY_LEFT - 12.0, y, TURN.x, TURN.y))
	_previous.disabled = not has_previous()
	_next = _turn_button("Next", _text(TextRef.of(VoyageLogFlow.NEXT_PAGE)) + " ▶", 1)
	_put(_next, Rect2(BOOK.end.x - PAGE_INSET.x - ENTRY_LEFT + 12.0 - TURN.x, y, TURN.x, TURN.y))
	_previous.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_next.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_next.disabled = not has_next()
	for button: Button in [_previous, _next]:
		_floor_height(button)


func _turn_button(node: String, words: String, delta: int) -> Button:
	var button: Button = Button.new()
	button.name = node
	button.text = words
	button.focus_mode = Control.FOCUS_ALL
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
		button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	button.add_theme_stylebox_override(&"focus", HdKeyCell.frame(_scale, 3.0))
	button.add_theme_font_override(&"font", UiSkinHd.font(true))
	button.add_theme_font_size_override(&"font_size", TextFit.font_size(24, _scale))
	for color: StringName in [
		&"font_color",
		&"font_hover_color",
		&"font_pressed_color",
		&"font_focus_color",
		&"font_hover_pressed_color"
	]:
		button.add_theme_color_override(color, ParchmentSkin.INK)
	button.add_theme_color_override(&"font_disabled_color", ParchmentSkin.OFF)
	# 钮宽固定在书页角上，字万一比钮长就裁掉，不把钮撑出书页。
	button.clip_text = true
	MenuFocus.follow_pointer(button)
	button.pressed.connect(turn.bind(delta))
	_root.add_child(button)
	return button


func _footer() -> void:
	var top: float = BOOK.end.y + FOOT_GAP
	var span: Vector2i = shown_range()
	var tag: PanelContainer = HdWidgets.tag(
		_root,
		_art,
		_text(TextRef.ui("log.range", [mini(span.x + 1, span.y), span.y, _entries.size()])),
		&"paper",
		_scale
	)
	tag.name = "Range"
	_range = tag.get_child(0) as Label
	tag.reset_size()
	tag.position = (
		(_origin + Vector2(DESIGN.x * 0.5 * _scale - tag.size.x * 0.5, (top + 8.0) * _scale))
		. round()
	)
	_back = Button.new()
	_back.name = "Back"
	_back.text = _text(TextRef.ui("common.back"))
	_back.focus_mode = Control.FOCUS_ALL
	ParchmentSkin.button(_back, _art, "primary", TextFit.font_size(26, _scale))
	_back.add_theme_stylebox_override(&"focus", HdKeyCell.frame(_scale, 4.0))
	MenuFocus.follow_pointer(_back)
	_back.pressed.connect(_go_back)
	_root.add_child(_back)
	_put(_back, Rect2(BOOK.end.x - 252.0, top, BACK.x, BACK.y))
	_floor_height(_back)


## 触点下限：1280 档按 2/3 缩后不到 44 像素的钮，以中线为准补到 44。
## 触点高度下限（像素）：44；有触屏时按 44pt 物理下限（设备倍率 2 即 88）。
func _touch_least() -> float:
	if UiScale.touch_probe.call():
		return maxf(TOUCH, 44.0 * UiScale.device_factor)
	return TOUCH


func _floor_height(button: Button) -> void:
	var least: float = _touch_least()
	if button.size.y < least:
		button.position.y -= roundf((least - button.size.y) * 0.5)
		button.size.y = least


func _hint_bar() -> void:
	_hints = HdKeyHints.new()
	_hints.steady = true
	_hints.follows_input = true
	_hints.drawn_caps = true
	_hints.min_width = 0.0
	_root.add_child(_hints)
	_hints.set_art(_art)
	var back: String = _text(TextRef.ui("common.back"))
	var turn_words: String = _text(TextRef.ui("log.hint.turn"))
	var many: bool = _entries.size() > SPREAD
	var sets: Dictionary = {}
	for pair: Array in [[&"keyboard", "keyboard"], [&"controller", "gamepad"]]:
		var kind: String = pair[1]
		var items: Array = []
		if many:
			var up: Array = _cap(&"app_page_up", kind, "")
			var down: Array = _cap(&"app_page_down", kind, turn_words)
			down.append_array([up[0], up[1]])
			items.append(down)
		items.append(_cap(&"app_cancel", kind, back))
		sets[pair[0]] = items
	var mouse: Array = []
	if many:
		mouse.append(["mouse_wheel", "", turn_words])
	mouse.append(["mouse_right", "", back])
	sets[&"mouse"] = mouse
	_hints.show_hints(sets)
	_hints.fit(Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size), _scale)


func _cap(action: StringName, kind: String, words: String) -> Array:
	var caps: Array[PackedStringArray] = GameInputBindings.binding_caps(
		action, kind, host.text_service if host != null else null
	)
	if caps.is_empty():
		return ["", "", words]
	return [caps[0][0], caps[0][1], words]


func _go_back() -> void:
	if visible and host != null:
		host.cancel()


func _cycle_focus(delta: int) -> void:
	var order: Array[Button] = []
	for button: Button in [_previous, _next, _back]:
		if not button.disabled:
			order.append(button)
	var focused: Button = get_viewport().gui_get_focus_owner() as Button
	var index: int = order.find(focused)
	order[posmod(index + delta, order.size()) if index >= 0 else order.size() - 1].grab_focus()


## 日期写“1522 年 5 月 17 日”（志-5 B）；只给了原版日期串的条目照原样显示。
func _date_text(field: Dictionary) -> String:
	if field.is_empty():
		return ""
	if field.get("date") is Vector3i:
		var date: Vector3i = field["date"]
		return _text(TextRef.ui("log.date_long", [date.x, date.y, date.z]))
	return _shown(field.get("label", ""))


## 字段值可能是 TextRef，也可能是空串（未列出的类别）。
func _shown(value: Variant) -> String:
	if value is TextRef:
		var ref: TextRef = value
		return _text(ref)
	return str(value)


func _text(ref: TextRef) -> String:
	if host != null:
		return host.label(ref)
	return String(ref.id)
